//creato da Andrea Piani - 13/06/26 - https://www.andreapiani.com - TalkyCrossPlatformManager.swift

import Foundation
import Network
import UIKit
import Combine

/// Bridge TCP/Bonjour compatibile con Android.
///
/// MultipeerConnectivity resta il transport primario iPhone-iPhone. Questo manager
/// espone in parallelo un endpoint esplicito `TALKY1` che Android può scoprire via
/// Bonjour e usare per l'handshake iniziale senza implementare il protocollo privato MC.
final class TalkyCrossPlatformManager: NSObject, ObservableObject {
    static let shared = TalkyCrossPlatformManager()

    private enum Constant {
        static let serviceType = "_walkie-talkie._tcp."
        static let serviceDomain = "local."
        static let txtProtocolKey = "proto"
        static let txtProtocolValue = "talky1"
        static let defaultChannel = "public"
    }

    struct Peer: Identifiable, Equatable {
        let id: String
        let name: String
        let host: String
        let port: Int
        let channel: String
    }

    @Published private(set) var peers: [Peer] = []
    @Published private(set) var connectedPeerCount: Int = 0
    @Published private(set) var connectedPeerIDs: Set<String> = []
    @Published private(set) var status: String = "Cross-platform idle"

    private let logger = Logger.shared
    private let audioManager = AudioManager.shared
    private let queue = DispatchQueue(label: "talky.crossplatform.queue", qos: .userInitiated)
    /// Lo stesso id che l'iPhone annuncia su Multipeer: chi fa da ponte
    /// riconosce un dispositivo anche se lo vede da due trasporti.
    private let uid = Ponte.shared.uidLocale
    private let deviceName = UIDevice.current.name

    private var listener: NWListener?
    private var netService: NetService?
    /// Solo sul main: scritto anche dalla coda di rete, un riavvio veloce ne lasciava uno acceso.
    private var browser: NetServiceBrowser?
    private var resolvingServices: [NetService] = []
    /// Annunciati adesso, e quante volte non si e' riusciti a sapere il loro indirizzo. Sul main.
    private var visibili: Set<String> = []
    private var nonRisolti: [String: Int] = [:]
    /// Nome Bonjour -> uid del peer. Il nome del servizio non e' il nome del
    /// dispositivo, quindi senza questa mappa un peer sparito restava in elenco.
    /// Toccata solo dai delegate NetService, sul main.
    private var serviceNameToPeerID: [String: String] = [:]
    /// Come si raggiunge chi si annuncia adesso, per uid: dopo l'HELLO `peers` non lo dice piu'. Sul main.
    private var annunciati: [String: Peer] = [:]
    /// Da quando e' collegato ogni peer, su `queue`.
    private var collegatoDal: [String: Date] = [:]
    private var started = false
    private var riprovaInAttesa = false
    private var attesaRiprova: TimeInterval = 5
    /// Tutte le connessioni vive per peer, la piu' recente in fondo. Con il Mac
    /// e Android ci si chiama a vicenda, quindi per un peer ce ne possono essere
    /// due, e l'altro lato ne chiude una sola: tenerne una per peer voleva dire
    /// restare, a volte, proprio con quella chiusa e smettere di trasmettere.
    private var connections: [String: [NWConnection]] = [:]

    /// Il messaggio che sta arrivando su ogni connessione, fra AUDIO_META e la
    /// sua fine. Serve al ponte: un messaggio si ritrasmette solo intero.
    private struct InArrivo {
        /// nil = versione senza ponte: si suona e basta.
        let trasmissione: Trasmissione?
        let peerUID: String?
        /// Android manda tanti frame fino ad AUDIO_END, iPhone e Mac uno solo.
        let flusso: Bool
        let attesi: Int
        let doppione: Bool
        /// Si sente mentre arriva (`Turno`); altrimenti si suona intero alla fine. nil prima della voce.
        var dalVivo: Bool?
        var pcm16 = Data()
        /// Quanto e' arrivato: a differenza di `pcm16` conta anche le versioni senza ponte.
        var ricevuti = 0
    }
    private var inArrivo: [ObjectIdentifier: InArrivo] = [:]
    private var turno = Turno<InArrivo>()
    /// Canale dichiarato nell'HELLO di ogni peer. Si manda e si ritrasmette solo
    /// a chi e' sul nostro canale: una connessione rimasta da prima di un cambio
    /// porterebbe la voce di una stanza privata a chi non ne fa parte.
    private var canalePerPeer: [String: String] = [:]

    /// Un messaggio intero arrivato da TALKY1 con ancora tratte da fare:
    /// MultipeerManager lo ritrasmette sugli altri peer, di tutti e due i
    /// trasporti. Chiamato sul main con l'audio gia' in Float32.
    var daInoltrare: ((Trasmissione, Data, String?) -> Void)?

    /// Qualcuno su Android o su un Mac ha cominciato a parlare, e ha finito: chi
    /// parla e quanti byte Float32 sono arrivati. L'audio lo suona gia' questa
    /// classe, un frame alla volta. Chiamati sul main.
    var comincia: ((String) -> Void)?
    var finisce: ((String, Int) -> Void)?

    /// Giri di collegamento falliti di fila per peer (uid), su `queue`: un Mac o
    /// un Android che non risponde al primo colpo si richiama, con le stesse
    /// attese del walkie fra iPhone (`Tentativi`).
    private var giriFalliti: [String: Int] = [:]
    /// Gia' collegati in questo avvio: se poi non rispondono piu' se ne sono andati, non e' un guasto.
    private var conosciuti: Set<String> = []

    /// Una connessione uscente che non e' pronta entro questo tempo e' persa.
    private static let connectTimeout: TimeInterval = 10
    /// `kDNSServiceErr_PolicyDenied`: il permesso Rete locale e' spento.
    private static let policyDenied: Int32 = -65570

    private override init() {
        super.init()
    }

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            guard !self.started else { return }
            self.started = true
            self.startListener()
            self.startBrowsing()
        }
    }

    func stop() {
        queue.async { [weak self] in
            self?.ferma()
            self?.setStatus("Cross-platform stopped")
        }
    }

    /// Annuncio, ascolto o ricerca caduti: si rifa' tutto da soli, sempre piu' di rado finche' non torna. Su `queue`.
    private func riprova() {
        guard started, !riprovaInAttesa else { return }
        riprovaInAttesa = true
        queue.asyncAfter(deadline: .now() + attesaRiprova) { [weak self] in
            self?.riprovaInAttesa = false
            self?.riavvia()
        }
        attesaRiprova = min(attesaRiprova * 2, 60)
    }

    /// Dopo un cambio di canale: le connessioni del canale vecchio si chiudono,
    /// il TXT Bonjour si ripubblica con il canale nuovo e la ricerca riparte da
    /// capo, cosi' chi era gia' sul canale nuovo viene trovato e chiamato.
    func riavvia() {
        queue.async { [weak self] in
            guard let self, self.started else { return }
            self.ferma()
            self.started = true
            self.startListener()
            self.startBrowsing()
        }
    }

    /// Su `queue`.
    private func ferma() {
        listener?.cancel()
        listener = nil
        // NetService e browser vivono sul main run loop: si fermano li'.
        let service = netService
        netService = nil
        DispatchQueue.main.async {
            service?.stop()
            self.browser?.stop()
            self.browser = nil
            // Rilasciate a meta' ricerca, CFNetwork le richiama quando non ci sono piu' e l'app si chiude.
            self.resolvingServices.forEach { $0.stop() }
            self.resolvingServices.removeAll()
            self.visibili.removeAll()
            self.serviceNameToPeerID.removeAll()
            self.annunciati.removeAll()
            self.peers.removeAll()
        }
        let tutte = connections.values.joined()
        for connessione in tutte {
            abbandonaInArrivo(connessione)
        }
        connections.removeAll()
        canalePerPeer.removeAll()
        giriFalliti.removeAll()
        collegatoDal.removeAll()
        tutte.forEach { $0.cancel() }
        publishConnectionCount()
        started = false
    }

    /// Manda un messaggio audio ai peer TALKY1 indicati (uid), tutti se `a` e' nil.
    /// AUDIO_META e frame partono di seguito sulla stessa coda, quindi un
    /// messaggio ritrasmesso non si infila mai in mezzo a un altro.
    func sendAudio(floatPCM data: Data, trasmissione: Trasmissione, a destinatari: Set<String>? = nil) {
        queue.async { [weak self] in
            guard let self else { return }
            let canale = self.currentChannelID
            let scelte = self.connections.filter {
                (destinatari?.contains($0.key) ?? true) && self.canalePerPeer[$0.key] == canale
            }
            guard !scelte.isEmpty else {
                // Chi chiama l'ha contato fra i raggiunti: la voce si perde senza un errore.
                Faults.shared.report(.voiceNotSent, "talky1 no link")
                return
            }

            let pcm16 = Talky1.pcm16(data)
            guard !pcm16.isEmpty else { return }
            let frame = Talky1.voce(pcm16, trasmissione)
            if trasmissione.vuoleRicevuta {
                Ricevute.shared.partito(trasmissione.id, a: scelte.keys, via: "talky1", byte: pcm16.count)
            }
            for connection in scelte.values.compactMap(\.last) {
                frame.forEach { self.sendFrame($0, on: connection, voice: true) }
            }

            self.logger.logAudioInfo("Cross-platform audio inviato: \(pcm16.count) bytes a \(scelte.count) peer")
        }
    }

    private var currentChannelID: String {
        UserDefaults.standard.string(forKey: "private_channel_id") ?? Constant.defaultChannel
    }

    private func startListener() {
        do {
            let listener = try NWListener(using: Talky1.connessione)
            self.listener = listener

            listener.newConnectionHandler = { [weak self] connection in
                self?.handleIncoming(connection)
            }

            listener.stateUpdateHandler = { [weak self] state in
                guard let self, self.listener === listener else { return }
                switch state {
                case .ready:
                    if let port = listener.port {
                        self.publishService(port: Int(port.rawValue))
                        self.setStatus("Cross-platform ready on \(port.rawValue)")
                    }
                case .failed(let error):
                    self.logger.logNetworkError(error, context: "Cross-platform listener failed")
                    Faults.shared.report(.searchFailed, "talky1 listener", error)
                    self.setStatus("Cross-platform listener failed")
                    self.riprova()
                case .cancelled:
                    self.setStatus("Cross-platform listener cancelled")
                default:
                    break
                }
            }

            listener.start(queue: queue)
        } catch {
            logger.logNetworkError(error, context: "Cross-platform listener setup")
            Faults.shared.report(.searchFailed, "talky1 setup", error)
            setStatus("Cross-platform unavailable")
            riprova()
        }
    }

    private func publishService(port: Int) {
        let service = NetService(
            domain: Constant.serviceDomain,
            type: Constant.serviceType,
            name: "Talky iPhone \(uid.prefix(4))",
            port: Int32(port)
        )
        let txt: [String: Data] = [
            Constant.txtProtocolKey: Data(Constant.txtProtocolValue.utf8),
            "uid": Data(uid.utf8),
            "name": Data(deviceName.utf8),
            "channel": Data(currentChannelID.utf8)
        ]
        service.setTXTRecord(NetService.data(fromTXTRecord: txt))
        service.delegate = self
        // NetService lavora sul run loop del thread che lo avvia, e questa coda
        // GCD non ne ha uno che giri: va agganciato al main, come sul Mac.
        DispatchQueue.main.async {
            service.schedule(in: .main, forMode: .common)
            service.publish()
        }
        netService = service
        logger.logNetworkInfo("Cross-platform Bonjour pubblicato su porta \(port)")
    }

    /// Creato su questa coda il browser non riceveva mai risposte: l'iPhone non
    /// trovava ne' chiamava nessun Mac o Android, si collegava solo se era
    /// l'altro a cercarlo (misurato con scripts/audit/talky1_prova.py).
    private func startBrowsing() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let browser = NetServiceBrowser()
            browser.delegate = self
            browser.schedule(in: .main, forMode: .common)
            browser.searchForServices(ofType: Constant.serviceType, inDomain: Constant.serviceDomain)
            self.browser = browser
        }
    }

    private func handleIncoming(_ connection: NWConnection) {
        connection.stateUpdateHandler = { [weak self] state in
            if case .ready = state {
                self?.sendHello(on: connection)
                self?.receiveFrame(on: connection)
            } else if case .failed = state {
                self?.remove(connection: connection)
            } else if case .cancelled = state {
                self?.remove(connection: connection)
            }
        }
        connection.start(queue: queue)
    }

    private func connect(to peer: Peer) {
        let endpointHost = NWEndpoint.Host(peer.host)
        guard let endpointPort = NWEndpoint.Port(rawValue: UInt16(peer.port)) else { return }
        let connection = NWConnection(host: endpointHost, port: endpointPort, using: Talky1.connessione)
        // Il motivo si registra una volta sola per tentativo: `.waiting` puo'
        // ripetersi e dopo il cancel arriva comunque `.cancelled`.
        var esito: String?
        func fallita(_ motivo: String) {
            guard esito == nil else { return }
            esito = motivo
            let finito = motivo == "permission" || (giriFalliti[peer.id] ?? 0) + 1 >= Tentativi.massimo
            Funnel.log(Funnel.connectionFailed, ["reason": motivo, "transport": "talky1", "gave_up": finito ? "yes" : "no"])
            if finito, motivo != "permission", !conosciuti.contains(peer.id) { Faults.shared.report(.linkGaveUp, "talky1 " + motivo) }
            richiama(peer, dopo: motivo)
        }
        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                esito = "ready"
                self?.sendHello(on: connection)
                self?.receiveFrame(on: connection)
            case .waiting(let error):
                // Con Rete locale spenta NWConnection resta in attesa per sempre.
                if Self.negatoDalPermesso(error) {
                    fallita("permission")
                    connection.cancel()
                }
            case .failed(let error):
                fallita(Self.motivo(error))
                self?.remove(connection: connection)
            case .cancelled:
                self?.remove(connection: connection)
            default:
                break
            }
        }
        connection.start(queue: queue)
        queue.asyncAfter(deadline: .now() + Self.connectTimeout) {
            guard esito == nil else { return }
            fallita("timeout")
            connection.cancel()
        }
    }

    /// Dopo un collegamento uscente fallito: il giro dopo, se il peer e' ancora
    /// in elenco e nessuno dei due si e' gia' collegato. Con Rete locale negata
    /// non si richiama: fallirebbe uguale. Su `queue`.
    private func richiama(_ peer: Peer, dopo motivo: String) {
        guard motivo != "permission" else { return }
        let fatti = (giriFalliti[peer.id] ?? 0) + 1
        giriFalliti[peer.id] = fatti
        guard fatti < Tentativi.massimo else {
            logger.logNetworkInfo("TALKY1: \(peer.name) non risponde dopo \(fatti) tentativi")
            return
        }
        queue.asyncAfter(deadline: .now() + Tentativi.attesa(prima: fatti + 1)) { [weak self] in
            DispatchQueue.main.async {
                guard let self, let ancora = self.annunciati[peer.id] else { return }
                self.queue.async {
                    guard self.started, self.connections[ancora.id] == nil else { return }
                    self.logger.logNetworkInfo("TALKY1: richiamo \(ancora.name), tentativo \(fatti + 1)")
                    Funnel.log(Funnel.connectionRetry, ["attempt": fatti + 1, "transport": "talky1"])
                    self.connect(to: ancora)
                }
            }
        }
    }

    private static func negatoDalPermesso(_ error: NWError) -> Bool {
        if case .dns(let code) = error, code == policyDenied { return true }
        return false
    }

    private static func motivo(_ error: NWError) -> String {
        if negatoDalPermesso(error) { return "permission" }
        if case .posix(let code) = error {
            switch code {
            case .ETIMEDOUT: return "timeout"
            case .ECONNREFUSED: return "refused"
            default: break
            }
        }
        return "network"
    }

    private func sendHello(on connection: NWConnection) {
        sendFrame(Talky1.riga("HELLO", ["uid": uid, "name": deviceName, "channel": currentChannelID,
                                        Trasmissione.Chiave.ricevuta: "1"]), on: connection)
    }

    private func sendFrame(_ payload: Data, on connection: NWConnection, voice: Bool = false) {
        connection.send(content: Talky1.frame(payload), completion: .contentProcessed { [weak self] error in
            if let error {
                self?.logger.logNetworkError(error, context: "Cross-platform frame send")
                if voice { Faults.shared.report(.voiceNotSent, "talky1", error) }
            }
        })
    }

    private func receiveFrame(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] header, _, isComplete, error in
            guard let self else { return }
            if let error {
                self.logger.logNetworkError(error, context: "Cross-platform frame header receive")
                connection.cancel()
                return
            }
            // L'altro ha chiuso: tenerla aperta lo lasciava "collegato" per sempre, e non lo si richiamava piu'.
            guard let header, let length = Talky1.lunghezza(header) else { return connection.cancel() }

            connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] payload, _, payloadComplete, payloadError in
                guard let self else { return }
                if let payloadError {
                    self.logger.logNetworkError(payloadError, context: "Cross-platform frame payload receive")
                    connection.cancel()
                    return
                }
                if let payload {
                    self.handleFrame(payload, from: connection)
                }
                if payloadComplete {
                    connection.cancel()
                } else {
                    self.receiveFrame(on: connection)
                }
            }

            if isComplete {
                connection.cancel()
            }
        }
    }

    private func handleFrame(_ payload: Data, from connection: NWConnection) {
        if let message = Talky1.messaggio(payload) {
            handleMessage(message, from: connection)
            return
        }

        let chiave = ObjectIdentifier(connection)
        if inArrivo[chiave]?.doppione == true { return }
        guard let uid = peerUID(of: connection), canalePerPeer[uid] == currentChannelID else { return }

        guard var corrente = inArrivo[chiave] else { return suona(payload, di: nil) }
        if corrente.dalVivo == nil { corrente.dalVivo = turno.prende(chiave) }
        if corrente.dalVivo == true {
            turno.parla(chiave)
            suona(payload, di: corrente)
        }
        corrente.ricevuti += payload.count
        let spazio = VoiceMessage.pcm16Bytes - corrente.pcm16.count
        if spazio > 0 { corrente.pcm16.append(payload.prefix(spazio)) }
        inArrivo[chiave] = corrente
        if !corrente.flusso, corrente.ricevuti >= corrente.attesi {
            concludi(connection)
        }
    }

    private func suona(_ pcm16: Data, di messaggio: InArrivo?) {
        let floatPCM = Talky1.float32(pcm16)
        guard !floatPCM.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.audioManager.playReceivedAudio(floatPCM, talker: messaggio.map { self.nome(di: $0) })
        }
    }

    /// Un messaggio e' finito, intero o no: tocca a chi aspettava. Su `queue`.
    private func passaIlTurno(_ finito: InArrivo, da connection: NWConnection) {
        turno.lascia(ObjectIdentifier(connection))
        if finito.dalVivo == false { turno.aspetta(finito) }
        suonaChiAspettava()
    }

    private func suonaChiAspettava() {
        turno.pronte().forEach { suona($0.pcm16, di: $0) }
        guard turno.aspettaQualcuno else { return }
        queue.asyncAfter(deadline: .now() + Turno<InArrivo>.pazienza) { [weak self] in self?.suonaChiAspettava() }
    }

    /// Chiude il messaggio in arrivo su questa connessione e, se ha ancora
    /// tratte da fare, lo passa al ponte. Su `queue`.
    private func concludi(_ connection: NWConnection, intero: Bool = true) {
        guard let finito = inArrivo.removeValue(forKey: ObjectIdentifier(connection)), !finito.doppione else { return }
        avvisaFine(finito)
        passaIlTurno(finito, da: connection)
        guard let trasmissione = finito.trasmissione else { return }
        if intero, finito.ricevuti > 0 { ricevuta(trasmissione, su: connection) }
        // Da qui le altre copie sono doppioni: prima no, perche' se questa si
        // fosse interrotta una copia intera da un ponte doveva ancora passare.
        Ponte.shared.completa(trasmissione.id)
        guard trasmissione.ttl > 1, !finito.pcm16.isEmpty,
              let da = finito.peerUID, canalePerPeer[da] == currentChannelID else { return }
        let audio = Talky1.float32(finito.pcm16)
        DispatchQueue.main.async { [weak self] in
            self?.daInoltrare?(trasmissione, audio, da)
        }
    }

    private func ricevuta(_ trasmissione: Trasmissione, su connection: NWConnection) {
        guard trasmissione.vuoleRicevuta else { return }
        sendFrame(Talky1.riga("AUDIO_ACK", [Trasmissione.Chiave.id: trasmissione.id]), on: connection)
    }

    /// Una connessione si chiude con un messaggio a meta': non lo si segna come
    /// arrivato, cosi' una copia intera da un altro ponte si suona. Su `queue`.
    private func abbandonaInArrivo(_ connection: NWConnection) {
        guard let rimasto = inArrivo.removeValue(forKey: ObjectIdentifier(connection)), !rimasto.doppione else { return }
        avvisaFine(rimasto)
        passaIlTurno(rimasto, da: connection)
        guard let trasmissione = rimasto.trasmissione else { return }
        Ponte.shared.abbandona(trasmissione.id)
    }

    /// Il nome di chi parla davvero: se il messaggio passa da un ponte non e' il peer collegato.
    private func nome(di messaggio: InArrivo) -> String {
        if let origine = messaggio.trasmissione?.nomeOrigine, !origine.isEmpty { return origine }
        return peers.first { $0.id == messaggio.peerUID }?.name ?? "Talky"
    }

    private func avvisaFine(_ messaggio: InArrivo) {
        guard let uid = messaggio.peerUID, canalePerPeer[uid] == currentChannelID else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Da PCM16 a Float32 i byte raddoppiano.
            let nome = self.nome(di: messaggio)
            self.finisce?(nome, messaggio.ricevuti * 2)
            LastVoice.shared.keep(messaggio.pcm16, float: false, from: nome)
        }
    }

    private func peerUID(of connection: NWConnection) -> String? {
        connections.first { $0.value.contains { $0 === connection } }?.key
    }

    private func handleMessage(_ message: (tipo: String, campi: [String: String]), from connection: NWConnection) {
        switch message.tipo {
        case "HELLO":
            let peer = Peer(
                id: message.campi["uid"] ?? UUID().uuidString,
                name: message.campi["name"] ?? "Android",
                host: "tcp",
                port: 0,
                channel: message.campi["channel"] ?? Constant.defaultChannel
            )
            guard peer.channel == currentChannelID else {
                logger.logNetworkInfo("Cross-platform HELLO da \(peer.name) su un altro canale: chiusa")
                connection.cancel()
                return
            }
            canalePerPeer[peer.id] = peer.channel
            conosciuti.insert(peer.id)
            if message.campi[Trasmissione.Chiave.ricevuta] == "1" { Ricevute.shared.risponde(peer.id) }
            var vive = connections[peer.id] ?? []
            if !vive.contains(where: { $0 === connection }) { vive.append(connection) }
            connections[peer.id] = vive
            if collegatoDal[peer.id] == nil { collegatoDal[peer.id] = Date() }
            publishConnectionCount()
            upsert(peer)
            Funnel.once(Funnel.connectionEstablished, ["transport": "talky1"])
            logger.logNetworkInfo("Cross-platform HELLO ricevuto da \(peer.name)")
        case "HEARTBEAT":
            break
        case "AUDIO_META":
            // Un messaggio rimasto aperto (flusso senza AUDIO_END) si chiude qui.
            if inArrivo[ObjectIdentifier(connection)] != nil { concludi(connection, intero: false) }
            let trasmissione = Trasmissione(campi: message.campi)
            let doppione = trasmissione.map { !Ponte.shared.inizia($0.id) } ?? false
            let messaggio = InArrivo(
                trasmissione: trasmissione,
                peerUID: peerUID(of: connection),
                flusso: message.campi[Trasmissione.Chiave.flusso] == "1",
                attesi: message.campi["byteCount"].flatMap(Int.init) ?? 0,
                doppione: doppione
            )
            inArrivo[ObjectIdentifier(connection)] = messaggio
            // Gia' qui da un'altra strada: chi l'ha mandato non deve crederlo perso.
            if doppione, let trasmissione {
                Ponte.shared.quandoArrivato(trasmissione.id, su: queue) { [weak self] in self?.ricevuta(trasmissione, su: connection) }
            }
            if !doppione, let uid = messaggio.peerUID, canalePerPeer[uid] == currentChannelID {
                DispatchQueue.main.async { [weak self] in
                    guard let self else { return }
                    self.comincia?(self.nome(di: messaggio))
                }
            }
            logger.logAudioInfo(doppione ? "Cross-platform doppione scartato" : "Cross-platform audio in arrivo")
        case "AUDIO_END":
            concludi(connection)
        case "AUDIO_ACK":
            guard let id = message.campi[Trasmissione.Chiave.id], let peer = peerUID(of: connection) else { return }
            Ricevute.shared.arrivato(id, a: peer, via: "talky1")
        default:
            logger.logNetworkDebug("Cross-platform messaggio non gestito: \(message.tipo)")
        }
    }

    private func upsert(_ peer: Peer) {
        DispatchQueue.main.async {
            self.peers.removeAll { $0.id == peer.id }
            self.peers.append(peer)
        }
    }

    private func remove(connection: NWConnection) {
        abbandonaInArrivo(connection)
        var removedIDs: [String] = []
        for (id, vive) in connections where vive.contains(where: { $0 === connection }) {
            let rimaste = vive.filter { $0 !== connection }
            if rimaste.isEmpty {
                connections.removeValue(forKey: id)
                canalePerPeer.removeValue(forKey: id)
                removedIDs.append(id)
            } else {
                connections[id] = rimaste
            }
        }
        publishConnectionCount()
        guard !removedIDs.isEmpty else { return }

        for id in removedIDs {
            Ricevute.shared.perso(id)
            // Un collegamento durato davvero apre una serie nuova; chi chiude appena risponde (gruppo pieno) no.
            if let dal = collegatoDal.removeValue(forKey: id), Date().timeIntervalSince(dal) > 30 { giriFalliti[id] = nil }
        }
        DispatchQueue.main.async {
            self.peers.removeAll { removedIDs.contains($0.id) }
            // Bonjour annuncia una volta sola: chi e' ancora qui va rimesso in elenco e richiamato.
            for peer in removedIDs.compactMap({ self.annunciati[$0] }) {
                self.peers.append(peer)
                self.queue.async { self.richiama(peer, dopo: "lost") }
            }
        }
    }

    private func publishConnectionCount() {
        let count = connections.count
        let ids = Set(connections.keys)
        DispatchQueue.main.async {
            if count > 0, self.connectedPeerCount == 0 { self.audioManager.prendiSessione() }
            self.connectedPeerCount = count
            self.connectedPeerIDs = ids
        }
    }

    private func setStatus(_ status: String) {
        DispatchQueue.main.async {
            self.status = status
        }
    }

}

extension TalkyCrossPlatformManager: NetServiceDelegate {
    func netServiceDidPublish(_ sender: NetService) {
        logger.logNetworkInfo("Cross-platform service published: \(sender.name)")
        queue.async { self.attesaRiprova = 5 }
    }

    func netService(_ sender: NetService, didNotPublish errorDict: [String : NSNumber]) {
        logger.logNetworkWarning("Cross-platform service publish failed: \(errorDict)")
        caduto("publish", errorDict)
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        defer { rilascia(sender) }
        guard sender.name.hasPrefix("Talky iPhone") == false else { return }
        // Mai chiamare se stessi o un peer gia' collegato con un altro nome.
        let peerUID = sender.txtRecordData().flatMap(NetService.dictionary(fromTXTRecord:))?["uid"]
            .flatMap { String(data: $0, encoding: .utf8) }
        guard peerUID != uid else { return }

        let txtData = sender.txtRecordData().flatMap(NetService.dictionary(fromTXTRecord:))
        let proto = txtData?[Constant.txtProtocolKey].flatMap { String(data: $0, encoding: .utf8) }
        guard proto == Constant.txtProtocolValue else { return }

        let peerChannel = txtData?["channel"].flatMap { String(data: $0, encoding: .utf8) } ?? Constant.defaultChannel
        guard peerChannel == currentChannelID else { return }

        let host = sender.hostName ?? ""
        guard !host.isEmpty else { return }

        let peer = Peer(
            id: txtData?["uid"].flatMap { String(data: $0, encoding: .utf8) } ?? sender.name,
            name: txtData?["name"].flatMap { String(data: $0, encoding: .utf8) } ?? sender.name,
            host: host,
            port: sender.port,
            channel: peerChannel
        )
        serviceNameToPeerID[sender.name] = peer.id
        annunciati[peer.id] = peer
        upsert(peer)
        Funnel.once(Funnel.peerFound, ["transport": "talky1"])
        queue.async { [weak self] in
            guard let self else { return }
            // Gia' collegati (magari e' stato lui a chiamare): niente doppione.
            guard self.connections[peer.id] == nil else { return }
            self.giriFalliti[peer.id] = nil
            self.connect(to: peer)
        }
    }

    /// Ferma la ricerca e la rilascia al giro dopo: CFNetwork sta ancora usando il servizio mentre ci avvisa.
    private func rilascia(_ service: NetService) {
        service.stop()
        DispatchQueue.main.async { self.resolvingServices.removeAll { $0 === service } }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String : NSNumber]) {
        rilascia(sender)
        logger.logNetworkWarning("Cross-platform resolve failed: \(errorDict)")
        // Bonjour lo annuncia una volta sola: senza richiederlo quel telefono resta invisibile.
        let nome = sender.name, fatti = (nonRisolti[nome] ?? 0) + 1
        guard visibili.contains(nome), fatti < 4 else { return }
        nonRisolti[nome] = fatti
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.visibili.contains(nome) == true { self?.risolvi(NetService(domain: sender.domain, type: sender.type, name: nome)) }
        }
    }
}

extension TalkyCrossPlatformManager: NetServiceBrowserDelegate {
    func netServiceBrowserWillSearch(_ browser: NetServiceBrowser) {
        logger.logNetworkInfo("Cross-platform browser avviato")
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        visibili.insert(service.name)
        nonRisolti[service.name] = nil
        risolvi(service)
    }

    private func risolvi(_ service: NetService) {
        service.delegate = self
        resolvingServices.append(service)
        service.resolve(withTimeout: 5.0)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        visibili.remove(service.name)
        guard let peerID = serviceNameToPeerID.removeValue(forKey: service.name) else { return }
        annunciati[peerID] = nil
        DispatchQueue.main.async {
            self.peers.removeAll { $0.id == peerID }
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String : NSNumber]) {
        logger.logNetworkWarning("Cross-platform browser failed: \(errorDict)")
        caduto("search", errorDict)
    }

    /// Con Rete locale negata riprovare non serve: ci pensa `LocalNetworkGuard`, che lo dice a chi usa l'app.
    private func caduto(_ passo: String, _ errore: [String: NSNumber]) {
        let codice = errore[NetService.errorCode]?.int32Value ?? 0
        guard codice != Self.policyDenied else { return }
        Faults.shared.report(.searchFailed, "talky1 \(passo) \(codice)")
        queue.async { [weak self] in self?.riprova() }
    }
}
