//creato da Andrea Piani - 01/08/26 - https://www.andreapiani.com - WalkieEngine.swift
//  macTalky
//
//  Porta macOS del bridge TALKY1 (TalkyCrossPlatformManager su iOS,
//  CrossPlatformWalkieManager su Android). Stesso protocollo di rete:
//  Bonjour `_walkie-talkie._tcp.` + TCP con frame [len UInt32 BE][payload],
//  messaggi testuali "TALKY1|TYPE|k=v|k=v\n" e audio PCM16LE mono 48kHz.
//
//  A differenza di iOS (dove Multipeer resta il transport primario
//  iPhone-iPhone), su macOS questo È il transport: parla con iPhone,
//  Android e altri Mac attraverso lo stesso endpoint TALKY1.

import Foundation
import Network
import AVFoundation
import Combine
import AppKit

final class WalkieEngine: NSObject, ObservableObject {
    static let shared = WalkieEngine()

    private enum Constant {
        static let serviceType = "_walkie-talkie._tcp."
        static let serviceDomain = "local."
        static let txtProtocolKey = "proto"
        static let txtProtocolValue = "talky1"
        static let defaultChannel = "public"
        static let sampleRate: Double = 48000
        /// Jitter buffer prima di far partire il player node su uno stream a
        /// frame piccoli (Android). Sotto questa soglia si parte comunque dopo
        /// `prerollTimeout` — le trasmissioni brevissime non devono restare in coda.
        static let prerollSeconds: Double = 0.15
        static let prerollTimeout: Double = 0.12
        /// Silenzio dopo l'ultimo frame oltre il quale la ricezione è conclusa
        /// (il protocollo TALKY1 non ha un marcatore di fine trasmissione).
        static let receiveTailSeconds: Double = 0.35
        /// Margine oltre la durata dell'audio ancora in coda dopo il quale la
        /// ricezione viene chiusa comunque. Serve da salvagente: se i completion
        /// del player node non arrivano più (tipico se il device audio di output
        /// cambia a metà ricezione) `isReceiving` resterebbe alto per sempre e,
        /// essendo il PTT half-duplex, bloccherebbe il microfono fino al riavvio.
        static let receiveHardTimeout: Double = 2
        /// Intervallo di riconciliazione dei peer scoperti ma non connessi.
        static let reconnectInterval: Double = 5
        /// Oltre questa attesa una connessione uscente è considerata persa e
        /// il peer torna candidabile per un nuovo tentativo.
        static let connectAttemptTimeout: Double = 10
        /// Annuncio o ascolto falliti: si riprova da soli dopo questo tempo.
        static let retryAfter: Double = 5
    }

    struct Peer: Identifiable, Equatable {
        let id: String
        let name: String
        let host: String
        let port: Int
        let channel: String
    }

    // MARK: - Published state (UI)

    @Published private(set) var peers: [Peer] = []
    @Published private(set) var connectedPeerCount: Int = 0
    @Published private(set) var connectedPeerIDs: Set<String> = []
    @Published private(set) var status: String = MacString.stStandby.text
    @Published private(set) var isNetworkActive = false
    @Published private(set) var isTransmitting = false
    @Published private(set) var isReceiving = false
    @Published private(set) var hasMicPermission = false

    /// Vero quando l'utente ha gia' detto di no. Conta perche' da quel momento
    /// `requestAccess` ritorna subito `false` senza mostrare nulla: il prompt di
    /// sistema si presenta una volta sola, quindi un bottone che "chiede il
    /// permesso" diventa un vicolo cieco e va sostituito da un rimando alle
    /// Impostazioni di Sistema. Deve essere @Published e non calcolato: dopo un
    /// rifiuto `hasMicPermission` resta false — non cambia — quindi da solo non
    /// farebbe ridisegnare la vista che deve cambiare bottone.
    @Published private(set) var micPermissionDenied = false
    /// Livello RMS 0...1 del microfono durante la trasmissione (per il VU meter).
    @Published private(set) var inputLevel: Float = 0
    /// Secondi trascorsi dall'inizio della trasmissione corrente.
    @Published private(set) var transmitElapsed: Double = 0

    // MARK: - Private

    private let logger = Logger.shared
    private let queue = DispatchQueue(label: "talky.mac.network", qos: .userInitiated)
    private let uid = Ponte.shared.uidLocale
    private var deviceName: String {
        SettingsManager.shared.deviceDisplayName
    }

    private var listener: NWListener?
    private var netService: NetService?
    private var browser: NetServiceBrowser?
    private var resolvingServices: [NetService] = []
    /// Annunciati adesso, e quante volte non si e' riusciti a sapere il loro indirizzo. Sul main.
    private var visible: Set<String> = []
    private var unresolved: [String: Int] = [:]
    private var started = false
    /// Chiesto dall'utente: se il collegamento cade da solo si riprova, se l'ha spento lui no.
    private var wanted = false
    private let path = NWPathMonitor()
    private var lastPath: String?
    private var connections: [String: NWConnection] = [:]

    // Roster di discovery (tutto isolato su `queue`). Bonjour annuncia un peer
    // una volta sola: se il TCP cade, nessun nuovo evento `didFind` arriva, per
    // cui la riconnessione deve partire da qui e non dal browser.
    private var discovered: [String: Peer] = [:]
    private var serviceNameToPeerID: [String: String] = [:]
    /// peerID → tentativo di connessione uscente in volo. Tenere anche la
    /// NWConnection permette di chiudere quella bloccata prima di riprovare,
    /// altrimenti ogni giro del timer ne accumulerebbe una nuova.
    private var connecting: [String: (started: Date, connection: NWConnection)] = [:]
    private var reconnectTimer: DispatchSourceTimer?

    // Ponte A-B-C (tutto su `queue`): il Mac ritrasmette agli altri peer quello
    // che riceve, una tratta in meno, cosi' un Android e un iPhone che non si
    // vedono si parlano passando da qui.
    private let ponte = Ponte.shared
    /// Il messaggio che sta arrivando su ogni connessione, fra AUDIO_META e la
    /// sua fine: si ritrasmette solo intero.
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
    }
    private var inArrivo: [ObjectIdentifier: InArrivo] = [:]
    private var turno = Turno<InArrivo>()

    // Audio capture
    private var captureEngine: AVAudioEngine?
    private let captureAccumulator = PCMAccumulator(seconds: VoiceMessage.longest)
    private var transmitTimer: Timer?
    private var transmitStartDate: Date?

    // Audio playback (streaming, main thread)
    //
    // Android trasmette a raffica frame PCM piccoli (~2048 campioni ≈ 43 ms)
    // per tutta la durata della pressione; iOS invia invece l'intera
    // trasmissione in un frame solo. Un engine per frame spezzerebbe l'audio
    // Android in continuazione, quindi engine e player node sono persistenti e
    // i buffer vengono semplicemente accodati.
    private var playbackEngine: AVAudioEngine?
    private var playbackNode: AVAudioPlayerNode?
    private var duckedRadioVolume: Float?
    /// Frame accodati al player node e non ancora riprodotti.
    private var queuedFrames = 0
    /// True dopo il `play()` della ricezione corrente (post pre-roll).
    private var playbackStarted = false
    private var lastAudioArrival = Date.distantPast
    /// Quando finira' di suonare tutto quello che e' in coda.
    private var playbackEnd = Date.distantPast
    private var receiveWatchdog: Timer?
    private lazy var playbackFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32,
                                                    sampleRate: Constant.sampleRate,
                                                    channels: 1,
                                                    interleaved: false)

    private var ownServiceName: String { "Talky Mac \(uid.prefix(4))" }

    private var currentChannelID: String {
        UserDefaults.standard.string(forKey: "private_channel_id") ?? Constant.defaultChannel
    }

    private override init() {
        super.init()
        refreshMicPermission()
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
            let engine = note.object as AnyObject
            MainActor.assumeIsolated { self?.audioDeviceChanged(engine) }
        }
        // Dopo lo stop del Mac le connessioni sembrano vive e l'annuncio non c'e' piu'.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: nil) { [weak self] _ in
            self?.queue.async { self?.restart(status: MacString.stStarting.text) }
        }
        path.pathUpdateHandler = { [weak self] path in self?.networkChanged(path) }
        path.start(queue: queue)
    }

    /// Un altro Wi-Fi, o il cavo al posto del Wi-Fi: gli indirizzi risolti prima non valgono piu'. Su `queue`.
    private func networkChanged(_ path: NWPath) {
        guard path.status == .satisfied else { return }
        let local = path.availableInterfaces.filter { $0.type == .wifi || $0.type == .wiredEthernet }.map(\.name)
        let now = (local + path.gateways.map { "\($0)" }).sorted().joined(separator: " ")
        defer { lastPath = now }
        guard let lastPath, lastPath != now else { return }
        restart(status: MacString.stStarting.text)
    }

    // MARK: - Lifecycle

    func start() {
        queue.async { [weak self] in
            guard let self else { return }
            self.wanted = true
            guard !self.started else { return }
            self.started = true
            self.setStatus(MacString.stStarting.text)
            self.startListener()
            // Se il listener non è nemmeno partito, `startListener` ha già fatto
            // teardown e azzerato `started`: non avviare browser e timer.
            guard self.started else { return }
            self.startBrowsing()
            self.startReconnectTimer()
        }
        // `isNetworkActive` NON viene alzato qui: la lampada NET deve accendersi
        // solo quando il listener è davvero in `.ready` e Bonjour ha pubblicato,
        // altrimenti un listener fallito resta indistinguibile da uno attivo.
    }

    func stop() {
        queue.async { [weak self] in
            self?.wanted = false
            self?.teardown(status: MacString.stStandby.text)
        }
    }

    /// Smonta tutto e riprova fra poco, se nel frattempo nessuno l'ha spento. Su `queue`.
    private func restart(status: String, after: Double = 0.4) {
        guard wanted else { return }
        teardown(status: status)
        queue.asyncAfter(deadline: .now() + after) { [weak self] in
            if self?.wanted == true { self?.start() }
        }
    }

    /// Smonta listener, Bonjour, connessioni e timer. Da chiamare su `queue`.
    private func teardown(status: String) {
        listener?.cancel()
        listener = nil
        for connection in connections.values { abbandonaInArrivo(connection) }
        connections.values.forEach { $0.cancel() }
        connections.removeAll()
        inArrivo.removeAll()
        discovered.removeAll()
        serviceNameToPeerID.removeAll()
        connecting.values.forEach { $0.connection.cancel() }
        connecting.removeAll()
        reconnectTimer?.cancel()
        reconnectTimer = nil
        publishConnectionCount()
        started = false
        setStatus(status)

        // NetService e browser sono schedulati sul main runloop e il browser
        // lo assegna `startBrowsing` dal main: si fermano e si azzerano lì.
        let service = netService
        netService = nil
        DispatchQueue.main.async {
            service?.stop()
            self.browser?.stop()
            self.browser = nil
            // Rilasciate a metà ricerca, CFNetwork le richiama quando non ci sono più.
            self.resolvingServices.forEach { $0.stop() }
            // `resolvingServices` è toccato solo dai delegate NetService, che
            // girano sul main runloop: svuotarlo da `queue` sarebbe una race.
            self.resolvingServices.removeAll()
            self.visible.removeAll()
            self.peers.removeAll()
            self.isNetworkActive = false
            self.endReceiving()
        }
    }

    /// Riavvia pubblicazione e browsing dopo un cambio canale (pubblico ↔ privato).
    func channelDidChange() {
        stop()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.start()
        }
    }

    // MARK: - Microphone permission

    func refreshMicPermission() {
        let status = AVCaptureDevice.authorizationStatus(for: .audio)
        hasMicPermission = status == .authorized
        micPermissionDenied = status == .denied || status == .restricted
    }

    /// `completion` viene chiamato sul main thread **dopo** che l'utente ha
    /// risposto al prompt di sistema. Serve all'onboarding, che non deve
    /// avanzare prima della risposta (guideline 5.1.1(iv)).
    func requestMicPermission(completion: (() -> Void)? = nil) {
        AVCaptureDevice.requestAccess(for: .audio) { [weak self] granted in
            DispatchQueue.main.async {
                self?.hasMicPermission = granted
                self?.micPermissionDenied = !granted
                self?.logger.logAudioInfo("Permesso microfono macOS: \(granted ? "concesso" : "negato")")
                completion?()
            }
        }
    }

    // MARK: - Push-to-talk

    func startTransmitting() {
        guard !isTransmitting else { return }
        guard hasMicPermission else {
            requestMicPermission()
            return
        }
        guard connectedPeerCount > 0 else {
            setStatus(MacString.stNoPeers.text)
            return
        }
        // Half-duplex, come una radio vera: aprire il microfono mentre un peer
        // sta parlando farebbe rientrare dagli altoparlanti la voce ricevuta.
        guard !isReceiving else {
            setStatus(MacString.stBusy.text)
            return
        }

        LastVoice.shared.stop()
        captureAccumulator.reset()
        do {
            try openMicrophone()
        } catch {
            logger.logAudioError(error, context: "Avvio capture engine")
            Faults.shared.report(.micFailed, "walkie", error)
            return
        }

        isTransmitting = true
        transmitStartDate = Date()
        transmitElapsed = 0
        setStatus(MacString.stTransmitting.text)
        logger.logAudioInfo("Trasmissione PTT avviata")

        transmitTimer?.invalidate()
        let timer = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            guard let self, let start = self.transmitStartDate else { return }
            self.transmitElapsed = Date().timeIntervalSince(start)
            if self.transmitElapsed >= VoiceMessage.longest {
                self.stopTransmitting()
            }
        }
        // `.common`: il PTT si tiene premuto col mouse, quindi il run loop è in
        // event tracking e un timer in modalità default si fermerebbe proprio
        // lì: cronometro fermo e limite di durata che non scatta.
        RunLoop.main.add(timer, forMode: .common)
        transmitTimer = timer
    }

    private func openMicrophone() throws {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        guard let format = input.micFormat else { throw MicProblem.noInput }
        let resampler = VoiceResampler()
        let accumulator = captureAccumulator
        do {
            try input.tapMic(format: format) { [weak self] buffer, _ in
                let voice = resampler.pcm(from: buffer)
                guard !voice.isEmpty else { return }
                accumulator.append(voice)
                let power = voice.withUnsafeBytes { $0.bindMemory(to: Float32.self).reduce(0) { $0 + $1 * $1 } }
                let rms = sqrt(power / Float(voice.count / MemoryLayout<Float32>.size))
                DispatchQueue.main.async { self?.inputLevel = min(1, rms * 4) }
            }
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        captureEngine = engine
    }

    /// Cuffie collegate o staccate: macOS ferma il motore. Si riapre senza buttare la voce gia' detta.
    private func audioDeviceChanged(_ engine: AnyObject) {
        if isTransmitting, engine === captureEngine {
            captureEngine?.inputNode.removeTap(onBus: 0)
            captureEngine?.stop()
            do {
                try openMicrophone()
            } catch {
                Faults.shared.report(.micFailed, "walkie device changed", error)
                stopTransmitting()
            }
        } else if isReceiving, engine === playbackEngine {
            do {
                try playbackEngine?.start()
                if playbackStarted { playbackNode?.playIfRunning() }
            } catch {
                Faults.shared.report(.voiceNotPlayed, "walkie device changed", error)
                endReceiving()
            }
        }
    }

    func stopTransmitting() {
        guard isTransmitting else { return }

        transmitTimer?.invalidate()
        transmitTimer = nil
        transmitStartDate = nil

        if let engine = captureEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
        }
        captureEngine = nil

        isTransmitting = false
        inputLevel = 0
        setStatus(MacString.stReady.text)

        let floatPCM = captureAccumulator.drain()
        if transmitElapsed >= 1, Faults.isDead(floatPCM) { Faults.shared.report(.micSilent, "walkie") }
        guard !floatPCM.isEmpty else {
            logger.logAudioInfo("Trasmissione vuota, nessun invio")
            return
        }
        sendAudio(floatPCM: floatPCM)
        logger.logAudioInfo("Trasmissione PTT conclusa: \(floatPCM.count) bytes Float32 @48k")
    }

    // MARK: - Wire send (identico a iOS TalkyCrossPlatformManager)

    func sendAudio(floatPCM data: Data) {
        queue.async { [weak self] in
            guard let self else { return }
            guard !self.connections.isEmpty else {
                // Se n'e' andato mentre si parlava: chi ha parlato deve saperlo.
                self.setStatus(MacString.stNoPeers.text)
                return
            }

            let pcm16 = Talky1.pcm16(data)
            guard !pcm16.isEmpty else { return }

            var trasmissione = Trasmissione.nuova(nome: self.deviceName)
            trasmissione.raggiunti.formUnion(self.connections.keys.map(Ponte.idCorto))
            // Se ci torna indietro da un ponte non va suonato a chi l'ha detto.
            self.ponte.segna(trasmissione.id)
            Ricevute.shared.partito(trasmissione.id, a: self.connections.keys, via: "talky1", byte: pcm16.count)
            self.manda(pcm16, trasmissione: trasmissione, a: Array(self.connections.values))
            Task { @MainActor in ReviewPrompt.shared.recordTransmission() }

            self.logger.logAudioInfo("TALKY1 audio inviato: \(pcm16.count) bytes a \(self.connections.count) peer")
        }
    }

    /// I frame partono di seguito sulla stessa coda, quindi un messaggio
    /// ritrasmesso non si infila mai in mezzo a un altro. Su `queue`.
    private func manda(_ pcm16: Data, trasmissione: Trasmissione, a destinatari: [NWConnection]) {
        let frame = Talky1.voce(pcm16, trasmissione)
        for connection in destinatari { frame.forEach { sendFrame($0, on: connection, voice: true) } }
    }

    private func suona(_ pcm16: Data) {
        let floatPCM = Talky1.float32(pcm16)
        guard !floatPCM.isEmpty else { return }
        DispatchQueue.main.async { [weak self] in self?.playReceivedAudio(floatPCM) }
    }

    /// Un messaggio e' finito, intero o no: tocca a chi aspettava. Su `queue`.
    private func passaIlTurno(_ finito: InArrivo, da connection: NWConnection) {
        turno.lascia(ObjectIdentifier(connection))
        if finito.dalVivo == false { turno.aspetta(finito) }
        suonaChiAspettava()
    }

    private func suonaChiAspettava() {
        turno.pronte().forEach { suona($0.pcm16) }
        guard turno.aspettaQualcuno else { return }
        queue.asyncAfter(deadline: .now() + Turno<InArrivo>.pazienza) { [weak self] in self?.suonaChiAspettava() }
    }

    /// Chiude il messaggio in arrivo su questa connessione e, se ha ancora
    /// tratte da fare, lo ritrasmette a chi non l'ha gia' avuto. Su `queue`.
    private func concludi(_ connection: NWConnection, intero: Bool = true) {
        guard let finito = inArrivo.removeValue(forKey: ObjectIdentifier(connection)),
              !finito.doppione else { return }
        ricorda(finito)
        passaIlTurno(finito, da: connection)
        guard let trasmissione = finito.trasmissione else { return }
        if intero, !finito.pcm16.isEmpty { ricevuta(trasmissione, su: connection) }
        // Da qui le altre copie sono doppioni; prima no, se questa si fosse
        // interrotta una copia intera da un altro ponte doveva ancora passare.
        ponte.completa(trasmissione.id)
        guard trasmissione.ttl > 1, !finito.pcm16.isEmpty else { return }
        let da = finito.peerUID
        let scelte = connections.filter { id, _ in
            id != da && !trasmissione.raggiunti.contains(Ponte.idCorto(id))
        }
        guard !scelte.isEmpty else { return }
        var uscita = trasmissione.perIlPonte(arrivataDa: da)
        uscita.raggiunti.formUnion(scelte.keys.map(Ponte.idCorto))
        manda(finito.pcm16, trasmissione: uscita, a: Array(scelte.values))
        logger.logAudioInfo("Ponte: ritrasmesso a \(scelte.count) peer (ttl \(uscita.ttl))")
    }

    private func ricevuta(_ trasmissione: Trasmissione, su connection: NWConnection) {
        guard trasmissione.vuoleRicevuta else { return }
        sendFrame(Talky1.riga("AUDIO_ACK", [Trasmissione.Chiave.id: trasmissione.id]), on: connection)
    }

    /// Connessione chiusa con un messaggio a meta': non si segna come arrivato,
    /// cosi' una copia intera da un altro ponte si suona. Su `queue`.
    private func abbandonaInArrivo(_ connection: NWConnection) {
        guard let rimasto = inArrivo.removeValue(forKey: ObjectIdentifier(connection)),
              !rimasto.doppione else { return }
        ricorda(rimasto)
        passaIlTurno(rimasto, da: connection)
        guard let trasmissione = rimasto.trasmissione else { return }
        ponte.abbandona(trasmissione.id)
    }

    /// Il messaggio resta da riascoltare, col nome di chi l'ha detto davvero.
    private func ricorda(_ messaggio: InArrivo) {
        DispatchQueue.main.async {
            let origine = messaggio.trasmissione?.nomeOrigine ?? ""
            let nome = origine.isEmpty ? self.peers.first { $0.id == messaggio.peerUID }?.name ?? "Talky" : origine
            LastVoice.shared.keep(messaggio.pcm16, float: false, from: nome)
        }
    }

    // MARK: - Listener / Bonjour

    private func startListener() {
        do {
            let listener = try NWListener(using: Talky1.connessione)
            self.listener = listener

            listener.newConnectionHandler = { [weak self] connection in
                self?.handleIncoming(connection)
            }

            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                // Un cambio canale fa stop()+start(): senza questo controllo il
                // `.cancelled` del listener vecchio potrebbe arrivare dopo il
                // `.ready` di quello nuovo e spegnere la lampada NET.
                guard self.listener === listener else { return }
                switch state {
                case .ready:
                    if let port = listener.port {
                        self.publishService(port: Int(port.rawValue))
                        self.setStatus(MacString.stReadyPort.format(Int(port.rawValue)))
                        DispatchQueue.main.async { self.isNetworkActive = true }
                    }
                case .failed(let error):
                    self.logger.logNetworkError(error, context: "TALKY1 listener failed")
                    Faults.shared.report(.searchFailed, "talky1 listener", error)
                    self.restart(status: MacString.stListenerFailed.text, after: Constant.retryAfter)
                case .waiting:
                    // Senza rete: riparte da solo, e a `.ready` si annuncia di nuovo.
                    self.setStatus(MacString.stNetworkDown.text)
                    DispatchQueue.main.async { self.isNetworkActive = false }
                case .cancelled:
                    DispatchQueue.main.async { self.isNetworkActive = false }
                default:
                    break
                }
            }

            listener.start(queue: queue)
        } catch {
            logger.logNetworkError(error, context: "TALKY1 listener setup")
            Faults.shared.report(.searchFailed, "talky1 listener", error)
            restart(status: MacString.stNetworkDown.text, after: Constant.retryAfter)
        }
    }

    private func publishService(port: Int) {
        if let old = netService { DispatchQueue.main.async { old.stop() } }
        let service = NetService(
            domain: Constant.serviceDomain,
            type: Constant.serviceType,
            name: ownServiceName,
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
        // NetService è runloop-based: schedulato sul main runloop.
        DispatchQueue.main.async {
            service.schedule(in: .main, forMode: .common)
            service.publish()
        }
        netService = service
        logger.logNetworkInfo("TALKY1 Bonjour pubblicato su porta \(port) come \(ownServiceName)")
    }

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

    // MARK: - Connections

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

    /// Registra un peer risolto via Bonjour e prova a connettersi. Su `queue`.
    private func registerDiscovered(_ peer: Peer, serviceName: String) {
        discovered[peer.id] = peer
        serviceNameToPeerID[serviceName] = peer.id
        upsert(peer)
        connectIfNeeded(to: peer)
    }

    /// Apre una connessione uscente solo se non ce n'è già una viva o in volo.
    private func connectIfNeeded(to peer: Peer) {
        guard connections[peer.id] == nil else { return }
        if let attempt = connecting[peer.id] {
            guard Date().timeIntervalSince(attempt.started) >= Constant.connectAttemptTimeout else { return }
            // Tentativo precedente mai andato a buon fine: chiuderlo, altrimenti
            // resta appeso e se ne somma uno nuovo a ogni riconciliazione.
            attempt.connection.cancel()
            connecting.removeValue(forKey: peer.id)
        }

        let endpointHost = NWEndpoint.Host(peer.host)
        guard let endpointPort = NWEndpoint.Port(rawValue: UInt16(peer.port)) else { return }

        let connection = NWConnection(host: endpointHost, port: endpointPort, using: Talky1.connessione)
        connection.stateUpdateHandler = { [weak self] state in
            guard let self else { return }
            switch state {
            case .ready:
                self.sendHello(on: connection)
                self.receiveFrame(on: connection)
            case .failed, .cancelled:
                // Solo se è ancora IL tentativo tracciato: il cancel di un
                // tentativo vecchio arriva dopo che il nuovo è già registrato.
                if self.connecting[peer.id]?.connection === connection {
                    self.connecting.removeValue(forKey: peer.id)
                }
                self.remove(connection: connection)
            default:
                break
            }
        }
        connecting[peer.id] = (Date(), connection)
        connection.start(queue: queue)
    }

    /// Riconciliazione periodica: Bonjour annuncia un peer una volta sola, quindi
    /// dopo una caduta TCP nessun evento del browser rimetterebbe su il link.
    private func startReconnectTimer() {
        reconnectTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + Constant.reconnectInterval,
                       repeating: Constant.reconnectInterval)
        timer.setEventHandler { [weak self] in
            guard let self, self.started else { return }
            for (id, peer) in self.discovered where self.connections[id] == nil {
                self.connectIfNeeded(to: peer)
            }
        }
        reconnectTimer = timer
        timer.resume()
    }

    private func sendHello(on connection: NWConnection) {
        sendFrame(Talky1.riga("HELLO", ["uid": uid, "name": deviceName, "channel": currentChannelID,
                                        Trasmissione.Chiave.ricevuta: "1"]), on: connection)
    }

    private func sendFrame(_ payload: Data, on connection: NWConnection, voice: Bool = false) {
        connection.send(content: Talky1.frame(payload), completion: .contentProcessed { [weak self] error in
            if let error {
                self?.logger.logNetworkError(error, context: "TALKY1 frame send")
                if voice { Faults.shared.report(.voiceNotSent, "talky1", error) }
            }
        })
    }

    private func receiveFrame(on connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] header, _, isComplete, error in
            guard let self else { return }
            if error != nil { return connection.cancel() }
            guard let header, let length = Talky1.lunghezza(header) else { return connection.cancel() }

            connection.receive(minimumIncompleteLength: length, maximumLength: length) { [weak self] payload, _, payloadComplete, payloadError in
                guard let self else { return }
                if payloadError != nil { return connection.cancel() }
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
            // Prima ci si presenta: senza HELLO non si sa da che canale viene la voce.
            guard message.tipo == "HELLO" || connections.contains(where: { $0.value === connection }) else { return connection.cancel() }
            handleMessage(message, from: connection)
            return
        }
        guard connections.contains(where: { $0.value === connection }) else { return connection.cancel() }

        let chiave = ObjectIdentifier(connection)
        if inArrivo[chiave]?.doppione == true { return }

        guard var corrente = inArrivo[chiave] else { return suona(payload) }
        if corrente.dalVivo == nil { corrente.dalVivo = turno.prende(chiave) }
        if corrente.dalVivo == true {
            turno.parla(chiave)
            suona(payload)
        }
        let spazio = VoiceMessage.pcm16Bytes - corrente.pcm16.count
        if spazio > 0 { corrente.pcm16.append(payload.prefix(spazio)) }
        inArrivo[chiave] = corrente
        if !corrente.flusso, corrente.pcm16.count >= corrente.attesi {
            concludi(connection)
        }
    }

    private func handleMessage(_ message: (tipo: String, campi: [String: String]), from connection: NWConnection) {
        switch message.tipo {
        case "HELLO":
            let peer = Peer(
                id: message.campi["uid"] ?? UUID().uuidString,
                name: message.campi["name"] ?? "Talky device",
                host: "tcp",
                port: 0,
                channel: message.campi["channel"] ?? Constant.defaultChannel
            )
            // Chi chiama da un altro canale non entra: ascolterebbe una stanza
            // privata e, con il ponte, ci farebbe passare la voce di altri.
            guard peer.channel == currentChannelID else {
                logger.logNetworkInfo("TALKY1 HELLO da \(peer.name) su un altro canale: chiusa")
                connection.cancel()
                return
            }
            if message.campi[Trasmissione.Chiave.ricevuta] == "1" { Ricevute.shared.risponde(peer.id) }
            if let existing = connections[peer.id], existing !== connection {
                existing.cancel()
            }
            connections[peer.id] = connection
            // Se l'HELLO è arrivato su una connessione entrante mentre ne era in
            // volo una uscente verso lo stesso peer, quest'ultima va chiusa.
            if let attempt = connecting.removeValue(forKey: peer.id), attempt.connection !== connection {
                attempt.connection.cancel()
            }
            publishConnectionCount()
            upsert(peer)
            setStatus(MacString.stReady.text)
            logger.logNetworkInfo("TALKY1 HELLO ricevuto da \(peer.name)")
        case "HEARTBEAT":
            break
        case "AUDIO_META":
            // Un messaggio rimasto aperto (flusso senza AUDIO_END) si chiude qui.
            if inArrivo[ObjectIdentifier(connection)] != nil { concludi(connection, intero: false) }
            let trasmissione = Trasmissione(campi: message.campi)
            let doppione = trasmissione.map { !ponte.inizia($0.id) } ?? false
            inArrivo[ObjectIdentifier(connection)] = InArrivo(
                trasmissione: trasmissione,
                peerUID: connections.first { $0.value === connection }?.key,
                flusso: message.campi[Trasmissione.Chiave.flusso] == "1",
                attesi: message.campi["byteCount"].flatMap(Int.init) ?? 0,
                doppione: doppione
            )
            // Gia' qui da un'altra strada: chi l'ha mandato non deve crederlo perso.
            if doppione, let trasmissione {
                Ponte.shared.quandoArrivato(trasmissione.id, su: queue) { [weak self] in self?.ricevuta(trasmissione, su: connection) }
            }
            logger.logAudioInfo(doppione ? "TALKY1 doppione scartato" : "TALKY1 audio in arrivo")
        case "AUDIO_END":
            concludi(connection)
        case "AUDIO_ACK":
            guard let id = message.campi[Trasmissione.Chiave.id],
                  let peer = connections.first(where: { $0.value === connection })?.key else { return }
            Ricevute.shared.arrivato(id, a: peer, via: "talky1")
        default:
            logger.logNetworkDebug("TALKY1 messaggio non gestito: \(message.tipo)")
        }
    }

    // MARK: - Playback (main thread)

    /// Accoda un frame audio in arrivo. Non ferma mai la riproduzione in corso:
    /// engine e player node restano vivi per tutta la ricezione, così uno stream
    /// Android fatto di decine di frame da ~43 ms suona continuo.
    private func playReceivedAudio(_ floatPCM: Data) {
        guard let format = playbackFormat else { return }

        let frameCount = AVAudioFrameCount(floatPCM.count / MemoryLayout<Float32>.size)
        guard frameCount > 0,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount) else { return }
        buffer.frameLength = frameCount

        floatPCM.withUnsafeBytes { bytes in
            guard let src = bytes.bindMemory(to: Float32.self).baseAddress,
                  let dst = buffer.floatChannelData?[0] else { return }
            dst.update(from: src, count: Int(frameCount))
        }

        guard let node = preparePlaybackNode(format: format) else { return }

        LastVoice.shared.stop()
        lastAudioArrival = Date()
        if !isReceiving { beginReceiving() }

        queuedFrames += Int(frameCount)
        playbackEnd = max(playbackEnd, Date()).addingTimeInterval(Double(frameCount) / Constant.sampleRate)
        node.scheduleBuffer(buffer, at: nil, options: [], completionCallbackType: .dataPlayedBack) { [weak self] _ in
            DispatchQueue.main.async {
                guard let self else { return }
                // Clamp: `endReceiving()` azzera la coda e i completion residui
                // arriverebbero comunque, falsando il pre-roll successivo.
                self.queuedFrames = max(0, self.queuedFrames - Int(frameCount))
            }
        }

        // Pre-roll: con frame piccoli conviene accumulare un minimo di jitter
        // buffer prima di partire, altrimenti il node va in underrun a ogni
        // esitazione della rete. Un frame unico (iOS) supera subito la soglia.
        if !playbackStarted, Double(queuedFrames) / Constant.sampleRate >= Constant.prerollSeconds {
            playbackStarted = node.playIfRunning()
        }
    }

    /// Crea (una volta sola) engine e player node e li rimette in moto se erano
    /// stati fermati alla fine della ricezione precedente.
    private func preparePlaybackNode(format: AVAudioFormat) -> AVAudioPlayerNode? {
        if playbackEngine == nil {
            let engine = AVAudioEngine()
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: format)
            playbackEngine = engine
            playbackNode = node
        }
        guard let engine = playbackEngine, let node = playbackNode else { return nil }
        if !engine.isRunning {
            do {
                try engine.start()
            } catch {
                logger.logAudioError(error, context: "Avvio playback engine")
                Faults.shared.report(.voiceNotPlayed, "walkie engine", error)
                return nil
            }
        }
        return node
    }

    private func beginReceiving() {
        isReceiving = true

        // Duck della radio mentre parla un peer. Il ripristino usa il volume
        // persistito nelle Impostazioni (fonte di verità), così un tocco allo
        // slider durante la ricezione non viene sovrascritto dal restore.
        if duckedRadioVolume == nil, RadioManager.shared.isPlaying {
            duckedRadioVolume = SettingsManager.shared.radioVolume
            RadioManager.shared.setVolume((duckedRadioVolume ?? 0.5) * 0.2)
        }

        receiveWatchdog?.invalidate()
        let watchdog = Timer(timeInterval: 0.1, repeats: true) { [weak self] _ in
            self?.checkReceiveProgress()
        }
        // `.common`: in modalità default il timer si ferma mentre il run loop è
        // in event tracking (trascinamento, scroll) — cioè proprio mentre si
        // tiene premuto il PTT — e la ricezione non si chiuderebbe in tempo.
        RunLoop.main.add(watchdog, forMode: .common)
        receiveWatchdog = watchdog
        logger.logAudioInfo("Ricezione audio avviata")
    }

    /// TALKY1 non ha un marcatore di fine trasmissione: la ricezione si chiude
    /// quando la coda è vuota e da un po' non arriva più nulla.
    private func checkReceiveProgress() {
        guard isReceiving else { return }
        let idle = Date().timeIntervalSince(lastAudioArrival)

        // Trasmissione più corta del pre-roll: parti comunque.
        if !playbackStarted, queuedFrames > 0, idle >= Constant.prerollTimeout {
            playbackStarted = playbackNode?.playIfRunning() ?? false
        }

        if playbackStarted, queuedFrames <= 0, idle >= Constant.receiveTailSeconds {
            endReceiving()
            return
        }

        // Salvagente contro una coda che non si svuota più. Un messaggio lungo arriva
        // tutto insieme, a pezzi da 11 secondi: contare da `lastAudioArrival` lo tagliava a metà.
        if Date() >= playbackEnd.addingTimeInterval(Constant.receiveHardTimeout) {
            logger.logAudioWarning("Ricezione chiusa dal timeout di sicurezza (coda non svuotata)")
            endReceiving()
        }
    }

    private func endReceiving() {
        receiveWatchdog?.invalidate()
        receiveWatchdog = nil
        playbackNode?.stop()
        playbackEngine?.stop()
        playbackStarted = false
        queuedFrames = 0
        playbackEnd = .distantPast

        guard isReceiving else { return }
        isReceiving = false
        if duckedRadioVolume != nil {
            RadioManager.shared.setVolume(SettingsManager.shared.radioVolume)
            duckedRadioVolume = nil
        }
        logger.logAudioInfo("Ricezione audio conclusa")
    }

    // MARK: - Peers

    private func upsert(_ peer: Peer) {
        DispatchQueue.main.async {
            self.peers.removeAll { $0.id == peer.id }
            self.peers.append(peer)
        }
    }

    private func remove(connection: NWConnection) {
        abbandonaInArrivo(connection)
        let removedIDs = connections.compactMap { id, storedConnection in
            storedConnection === connection ? id : nil
        }
        guard !removedIDs.isEmpty else { return }

        for id in removedIDs {
            connections.removeValue(forKey: id)
            Ricevute.shared.perso(id)
        }
        publishConnectionCount()

        // I peer ancora annunciati su Bonjour restano nel roster come
        // "discovered": il timer di riconnessione riproverà il link.
        let dropped = removedIDs.filter { discovered[$0] == nil }
        guard !dropped.isEmpty else { return }
        DispatchQueue.main.async {
            self.peers.removeAll { dropped.contains($0.id) }
        }
    }

    private func publishConnectionCount() {
        let count = connections.count
        let ids = Set(connections.keys)
        DispatchQueue.main.async {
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

// MARK: - NetServiceDelegate

extension WalkieEngine: NetServiceDelegate {
    func netServiceDidPublish(_ sender: NetService) {
        logger.logNetworkInfo("TALKY1 service published: \(sender.name)")
    }

    func netService(_ sender: NetService, didNotPublish errorDict: [String: NSNumber]) {
        logger.logNetworkWarning("TALKY1 service publish failed: \(errorDict)")
        // Senza annuncio Bonjour nessuno ci trova: la lampada NET non deve
        // restare accesa come se il link fosse operativo.
        Faults.shared.report(.searchFailed, "talky1 publish \(errorDict[NetService.errorCode] ?? 0)")
        queue.async { [weak self] in
            guard let self, self.netService === sender else { return }
            self.restart(status: MacString.stPublishFailed.text, after: Constant.retryAfter)
        }
    }

    func netServiceDidResolveAddress(_ sender: NetService) {
        defer { releaseResolved(sender) }
        guard sender.name != ownServiceName else { return }

        let txtData = sender.txtRecordData().flatMap(NetService.dictionary(fromTXTRecord:))
        let proto = txtData?[Constant.txtProtocolKey].flatMap { String(data: $0, encoding: .utf8) }
        guard proto == Constant.txtProtocolValue else { return }

        // Mai connettersi a se stessi (il nome può cambiare, l'uid no).
        let peerUID = txtData?["uid"].flatMap { String(data: $0, encoding: .utf8) }
        guard peerUID != uid else { return }

        let peerChannel = txtData?["channel"].flatMap { String(data: $0, encoding: .utf8) } ?? Constant.defaultChannel
        guard peerChannel == currentChannelID else { return }

        let host = sender.hostName ?? ""
        guard !host.isEmpty else { return }

        let peer = Peer(
            id: peerUID ?? sender.name,
            name: txtData?["name"].flatMap { String(data: $0, encoding: .utf8) } ?? sender.name,
            host: host,
            port: sender.port,
            channel: peerChannel
        )
        let serviceName = sender.name
        queue.async { [weak self] in
            self?.registerDiscovered(peer, serviceName: serviceName)
        }
    }

    /// Ferma la ricerca e la rilascia al giro dopo: CFNetwork sta ancora usando il servizio mentre ci avvisa.
    private func releaseResolved(_ service: NetService) {
        service.stop()
        DispatchQueue.main.async { self.resolvingServices.removeAll { $0 === service } }
    }

    func netService(_ sender: NetService, didNotResolve errorDict: [String: NSNumber]) {
        releaseResolved(sender)
        logger.logNetworkWarning("TALKY1 resolve failed: \(errorDict)")
        // Bonjour lo annuncia una volta sola: senza richiederlo quel telefono resta invisibile.
        let name = sender.name, tries = (unresolved[name] ?? 0) + 1
        guard visible.contains(name), tries < 4 else { return }
        unresolved[name] = tries
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in
            if self?.visible.contains(name) == true { self?.resolve(NetService(domain: sender.domain, type: sender.type, name: name)) }
        }
    }
}

// MARK: - NetServiceBrowserDelegate

extension WalkieEngine: NetServiceBrowserDelegate {
    func netServiceBrowserWillSearch(_ browser: NetServiceBrowser) {
        logger.logNetworkInfo("TALKY1 browser avviato")
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didFind service: NetService, moreComing: Bool) {
        guard service.name != ownServiceName else { return }
        visible.insert(service.name)
        unresolved[service.name] = nil
        resolve(service)
    }

    private func resolve(_ service: NetService) {
        service.delegate = self
        resolvingServices.append(service)
        service.resolve(withTimeout: 5.0)
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didRemove service: NetService, moreComing: Bool) {
        // Il nome del servizio Bonjour non coincide con il nome del dispositivo:
        // la rimozione passa dalla mappa serviceName → peerID.
        let serviceName = service.name
        visible.remove(serviceName)
        queue.async { [weak self] in
            guard let self, let peerID = self.serviceNameToPeerID.removeValue(forKey: serviceName) else { return }
            self.discovered.removeValue(forKey: peerID)
            self.connecting.removeValue(forKey: peerID)?.connection.cancel()
            self.connections.removeValue(forKey: peerID)?.cancel()
            self.publishConnectionCount()
            DispatchQueue.main.async {
                self.peers.removeAll { $0.id == peerID }
            }
        }
    }

    func netServiceBrowser(_ browser: NetServiceBrowser, didNotSearch errorDict: [String: NSNumber]) {
        logger.logNetworkWarning("TALKY1 browser failed: \(errorDict)")
        Faults.shared.report(.searchFailed, "talky1 search \(errorDict[NetService.errorCode] ?? 0)")
        queue.async { [weak self] in self?.restart(status: MacString.stDiscovery.text, after: Constant.retryAfter) }
    }
}
