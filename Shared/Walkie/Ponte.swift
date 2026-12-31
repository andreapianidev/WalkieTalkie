//creato da Andrea Piani - 09/11/26 - https://www.andreapiani.com - Ponte.swift
//  Talky (iOS e Mac)
//
//  Il ponte fra telefoni vicini: A parla con C passando da B. Ogni telefono
//  suona quello che riceve e lo ritrasmette ai propri peer, una tratta in meno
//  ogni volta. Serve dove la portata di un telefono non basta: concerti,
//  campeggi, piste da sci.
//
//  La stessa intestazione viaggia su Multipeer (in testa al Float32, vedi
//  WalkieTalkie/IntestazioneMultipeer.swift) e su TALKY1 (come campi in piu' di AUDIO_META), cosi'
//  un iPhone fa da ponte anche fra un iPhone e un Android o un Mac.
//  Gemella di Android in protocol/Trasmissione.kt.

import Foundation

/// Una trasmissione PTT come gira fra i telefoni. `nonisolated` perche' la
/// toccano anche le code di rete, non solo il main.
nonisolated struct Trasmissione {
    /// Due tratte: A -> B -> C. Di piu' moltiplica il traffico in una folla
    /// senza portare la voce molto piu' lontano. E' anche il massimo che si
    /// accetta: un ttl piu' alto in arrivo viene abbassato a questo.
    static let ttlIniziale = 2

    /// Quello che arriva da un altro telefono si taglia qui: un peer difettoso
    /// o modificato non deve poter far crescere l'intestazione senza limite.
    enum Limite {
        static let id = 64
        static let origine = 64
        static let nome = 64
        static let raggiunti = 64
    }

    let id: String
    /// uid di chi ha parlato, e il suo nome da mostrare a chi ascolta.
    let origine: String
    let nomeOrigine: String
    var ttl: Int
    /// id corti dei dispositivi che l'hanno gia' ricevuta da chi l'ha mandata:
    /// chi fa da ponte non gliela rimanda. In un gruppo dove tutti sono
    /// collegati con tutti, senza questo elenco ogni messaggio verrebbe
    /// ricopiato da ognuno a ognuno.
    var raggiunti: Set<String>
    /// Chi l'ha mandata aspetta la ricevuta (`Ricevute`). Solo sulla prima tratta: un ponte non la chiede.
    var vuoleRicevuta: Bool

    static func nuova(nome: String) -> Trasmissione {
        Trasmissione(
            id: UUID().uuidString,
            origine: Ponte.shared.uidLocale,
            nomeOrigine: String(nome.prefix(Limite.nome)),
            ttl: ttlIniziale,
            raggiunti: [Ponte.idCorto(Ponte.shared.uidLocale)],
            vuoleRicevuta: true
        )
    }

    /// Chiavi in piu' di AUDIO_META. Le versioni vecchie leggono solo le loro e
    /// ignorano queste, quindi suonano il messaggio come sempre.
    enum Chiave {
        static let id = "msgId"
        static let origine = "origin"
        static let nomeOrigine = "originName"
        static let ttl = "ttl"
        static let raggiunti = "reached"
        /// "1" quando l'audio arriva a pezzi fino ad AUDIO_END (Android).
        static let flusso = "stream"
        /// "1": chi riceve il messaggio intero risponde con AUDIO_ACK.
        static let ricevuta = "ack"
    }

    var campi: [String: String] {
        var campi = [
            Chiave.id: id,
            Chiave.origine: origine,
            Chiave.nomeOrigine: nomeOrigine,
            Chiave.ttl: String(ttl),
            Chiave.raggiunti: raggiunti.sorted().prefix(Limite.raggiunti).joined(separator: ",")
        ]
        if vuoleRicevuta { campi[Chiave.ricevuta] = "1" }
        return campi
    }

    /// nil se mancano id o ttl (il messaggio viene da una versione senza
    /// ponte) o se l'id e' fuori misura.
    init?(campi: [String: String]) {
        guard let id = campi[Chiave.id], !id.isEmpty, id.count <= Limite.id,
              let ttl = campi[Chiave.ttl].flatMap(Int.init) else { return nil }
        self.id = id
        self.origine = String((campi[Chiave.origine] ?? "").prefix(Limite.origine))
        self.nomeOrigine = String((campi[Chiave.nomeOrigine] ?? "").prefix(Limite.nome))
        self.ttl = min(ttl, Self.ttlIniziale)
        self.raggiunti = Set((campi[Chiave.raggiunti] ?? "")
            .split(separator: ",")
            .prefix(Limite.raggiunti)
            .map { Ponte.idCorto(String($0)) })
        self.vuoleRicevuta = campi[Chiave.ricevuta] == "1"
    }

    private init(id: String, origine: String, nomeOrigine: String, ttl: Int, raggiunti: Set<String>, vuoleRicevuta: Bool) {
        self.id = id
        self.origine = origine
        self.nomeOrigine = nomeOrigine
        self.ttl = ttl
        self.raggiunti = raggiunti
        self.vuoleRicevuta = vuoleRicevuta
    }

    /// La copia da ritrasmettere: una tratta in meno, e chi l'aveva gia'.
    func perIlPonte(arrivataDa uid: String?) -> Trasmissione {
        var copia = self
        copia.ttl = ttl - 1
        copia.vuoleRicevuta = false
        copia.raggiunti.insert(Ponte.idCorto(Ponte.shared.uidLocale))
        copia.raggiunti.insert(Ponte.idCorto(origine))
        if let uid { copia.raggiunti.insert(Ponte.idCorto(uid)) }
        return copia
    }
}

nonisolated final class Ponte: @unchecked Sendable {
    static let shared = Ponte()

    /// Un id per avvio, lo stesso su Multipeer e TALKY1: al ponte serve solo
    /// riconoscere un dispositivo dentro una sessione, anche se lo vede da due
    /// trasporti. Cambia a ogni avvio perche' viaggia in chiaro nella ricerca
    /// dei vicini e un id fisso renderebbe il telefono riconoscibile per sempre.
    /// Chi e' gia' stato accettato si riconosce con il segreto della coppia
    /// (`CoppieFidate` in MultipeerManager.swift), non con questo.
    let uidLocale = UUID().uuidString

    private let lock = NSLock()
    /// Messaggi arrivati interi (o mandati da qui): un'altra copia e' un doppione.
    private var visti: Set<String> = []
    private var ordine: [String] = []
    /// Messaggi che stanno arrivando a pezzi: una seconda copia in parallelo si
    /// scarta, ma se questa si interrompe una copia intera e' ancora benvenuta.
    private var inCorso: Set<String> = []
    /// Bastano gli ultimi: un doppione arriva entro pochi secondi dall'originale.
    private let memoria = 256

    private init() {
        // Le build 141 e 142 tenevano un id fisso: lo si toglie.
        UserDefaults.standard.removeObject(forKey: "talky_device_uid")
    }

    static func idCorto(_ uid: String) -> String {
        String(uid.lowercased().prefix(8))
    }

    /// Per i messaggi che arrivano interi in un colpo solo (Multipeer): vero la
    /// prima volta, falso per i doppioni e per un messaggio che sta gia'
    /// arrivando da un altro trasporto.
    func primaVolta(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !visti.contains(id), !inCorso.contains(id) else { return false }
        ricordaLocked(id)
        return true
    }

    /// Un messaggio partito da qui: se torna indietro da un ponte non si suona.
    func segna(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        ricordaLocked(id)
    }

    /// Comincia ad arrivare un messaggio a pezzi (TALKY1). Falso se e' un
    /// doppione o se un'altra copia sta gia' arrivando.
    func inizia(_ id: String) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard !visti.contains(id), !inCorso.contains(id) else { return false }
        if inCorso.count >= memoria { inCorso.removeAll() }
        inCorso.insert(id)
        return true
    }

    /// Il messaggio e' arrivato tutto: da qui le altre copie sono doppioni.
    func completa(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        inCorso.remove(id)
        ricordaLocked(id)
    }

    /// La connessione e' caduta a meta': una copia intera da un ponte passera'.
    func abbandona(_ id: String) {
        lock.lock()
        defer { lock.unlock() }
        inCorso.remove(id)
    }

    /// La ricevuta di un doppione parte solo se il messaggio c'e' tutto: con l'altra copia ancora a meta'
    /// si riguarda fra poco, e se si e' interrotta chi l'ha mandato non riceve un si' falso.
    func quandoArrivato(_ id: String, su coda: DispatchQueue, _ fatto: @escaping () -> Void) {
        if lock.withLock({ visti.contains(id) }) { return fatto() }
        coda.asyncAfter(deadline: .now() + 10) {
            if self.lock.withLock({ self.visti.contains(id) }) { fatto() }
        }
    }

    private func ricordaLocked(_ id: String) {
        guard visti.insert(id).inserted else { return }
        ordine.append(id)
        if ordine.count > memoria {
            visti.remove(ordine.removeFirst())
        }
    }
}
