//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - Tentativi.swift
//  WalkieTalkie

import Foundation

/// Il collegamento con ogni telefono vicino, passo per passo: invito, risposta,
/// negoziazione, collegato oppure un motivo per cui non si e' collegato.
///
/// Nasce dalle recensioni da una stella: "trovato, non si collega, resta
/// appeso" (Germania, 26/09). Multipeer a volte non chiude un tentativo: niente
/// `.connected`, niente `.notConnected`, e la riga restava con la rotellina per
/// sempre. Qui ogni tentativo ha una scadenza e finisce o collegato o con un
/// motivo da mostrare; quelli che possono riuscire al giro dopo (nessuna
/// risposta, negoziazione caduta) si ripetono da soli con un'attesa crescente.
///
/// Tipo puro, senza Multipeer ne' timer: il tempo lo passa chi lo usa, cosi' le
/// regole si provano sul Mac (`scripts/prove/prova_tentativi.sh`).
struct Tentativi {
    enum Motivo: String, Equatable {
        /// Dall'altra parte hanno toccato Rifiuta: non si richiede da soli.
        case rifiutato = "declined"
        /// L'invito e' scaduto senza risposta (Talky chiusa o schermo spento).
        case scaduto = "timeout"
        /// Si' da tutte e due le parti, ma la sessione non si e' chiusa.
        case negoziazione = "handshake"
        /// Fermo in "collegamento in corso" oltre il limite.
        case bloccato = "stuck"
        /// Rete locale negata: riprovare non serve.
        case permesso = "permission"
        /// Sparito dalla ricerca mentre si aspettava il giro successivo.
        case perso = "lost"

        /// Quelli che un altro giro puo' risolvere.
        var siRiprova: Bool {
            switch self {
            case .scaduto, .negoziazione, .bloccato: return true
            case .rifiutato, .permesso, .perso: return false
            }
        }
    }

    enum Fase: Equatable {
        /// Abbiamo invitato noi e aspettiamo la risposta.
        case invito(numero: Int)
        /// Abbiamo detto si' al suo invito e aspettiamo il collegamento.
        case accettato
        /// La sessione sta negoziando.
        case collegamento(numero: Int)
        /// Il giro `numero` parte da solo a `alle`.
        case nuovoTentativo(numero: Int, alle: Date)
        case collegato
        case fallito(Motivo)

        var inCorso: Bool {
            switch self {
            case .invito, .accettato, .collegamento, .nuovoTentativo: return true
            case .collegato, .fallito: return false
            }
        }
    }

    enum Decisione: Equatable {
        case riprova(numero: Int, fra: TimeInterval)
        case arrenditi(Motivo)
    }

    /// Giri per ogni tocco dell'utente, compreso il primo.
    static let massimo = 3
    /// Chi invita aspetta la risposta 15 s (`MultipeerManager.connectionTimeout`);
    /// se Multipeer tace anche dopo, l'invito e' perso.
    static let limiteInvito: TimeInterval = 15 + 5
    /// Fra `.connecting` e `.connected` di solito passano 1-3 s.
    static let limiteCollegamento: TimeInterval = 20
    /// Chi ha accettato aspetta invito e negoziazione insieme.
    static let limiteAccettato: TimeInterval = limiteInvito + limiteCollegamento

    /// Attesa prima del giro `numero`: 2 s prima del secondo, 5 prima del terzo.
    /// Abbastanza per lasciar chiudere la sessione vecchia, non tanto da far
    /// pensare che non succeda niente.
    static func attesa(prima numero: Int) -> TimeInterval {
        numero <= 2 ? 2 : 5
    }

    /// Chi dei due tiene l'invito quando due telefoni si invitano nello stesso
    /// momento: quello con l'uid minore. Due si' incrociati aprono due
    /// negoziazioni per la stessa coppia e Multipeer resta appeso. Senza l'uid
    /// dell'altro (versioni senza ponte) si accetta come prima.
    static func accettoIlSuo(suo: String?, mio: String) -> Bool {
        guard let suo, !suo.isEmpty else { return true }
        return suo < mio
    }

    /// Dopo una caduta richiama solo uno dei due, con la stessa regola:
    /// richiamarsi a vicenda e' di nuovo l'invito incrociato.
    static func richiamoIo(suo: String?, mio: String) -> Bool {
        !accettoIlSuo(suo: suo, mio: mio)
    }

    private(set) var fasi: [String: Fase] = [:]
    /// Giri fatti nell'ultima serie, per chiave.
    private var giri: [String: Int] = [:]
    /// Da quando ogni chiave e' nella fase attuale.
    private var dal: [String: Date] = [:]

    func fase(_ chiave: String) -> Fase? { fasi[chiave] }
    func invitatoDaNoi(_ chiave: String) -> Bool { (giri[chiave] ?? 0) > 0 }

    /// Parte un invito. Il tocco dell'utente apre una serie nuova; un giro
    /// automatico no. Nil se non va mandato: uno e' gia' in corso, oppure la
    /// serie e' finita e non l'ha chiesto l'utente.
    mutating func invito(_ chiave: String, ora: Date, daUtente: Bool) -> Int? {
        switch fasi[chiave] {
        case .invito, .collegamento, .accettato:
            return nil
        default:
            break
        }
        if daUtente { giri[chiave] = 0 }
        let numero = (giri[chiave] ?? 0) + 1
        guard numero <= Self.massimo else { return nil }
        giri[chiave] = numero
        imposta(chiave, .invito(numero: numero), ora)
        return numero
    }

    mutating func accettato(_ chiave: String, ora: Date) {
        guard fasi[chiave] != .collegato else { return }
        imposta(chiave, .accettato, ora)
    }

    mutating func inCollegamento(_ chiave: String, ora: Date) {
        guard fasi[chiave] != .collegato else { return }
        imposta(chiave, .collegamento(numero: max(giri[chiave] ?? 1, 1)), ora)
    }

    mutating func collegato(_ chiave: String, ora: Date) {
        giri[chiave] = 0
        imposta(chiave, .collegato, ora)
    }

    /// Un tentativo e' finito male. Se lo avevamo mandato noi e il motivo lo
    /// permette, il giro dopo parte da solo; altrimenti la riga mostra il motivo.
    @discardableResult
    mutating func caduto(_ chiave: String, motivo: Motivo, ora: Date) -> Decisione {
        let fatti = giri[chiave] ?? 0
        let nostro: Bool
        switch fasi[chiave] {
        case .invito, .collegamento, .nuovoTentativo: nostro = fatti > 0
        default: nostro = false
        }
        if nostro, motivo.siRiprova, fatti < Self.massimo {
            let numero = fatti + 1
            let fra = Self.attesa(prima: numero)
            imposta(chiave, .nuovoTentativo(numero: numero, alle: ora.addingTimeInterval(fra)), ora)
            return .riprova(numero: numero, fra: fra)
        }
        imposta(chiave, .fallito(motivo), ora)
        return .arrenditi(motivo)
    }

    /// Un collegamento vero e' caduto: chi richiama apre una serie nuova.
    mutating func perso(_ chiave: String, richiamo: Bool, ora: Date) {
        giri[chiave] = 0
        guard richiamo else {
            fasi[chiave] = nil
            dal[chiave] = nil
            return
        }
        imposta(chiave, .nuovoTentativo(numero: 1, alle: ora.addingTimeInterval(Self.attesa(prima: 1))), ora)
    }

    /// I tentativi fermi oltre il limite, con il motivo da dare.
    func scaduti(ora: Date) -> [(chiave: String, motivo: Motivo)] {
        fasi.compactMap { chiave, fase in
            let fermo = ora.timeIntervalSince(dal[chiave] ?? ora)
            switch fase {
            case .invito where fermo > Self.limiteInvito:
                return (chiave, .scaduto)
            case .collegamento where fermo > Self.limiteCollegamento:
                return (chiave, .bloccato)
            case .accettato where fermo > Self.limiteAccettato:
                return (chiave, .bloccato)
            default:
                return nil
            }
        }
    }

    /// I giri automatici il cui momento e' arrivato.
    func pronti(ora: Date) -> [String] {
        fasi.compactMap { chiave, fase in
            if case .nuovoTentativo(_, let alle) = fase, alle <= ora { return chiave }
            return nil
        }
    }

    /// Il giro era pronto ma l'altro non si vede piu'.
    mutating func sparito(_ chiave: String, ora: Date) {
        imposta(chiave, .fallito(.perso), ora)
    }

    mutating func dimentica(_ chiave: String) {
        fasi[chiave] = nil
        giri[chiave] = nil
        dal[chiave] = nil
    }

    mutating func dimenticaTutto() {
        fasi.removeAll()
        giri.removeAll()
        dal.removeAll()
    }

    private mutating func imposta(_ chiave: String, _ fase: Fase, _ ora: Date) {
        fasi[chiave] = fase
        dal[chiave] = ora
    }
}

/// Quando far ripartire da capo la ricerca se non si trova nessuno. Su alcuni
/// iPhone il browser Multipeer smette di vedere gli altri dopo un passaggio in
/// secondo piano o un cambio di rete, e torna a vederli solo ripartendo.
enum RipartenzaRicerca {
    /// La prima dopo 15 s senza nessuno, poi ogni 30 s, al massimo 4 volte per
    /// ricerca: oltre, se non c'e' nessuno, non c'e' davvero nessuno.
    static let prima: TimeInterval = 15
    static let poiOgni: TimeInterval = 30
    static let massimo = 4

    static func tocca(inizio: Date, ultima: Date?, fatte: Int, ora: Date) -> Bool {
        guard fatte < massimo else { return false }
        guard let ultima else { return ora.timeIntervalSince(inizio) >= prima }
        return ora.timeIntervalSince(ultima) >= poiOgni
    }
}
