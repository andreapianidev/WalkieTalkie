//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - MultipeerManager.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 12/07/25.
//

import Foundation
import MultipeerConnectivity
import AVFoundation
import Combine
import CryptoKit
import Security
import os.log

class MultipeerManager: NSObject, ObservableObject {
    private let serviceType = "walkie-talkie"
    private let myPeerID = MultipeerManager.peerIDDiQuestoTelefono()

    /// Id di questo avvio, annunciato come "uid" nel discoveryInfo e uguale a
    /// quello TALKY1: serve al ponte per sapere a chi un messaggio e' gia'
    /// arrivato. Cambia a ogni avvio; chi ci ha gia' accettato ci riconosce dal
    /// segreto della coppia (`CoppieFidate`), che non passa mai dalla ricerca.
    private let instanceID = Ponte.shared.uidLocale

    /// Istanza condivisa: viene popolata dalla prima `init()` chiamata (tipicamente in ContentView).
    /// Usata da `PrivateChannelManager` per riavviare advertising/browsing al cambio canale.
    /// È weak per evitare retain cycle con il proprietario reale (`@StateObject` in ContentView).
    static weak var shared: MultipeerManager?

    // Proprietà pubblica per accedere al peer ID
    var localPeerID: MCPeerID {
        return myPeerID
    }
    
    private var session: MCSession
    private var advertiser: MCNearbyServiceAdvertiser
    private var browser: MCNearbyServiceBrowser
    /// Per ogni peer, il browser che l'ha trovato e il peer come l'ha dato lui.
    /// Un invito arriva solo se parte da quel browser, anche se nel frattempo
    /// e' stato fermato e sostituito (`fermaBrowser`): da uno nuovo che non l'ha
    /// ancora ritrovato non arriva niente (misurato sul Mac). Solo sul main.
    private var trovatoDa: [MCPeerID: (browser: MCNearbyServiceBrowser, peer: MCPeerID)] = [:]
    
    @Published var connectedPeers: [MCPeerID] = []
    @Published var discoveredPeers: [MCPeerID] = []
    @Published var isAdvertising = false
    @Published var isBrowsing = false
    @Published var isReceiving = false
    /// Lo spegnimento in attesa: se intanto qualcuno riprende a parlare si annulla.
    private var spegniIndicatore: DispatchWorkItem?
    /// Nome (peer displayName) di chi sta trasmettendo in questo momento.
    /// `nil` quando nessuno parla. Mostrato nella Live Activity walkie.
    @Published var currentTalkerName: String?
    @Published var receivedInvitation: (MCPeerID, MCSession)?
    @Published var lastError: WalkieTalkieError?
    @Published var connectionStatus: String = "status.disconnected".localized

    /// A che punto e' il collegamento con ogni vicino, per chiave `chiave(_:)`:
    /// Esplora lo mostra riga per riga (mi collego, tentativo 2 di 3, motivo).
    @Published private(set) var fasiCollegamento: [String: Tentativi.Fase] = [:]
    /// Da quando si cerca senza aver trovato nessuno, e quante volte la
    /// ricerca e' ripartita da capo in questo giro.
    @Published private(set) var ricercaDal = Date()
    @Published private(set) var ripartenzeRicerca = 0

    // MARK: - Connection Management Properties
    /// Quanto aspetta chi invita. 15 s da sempre: le versioni vecchie tolgono
    /// la domanda a schermo dopo 14 s (`durataInvito`) contando su questo.
    private let connectionTimeout: TimeInterval = 15.0
    private var heartbeatTimer: Timer?

    private var tentativi = Tentativi()
    /// Il peer dietro ogni chiave di `fasiCollegamento`.
    private var peerPerChiave: [String: MCPeerID] = [:]
    /// Ultima ripartenza della ricerca, nil se in questo giro non ce n'e' stata.
    private var ultimaRipartenza: Date?
    /// Un secondo di battito, solo a ricerca accesa: scadenze dei tentativi,
    /// giri automatici e ripartenze della ricerca.
    private var orologio: Timer?
    private var attivaObserver: NSObjectProtocol?
    private var backgroundObserver: NSObjectProtocol?
    private var microfonoObservers: [NSObjectProtocol] = []
    private var passataInBackground = false
    /// Abbiamo ceduto all'invito incrociato dell'altro: il nostro, che lui
    /// rifiuta, arriva qui come `.notConnected` e non e' un fallimento.
    private var cedutoIl: [MCPeerID: Date] = [:]
    /// Collegati almeno una volta in questo avvio: se cadono e richiamano,
    /// rientrano senza domanda.
    private var giaCollegati: Set<MCPeerID> = []

    private var declinedPeers: Set<MCPeerID> = []
    /// Chi e' stato rifiutato non deve tornare a chiedere subito: per dieci
    /// minuti i suoi inviti si declinano senza mostrare niente.
    private let declineCooldown: TimeInterval = 600
    /// Multipeer tiene otto telefoni per sessione, contando il nostro.
    private let maxConcurrentConnections = 7
    
    // MARK: - Inviti e ponte (tutto sul main)

    /// uid di ogni peer, dal discoveryInfo o dall'intestazione del ponte.
    private var uidPerPeer: [MCPeerID: String] = [:]
    /// Peer che annunciano il ponte: capiscono l'uid nel context dell'invito.
    private var peerConPonte: Set<MCPeerID> = []
    /// Inviti partiti da qui e non ancora conclusi. Un secondo tocco non manda
    /// un'altra richiesta, e se nel frattempo l'altro invita noi si accetta da solo.
    private var invitiInVolo: [MCPeerID: Date] = [:]
    /// Inviti accettati (a mano o da soli) e non ancora collegati.
    private var accettatiInAttesa: Set<MCPeerID> = []
    /// Accettati in questo avvio: le versioni vecchie cambiano uid a ogni avvio,
    /// ma nello stesso avvio una riconnessione non deve richiedere conferma.
    private var fidatiInSessione: Set<MCPeerID> = []
    /// Inviti ricevuti che aspettano una risposta: il primo e' quello a schermo.
    /// In coda e non uno alla volta, perche' declinare in silenzio il precedente
    /// faceva fallire chi aveva chiesto per primo.
    private var invitiInCoda: [(id: UUID, peer: MCPeerID, arrivato: Date, handler: (Bool, MCSession?) -> Void)] = []
    /// Chi invita aspetta `connectionTimeout`, 15 s da sempre: oltre, un si'
    /// non collega piu' niente. Un secondo di margine per il viaggio.
    private let durataInvito: TimeInterval = 14
    /// Accettati a mano qui: a collegamento fatto gli si manda il segreto della coppia.
    private var daAccoppiare: Set<MCPeerID> = []
    /// Collegati con un invito partito da qui: solo da loro si accetta un segreto,
    /// cosi' nessuno puo' farsi ricordare senza che l'utente abbia toccato.
    private var invitatiDaNoi: Set<MCPeerID> = []

    // MARK: - Performance Monitoring
    private let performanceMonitor = PerformanceMonitor.shared
    
    private var heartbeatInterval: TimeInterval {
        return powerManager.getOptimizedHeartbeatInterval()
    }
    
    private let logger = Logger.shared
    private let audioManager = AudioManager.shared
    private let notificationManager = NotificationManager.shared
    private let powerManager = PowerManager.shared
    private let hapticManager = HapticManager.shared
    private let firebaseManager = FirebaseManager.shared
    
    // Audio
    private var audioEngine: AVAudioEngine?
    private let recorded = PCMAccumulator(seconds: VoiceMessage.longest)
    
    override init() {
        session = MCSession(peer: myPeerID, securityIdentity: nil, encryptionPreference: .optional)

        // Discovery info: include il canale corrente (pubblico oppure hash della password)
        // così che il browsing possa filtrare per canale al volo.
        let initialChannel = UserDefaults.standard.string(forKey: "private_channel_id") ?? "public"
        let discoveryInfo = [
            "deviceName": UIDevice.current.name,
            "channel": initialChannel,
            "uid": Ponte.shared.uidLocale,
            "ponte": "1",
            Trasmissione.Chiave.ricevuta: "1"
        ]
        advertiser = MCNearbyServiceAdvertiser(peer: myPeerID, discoveryInfo: discoveryInfo, serviceType: serviceType)
        browser = MCNearbyServiceBrowser(peer: myPeerID, serviceType: serviceType)

        super.init()

        // Registrazione dell'istanza condivisa per il bridge con PrivateChannelManager
        MultipeerManager.shared = self

        session.delegate = self
        advertiser.delegate = self
        browser.delegate = self

        microfonoObservers = [
            NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] note in
                let motore = note.object as AnyObject
                MainActor.assumeIsolated { self?.microfonoCambiato(motore) }
            },
            NotificationCenter.default.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
                guard note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt == AVAudioSession.InterruptionType.began.rawValue else { return }
                MainActor.assumeIsolated { if self?.transmissionStartTime != nil { self?.microphoneLost.send() } }
            },
        ]
        // Tornati da un'altra app o dallo schermo spento il browser Multipeer
        // spesso non vede piu' nessuno finche' non riparte: si riparte da capo.
        attivaObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.riprendiDopoPrimoPiano()
        }
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.passataInBackground = true
        }
        // Le build 141 e 142 si fidavano di un uid annunciato in chiaro: via.
        UserDefaults.standard.removeObject(forKey: "multipeer_trusted_devices")
        // Quello che arriva intero da un Android o da un Mac passa anche agli
        // iPhone collegati qui, e viceversa: l'iPhone e' il ponte fra i trasporti.
        TalkyCrossPlatformManager.shared.daInoltrare = { [weak self] trasmissione, audio, da in
            self?.inoltra(trasmissione.perIlPonte(arrivataDa: da), audio: audio, tranneUID: da)
        }
        audioManager.onTalker = { [weak self] in
            guard let self, self.isReceiving, self.currentTalkerName != $0 else { return }
            self.currentTalkerName = $0
            self.syncWalkieLiveActivity()
        }
        TalkyCrossPlatformManager.shared.comincia = { [weak self] in self?.mostraRicezione(da: $0) }
        TalkyCrossPlatformManager.shared.finisce = { [weak self] in self?.ricezioneFinita(da: $0, byte: $1) }
    }
    
    deinit {
        if let attivaObserver { NotificationCenter.default.removeObserver(attivaObserver) }
        if let backgroundObserver { NotificationCenter.default.removeObserver(backgroundObserver) }
        microfonoObservers.forEach(NotificationCenter.default.removeObserver)
        orologio?.invalidate()
        heartbeatTimer?.invalidate()
        session.delegate = nil
        session.disconnect()
        // Non stopAdvertising/stopBrowsing: rifanno il browser con `delegate = self`,
        // e un riferimento debole a un oggetto in distruzione fa chiudere l'app
        // (objc_storeWeak, dalla 4.3 alla 4.3.4 a ogni finestra smontata da iOS).
        advertiser.stopAdvertisingPeer()
        advertiser.delegate = nil
        Self.congeda(browser)
    }
    
    // MARK: - Public Methods
    
    func startAdvertising() {
        guard !isAdvertising else {
            logger.logNetworkDebug("Advertising già attivo")
            return
        }

        logger.logNetworkInfo("Avvio advertising per peer: \(myPeerID.displayName)")
        advertiser.startAdvertisingPeer()
        // SwiftUI views observe `isAdvertising` — mutations of @Published must
        // happen on main to avoid "Publishing changes from background threads"
        // warnings if a future caller invokes this from a non-main context.
        runOnMain {
            self.isAdvertising = true
            self.connectionStatus = "status.advertising".localized
        }
    }

    func stopAdvertising() {
        guard isAdvertising else {
            logger.logNetworkDebug("Advertising già inattivo")
            return
        }

        logger.logNetworkInfo("Arresto advertising")
        advertiser.stopAdvertisingPeer()
        runOnMain {
            self.isAdvertising = false
            self.connectionStatus = self.connectedPeers.isEmpty ? "status.disconnected".localized : "status.connected".localized
        }
    }

    func startBrowsing() {
        TalkyCrossPlatformManager.shared.start()
        guard !isBrowsing else {
            logger.logNetworkDebug("Browsing già attivo")
            return
        }

        logger.logNetworkInfo("Avvio ricerca peer...")
        browser.startBrowsingForPeers()
        runOnMain {
            self.isBrowsing = true
            self.connectionStatus = "status.searching".localized
            self.nuovaRicerca()
            self.avviaOrologio()
        }
    }

    func stopBrowsing() {
        guard isBrowsing else {
            logger.logNetworkDebug("Browsing già inattivo")
            return
        }

        logger.logNetworkInfo("Arresto ricerca peer")
        fermaBrowser()
        runOnMain {
            self.isBrowsing = false
            self.fermaOrologio()
            self.connectionStatus = self.connectedPeers.isEmpty ? "status.disconnected".localized : "status.connected".localized
        }
    }

    /// Esegue un blocco sul main thread: sincronamente se siamo già su main,
    /// asincronamente altrimenti. Usato per garantire che le mutazioni @Published
    /// siano sempre dispatchate dal main senza introdurre re-entry inutili.
    private func runOnMain(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }
    
    /// `daUtente` e' il tocco in Esplora (o Riprova): vale piu' di un rifiuto
    /// dato prima, che altrimenti terrebbe il peer fuori per dieci minuti senza
    /// dire niente, e apre una serie nuova di tentativi. Sul main.
    func invitePeer(_ peerID: MCPeerID, daUtente: Bool = true) {
        // Mai una seconda richiesta mentre la prima e' ancora a schermo dall'altra parte.
        if let inviato = invitiInVolo[peerID], Date().timeIntervalSince(inviato) < connectionTimeout + 2 {
            logger.logNetworkDebug("Invito a \(peerID.displayName) gia' in corso")
            return
        }
        if daUtente { declinedPeers.remove(peerID) }

        guard !declinedPeers.contains(peerID) else {
            logger.logNetworkDebug("Saltato invito: il peer \(peerID.displayName) è stato appena rifiutato dall'utente")
            return
        }
        guard connectedPeers.count < maxConcurrentConnections else {
            logger.logNetworkWarning("Limite massimo connessioni raggiunto (\(maxConcurrentConnections))")
            return
        }
        let chiave = Self.chiave(peerID)
        guard let numero = tentativi.invito(chiave, ora: Date(), daUtente: daUtente) else {
            logger.logNetworkDebug("Nessun nuovo giro per \(peerID.displayName): \(String(describing: tentativi.fase(chiave)))")
            return
        }
        peerPerChiave[chiave] = peerID
        pubblicaFasi()

        invitiInVolo[peerID] = Date()
        cedutoIl[peerID] = nil
        // Il canale corrente viaggia nel context dell'invito: il ricevente lo valida
        // così senza dipendere da `discoveredPeers` (che era una race condition).
        // A chi ha il ponte seguono altre righe (vedi `contestoInvito`). Le
        // versioni vecchie confrontano il context intero con il loro canale,
        // quindi a loro va il canale e basta.
        let contesto = contestoInvito(per: peerID)
        let via = trovatoDa[peerID] ?? (browser, peerID)
        via.browser.invitePeer(via.peer, to: session, withContext: contesto.data(using: .utf8), timeout: connectionTimeout)
        performanceMonitor.startLatencyTest(to: peerID.displayName)
        logger.logNetworkInfo("Invito a \(peerID.displayName), tentativo \(numero) di \(Tentativi.massimo)")
        if numero > 1 {
            Funnel.log(Funnel.connectionRetry, ["attempt": numero, "transport": "multipeer"])
        }
        // I giri automatici li decide `Tentativi` (solo se l'altro non ha
        // risposto o la negoziazione e' caduta, mai dopo un no): l'invito
        // ripetuto in loop di una volta faceva comparire una domanda nuova
        // sull'altro telefono a ogni giro ("constantly spammed with
        // connection requests"). Chi ripete la stessa domanda mentre e' a
        // schermo la aggiorna, non ne apre un'altra (vedi la coda inviti).
    }

    /// Il tocco vale solo per la domanda che l'utente ha davanti: se nel
    /// frattempo e' scaduta, non deve finire sull'invito successivo.
    private var invitoAScermoValido: Bool {
        guard let mostrato = receivedInvitation?.0 else { return false }
        return invitiInCoda.first?.peer == mostrato
    }

    func acceptInvitation() {
        guard invitoAScermoValido else { return }
        let invito = invitiInCoda.removeFirst()
        invito.handler(true, session)
        accettatiInAttesa.insert(invito.peer)
        fidatiInSessione.insert(invito.peer)
        segnaAccettato(invito.peer)
        // Solo chi ha il ponte sa leggere il segreto: a una versione vecchia
        // arriverebbe come audio.
        if peerConPonte.contains(invito.peer) { daAccoppiare.insert(invito.peer) }
        mostraProssimoInvito()
    }

    func declineInvitation() {
        guard invitoAScermoValido else { return }
        let invito = invitiInCoda.removeFirst()
        invito.handler(false, nil)
        let declinedPeer = invito.peer
        declinedPeers.insert(declinedPeer)
        DispatchQueue.main.asyncAfter(deadline: .now() + declineCooldown) { [weak self] in
            self?.declinedPeers.remove(declinedPeer)
        }
        mostraProssimoInvito()
    }

    /// Toglie la domanda a schermo e, se c'e', mostra la prossima. La pausa
    /// lascia chiudere l'alert: ripresentarlo nello stesso istante in cui
    /// SwiftUI lo sta togliendo non lo fa ricomparire.
    private func mostraProssimoInvito() {
        receivedInvitation = nil
        // Oltre il timeout di chi ha invitato, dall'altra parte e' gia' scaduto.
        let scadenza = Date().addingTimeInterval(-durataInvito)
        while let primo = invitiInCoda.first, primo.arrivato < scadenza {
            invitiInCoda.removeFirst().handler(false, nil)
        }
        guard let prossimo = invitiInCoda.first?.id else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in
            guard let self, let primo = self.invitiInCoda.first, primo.id == prossimo else { return }
            self.mostraInvito(primo.id, peer: primo.peer, arrivato: primo.arrivato)
        }
    }

    /// Mette a schermo il primo invito della coda e lo toglie quando scade
    /// dall'altra parte: un si' dato dopo non collegherebbe niente.
    private func mostraInvito(_ id: UUID, peer: MCPeerID, arrivato: Date) {
        receivedInvitation = (peer, session)
        let restano = max(0, durataInvito - Date().timeIntervalSince(arrivato))
        DispatchQueue.main.asyncAfter(deadline: .now() + restano) { [weak self] in
            guard let self, self.invitiInCoda.first?.id == id else { return }
            self.logger.logNetworkInfo("Invito di \(peer.displayName) scaduto senza risposta")
            self.invitiInCoda.removeFirst().handler(false, nil)
            self.mostraProssimoInvito()
        }
    }

    private func declinaTuttiGliInviti() {
        invitiInCoda.forEach { $0.handler(false, nil) }
        invitiInCoda.removeAll()
        receivedInvitation = nil
    }

    /// Righe dopo il canale, solo verso chi ha il ponte: il nostro uid di
    /// questo avvio e, se lo abbiamo gia' accettato, le firme della coppia.
    /// Le build 141 e 142 leggono solo la riga "uid=" e ignorano il resto.
    private func contestoInvito(per peerID: MCPeerID) -> String {
        guard peerConPonte.contains(peerID) else { return currentChannelID }
        var righe = [currentChannelID, "uid=\(instanceID)"]
        if let suo = uidPerPeer[peerID] {
            let quando = Int(Date().timeIntervalSince1970)
            let firme = CoppieFidate.firme(per: peerID.displayName, invitato: suo, quando: quando)
            if !firme.isEmpty {
                righe.append("ts=\(quando)")
                righe += firme.map { "t=\($0)" }
            }
        }
        return righe.joined(separator: "\n")
    }

    /// Perche' un invito si accetta senza chiedere, nil se va chiesto. Sul canale
    /// pubblico uno sconosciuto si puo' sempre rifiutare: si accetta da solo
    /// solo chi e' gia' stato accettato o chi stiamo invitando noi.
    private func motivoAccettazioneAutomatica(_ peerID: MCPeerID, coppia: Bool) -> String? {
        // Canale privato: chi c'e' conosce gia' la password.
        if currentChannelID != "public" { return "canale privato" }
        if fidatiInSessione.contains(peerID) { return "gia' accettato in questo avvio" }
        if giaCollegati.contains(peerID) { return "gia' collegato in questo avvio" }
        if coppia { return "gia' accettato" }
        if invitoIncrociato(peerID) { return "invito incrociato" }
        return nil
    }
    
    // MARK: - Connection Management Methods
    
    private func startHeartbeat() {
        stopHeartbeat()
        let interval = heartbeatInterval
        heartbeatTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.sendHeartbeat()
        }
        logger.logNetworkInfo("Heartbeat avviato con intervallo di \(interval) secondi")
    }
    
    private func stopHeartbeat() {
        heartbeatTimer?.invalidate()
        heartbeatTimer = nil
    }
    
    private func sendHeartbeat() {
        guard !connectedPeers.isEmpty else { return }
        
        guard let heartbeatData = "HEARTBEAT".data(using: .utf8) else { return }
        
        for peer in connectedPeers {
            do {
                try session.send(heartbeatData, toPeers: [peer], with: .reliable)
            } catch {
                logger.logNetworkError(WalkieTalkieError.audioTransmissionFailed(underlying: error), context: "Errore invio heartbeat a \(peer.displayName): \(error.localizedDescription)")
                handlePeerDisconnection(peer)
            }
        }
    }
    
    /// Un collegamento vero e' caduto. Richiama uno solo dei due (regola
    /// dell'uid in `Tentativi`), con attesa: richiamarsi a vicenda nello stesso
    /// istante e' l'invito incrociato che lascia Multipeer appeso.
    private func handlePeerDisconnection(_ peer: MCPeerID) {
        let richiamo = Tentativi.richiamoIo(suo: uidPerPeer[peer], mio: instanceID)
        let chiave = Self.chiave(peer)
        peerPerChiave[chiave] = peer
        tentativi.perso(chiave, richiamo: richiamo, ora: Date())
        pubblicaFasi()
        logger.logNetworkInfo("Collegamento con \(peer.displayName) caduto: \(richiamo ? "richiamo io" : "aspetto che richiami lui")")
        avviaOrologio()
    }

    // MARK: - Private Channel Support

    /// Restituisce l'ID del canale corrente leggendo direttamente da UserDefaults.
    /// Usato per filtrare i peer scoperti e impostare il discoveryInfo.
    /// Lo storage è in UserDefaults così non dipendiamo dall'isolamento @MainActor di PrivateChannelManager.
    private var currentChannelID: String {
        UserDefaults.standard.string(forKey: "private_channel_id") ?? "public"
    }

    /// Riavvia advertising e browsing con il nuovo discoveryInfo (cambio canale).
    /// Cambiare canale invalida le connessioni esistenti: le svuotiamo.
    func restartWithCurrentChannel() {
        logger.logNetworkInfo("Riavvio Multipeer su canale: \(currentChannelID)")

        let wasAdvertising = isAdvertising
        let wasBrowsing = isBrowsing

        // Stop di tutto
        if isAdvertising {
            advertiser.stopAdvertisingPeer()
        }
        if isBrowsing {
            fermaBrowser()
        }
        // Ferma l'heartbeat: i peer del vecchio canale non sono più validi e il
        // timer verrà riavviato automaticamente alla connessione sul nuovo canale.
        stopHeartbeat()
        session.disconnect()

        // Pulizia stato + flag advertising/browsing: tutto sul main per consistenza
        // delle mutazioni @Published. Le connessioni del vecchio canale non sono più valide.
        runOnMain {
            self.isAdvertising = false
            self.isBrowsing = false
            // Chi parlava sul canale vecchio non puo' piu' dire che ha finito.
            self.audioManager.taci()
            self.spegniIndicatore(fra: 0)
            self.connectedPeers.removeAll()
            self.discoveredPeers.removeAll()
            self.trovatoDa.removeAll()
            self.azzeraTentativi()
            self.invitiInVolo.removeAll()
            self.accettatiInAttesa.removeAll()
            self.daAccoppiare.removeAll()
            self.invitatiDaNoi.removeAll()
            self.declinaTuttiGliInviti()
            self.connectionStatus = "status.disconnected".localized
        }

        // Ricrea advertiser con il nuovo discoveryInfo (browser non richiede ricreazione)
        let discoveryInfo = [
            "deviceName": UIDevice.current.name,
            "channel": currentChannelID,
            "uid": instanceID,
            "ponte": "1",
            Trasmissione.Chiave.ricevuta: "1"
        ]
        advertiser = MCNearbyServiceAdvertiser(peer: myPeerID, discoveryInfo: discoveryInfo, serviceType: serviceType)
        advertiser.delegate = self

        // Riavvia se erano attivi prima
        if wasAdvertising {
            advertiser.startAdvertisingPeer()
            runOnMain { self.isAdvertising = true }
        }
        if wasBrowsing {
            browser.startBrowsingForPeers()
            runOnMain {
                self.isBrowsing = true
                self.nuovaRicerca()
            }
        }

        logger.logNetworkInfo("Multipeer riavviato (advertising: \(wasAdvertising), browsing: \(wasBrowsing))")
        // Anche le connessioni con Android e Mac sono del canale vecchio: con il
        // ponte porterebbero la voce del gruppo fuori dalla stanza.
        TalkyCrossPlatformManager.shared.riavvia()
    }

    // MARK: - Live Activity glue

    /// Mantiene la Live Activity walkie allineata allo stato corrente.
    /// Chiamato da peer connect/disconnect e dalle transizioni di trasmissione.
    /// Sicuro da chiamare ovunque — gated a iOS 16.2+ e no-op se LA disabilitato.
    func syncWalkieLiveActivity() {
        guard #available(iOS 16.2, *) else { return }
        let manager = LiveActivityManager.shared
        guard connectedWalkies > 0 else { return manager.endWalkie() }
        let altri = TalkyCrossPlatformManager.shared
        let names = connectedPeers.map(\.displayName) + altri.peers.filter { altri.connectedPeerIDs.contains($0.id) }.map(\.name)
        manager.startOrUpdateWalkie(
            connectedPeerCount: connectedWalkies,
            peerNames: names,
            channelName: channelLabel,
            talkerName: currentTalkerName
        )
    }

    /// Il canale nella lingua di chi usa l'app, per la Live Activity e il Watch.
    var channelLabel: String { PrivateChannelManager.shared.currentChannelName ?? "channel.public".localized }

    /// Tutti, anche Android e Mac: da spento o scollegato Talky non deve piu' farsi trovare.
    func disconnect() {
        TalkyCrossPlatformManager.shared.stop()
        session.disconnect()
        fermaBrowser()
        advertiser.stopAdvertisingPeer()

        stopHeartbeat()

        // Mutazioni @Published e LA sync sempre da main.
        runOnMain {
            self.fermaOrologio()
            self.connectedPeers.removeAll()
            self.discoveredPeers.removeAll()
            self.trovatoDa.removeAll()
            self.azzeraTentativi()
            self.invitiInVolo.removeAll()
            self.accettatiInAttesa.removeAll()
            self.daAccoppiare.removeAll()
            self.invitatiDaNoi.removeAll()
            self.declinaTuttiGliInviti()
            self.audioManager.taci()
            self.spegniIndicatore(fra: 0)
            self.isAdvertising = false
            self.isBrowsing = false
            self.connectionStatus = "status.disconnected".localized
            self.syncWalkieLiveActivity()
        }

        logger.logNetworkInfo("Disconnesso da tutti i peer")
    }
    
    // MARK: - Audio Methods
    
    /// Con un telefono collegato la sessione e' gia' attiva (`prendiSessione`): qui si rimette solo a posto.
    private func openMicrophone() throws {
        let sessione = AVAudioSession.sharedInstance()
        try sessione.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try sessione.setPreferredSampleRate(VoiceResampler.rate)
        try sessione.setPreferredInputNumberOfChannels(1)
        try sessione.setPreferredIOBufferDuration(0.02)
        try sessione.setActive(true)

        let engine = AVAudioEngine()
        let input = engine.inputNode
        guard let formato = input.micFormat else { throw MicProblem.noInput }
        let resampler = VoiceResampler()
        do {
            try input.tapMic(format: formato) { [recorded] buffer, _ in
                recorded.append(resampler.pcm(from: buffer))
            }
            engine.prepare()
            try engine.start()
        } catch {
            input.removeTap(onBus: 0)
            throw error
        }
        audioEngine = engine
    }

    private func closeMicrophone() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
    }

    private var transmissionStartTime: Date?
    /// Il microfono se n'e' andato a tasto premuto (telefonata, cuffie): la schermata chiude il messaggio e lo manda.
    let microphoneLost = PassthroughSubject<Void, Never>()

    func startTransmitting() {
        logger.logAudioInfo("Avvio trasmissione audio...")
        LastVoice.shared.stop()

        guard !connectedPeers.isEmpty || TalkyCrossPlatformManager.shared.connectedPeerCount > 0 else {
            lastError = WalkieTalkieError.noConnectedPeers
            return
        }

        guard audioManager.hasAudioPermission else {
            lastError = WalkieTalkieError.audioPermissionDenied
            return
        }

        // Da qui e fino a fine trasmissione nessun paywall può aprirsi: un
        // walkie-talkie che interrompe chi sta parlando per vendergli qualcosa
        // è esattamente il motivo per cui si prendono le stelle singole.
        PaywallTriggerManager.shared.isConversationActive = true

        closeMicrophone()
        recorded.reset()
        do {
            try openMicrophone()
            transmissionStartTime = Date()
            logger.logAudioInfo("Trasmissione audio avviata.")
        } catch {
            micFailed("start", error)
            lastError = WalkieTalkieError.audioSetupFailed(underlying: error)
        }
    }

    /// Cuffie collegate o staccate mentre si parla: iOS ferma il motore. Si riapre senza buttare quello gia' detto.
    private func microfonoCambiato(_ motore: AnyObject) {
        guard transmissionStartTime != nil, motore === audioEngine else { return }
        closeMicrophone()
        do { try openMicrophone() } catch { micFailed("device changed", error) }
    }

    private func micFailed(_ step: String, _ error: Error) {
        Faults.shared.report(.micFailed, "walkie " + step, error)
        // Al giro dopo: la schermata sta ancora aprendo la trasmissione.
        DispatchQueue.main.async { self.microphoneLost.send() }
    }

    func stopTransmitting() {
        // La conversazione è finita: da qui il paywall può tornare a parlare. Va rilasciato prima di registrare
        // la trasmissione, altrimenti il traguardo delle 20 verrebbe scartato da solo.
        PaywallTriggerManager.shared.isConversationActive = false
        guard let inizio = transmissionStartTime else { return }
        transmissionStartTime = nil

        restaSveglio()
        closeMicrophone()
        let durata = Date().timeIntervalSince(inizio)
        // Solo la voce partita davvero conta come uso dell'app, e solo allora ha senso chiedere una recensione.
        guard sendAccumulatedAudio(durata: durata) else { return }
        firebaseManager.trackWalkieTalkieUsage(duration: durata)
        ReviewPromptManager.shared.recordTransmission(connectedPeerCount: connectedWalkies)
        PaywallTriggerManager.shared.registerTransmission(connectedPeerCount: connectedWalkies)
    }

    /// iPhone, Android e Mac insieme.
    private var connectedWalkies: Int { connectedPeers.count + TalkyCrossPlatformManager.shared.connectedPeerCount }

    /// Chi esce da Talky con il dito sul tasto chiude il messaggio, ma a microfono fermo iOS addormenta l'app
    /// prima che la voce sia partita. Si chiede qualche secondo in piu'.
    private func restaSveglio() {
        var attesa = UIBackgroundTaskIdentifier.invalid
        let basta = {
            guard attesa != .invalid else { return }
            UIApplication.shared.endBackgroundTask(attesa)
            attesa = .invalid
        }
        attesa = UIApplication.shared.beginBackgroundTask(withName: "voce in partenza", expirationHandler: basta)
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: basta)
    }

    /// Vero se il messaggio e' partito per qualcuno.
    private func sendAccumulatedAudio(durata: TimeInterval) -> Bool {
        let audio = recorded.drain()
        // Un tocco breve puo' non registrare niente; un secondo di silenzio perfetto no.
        if durata > 1, Faults.isDead(audio) {
            Faults.shared.report(.micSilent, audio.isEmpty ? "walkie empty" : "walkie zeros")
        }
        guard !audio.isEmpty else {
            logger.logAudioDebug("Nessun audio da inviare")
            return false
        }

        let trasmissione = Trasmissione.nuova(nome: myPeerID.displayName)
        // Se ci torna indietro da un ponte non va suonato a chi l'ha detto.
        Ponte.shared.segna(trasmissione.id)
        let invio = inoltra(trasmissione, audio: audio)

        if let errore = invio.errore {
            lastError = WalkieTalkieError.audioTransmissionFailed(underlying: errore)
            logger.logAudioError(errore, context: "Errore invio audio accumulato")
            Faults.shared.report(.voiceNotSent, "multipeer", errore)
        }
        guard invio.mandati > 0 else {
            if invio.errore == nil {
                // Il tasto si apre solo con qualcuno collegato: se n'e' andato mentre si parlava, e chi ha parlato deve saperlo.
                lastError = .noConnectedPeers
                Faults.shared.report(.voiceNotSent, "nobody left")
            }
            return false
        }
        Funnel.once(Funnel.transmissionSuccess, ["peer_count": invio.mandati])
        logger.logAudioInfo("Messaggio audio inviato a \(invio.mandati) peer: \(audio.count) bytes")

        // Pro recording: salva una copia dell'audio trasmesso (no-op se non Pro).
        DispatchQueue.main.async {
            RecordingsManager.shared.saveTransmittedAudio(audio)
        }
        return true
    }

    /// Manda un messaggio a chi non l'ha ancora, su Multipeer e su TALKY1:
    /// tutti i peer collegati tranne quello da cui e' arrivato e quelli che
    /// l'avevano gia' ricevuto direttamente. Sul main.
    @discardableResult
    private func inoltra(_ trasmissione: Trasmissione,
                         audio: Data,
                         tranneMultipeer: MCPeerID? = nil,
                         tranneUID: String? = nil) -> (mandati: Int, errore: Error?) {
        func giaServito(_ uid: String?) -> Bool {
            guard let uid else { return false }
            return uid == tranneUID || trasmissione.raggiunti.contains(Ponte.idCorto(uid))
        }
        // `connectedPeers` si aggiorna un attimo dopo: con uno gia' uscito `send` fallisce per tutti.
        let vivi = session.connectedPeers
        let viaMultipeer = connectedPeers.filter { vivi.contains($0) && $0 != tranneMultipeer && !giaServito(uidPerPeer[$0]) }
        let viaTalky1 = TalkyCrossPlatformManager.shared.connectedPeerIDs.filter { !giaServito($0) }
        guard !viaMultipeer.isEmpty || !viaTalky1.isEmpty else { return (0, nil) }

        // Chi lo riceve da qui non deve riceverlo di nuovo da un altro ponte.
        var uscita = trasmissione
        uscita.raggiunti.formUnion(viaMultipeer.compactMap { uidPerPeer[$0] }.map(Ponte.idCorto))
        uscita.raggiunti.formUnion(viaTalky1.map(Ponte.idCorto))

        var mandati = 0
        var errore: Error?
        if !viaMultipeer.isEmpty {
            do {
                try session.send(IntestazioneMultipeer.impacchetta(uscita, audio: audio), toPeers: viaMultipeer, with: .reliable)
                mandati += viaMultipeer.count
                if uscita.vuoleRicevuta {
                    Ricevute.shared.partito(uscita.id, a: viaMultipeer.map(Self.chiave), via: "multipeer", byte: audio.count)
                }
            } catch {
                errore = error
                logger.logNetworkError(error, context: "Invio Multipeer (ttl \(uscita.ttl))")
            }
        }
        if !viaTalky1.isEmpty {
            TalkyCrossPlatformManager.shared.sendAudio(floatPCM: audio, trasmissione: uscita, a: viaTalky1)
            mandati += viaTalky1.count
        }
        if tranneMultipeer != nil || tranneUID != nil {
            logger.logAudioInfo("Ponte: ritrasmesso a \(mandati) peer (ttl \(uscita.ttl))")
        }
        return (mandati, errore)
    }

    /// Suona un messaggio ricevuto e aggiorna indicatori e cronologia. Sul main.
    private func riproduci(_ audio: Data, talker: String) {
        mostraRicezione(da: talker)
        audioManager.playReceivedAudio(audio, talker: talker)
        LastVoice.shared.keep(audio, float: true, from: talker)
        ricezioneFinita(da: talker, byte: audio.count)
    }

    /// Chi sta parlando, che arrivi da un iPhone, da un Mac o da un Android. Sul main.
    private func mostraRicezione(da talker: String) {
        spegniIndicatore?.cancel()
        isReceiving = true
        // Con un'altra voce che suona ancora, il nome cambia quando tocca a questa.
        if !audioManager.isSounding { currentTalkerName = talker }
        syncWalkieLiveActivity()
        FirstTimeEventTracker.shared.fireOnce(FirstTimeEventTracker.Events.reception)
        notificationManager.sendIncomingTransmissionNotification()
    }

    /// Mette il messaggio in cronologia e spegne l'indicatore poco dopo. Sul main.
    private func ricezioneFinita(da talker: String, byte: Int) {
        // Privacy: NON salviamo l'audio ricevuto da altri peer (GDPR + App Store review).
        // L'ultimo messaggio resta solo in memoria, in LastVoice.
        // Solo metadata (peer, timestamp, durata stimata) finiscono nella cronologia.
        if byte > 0 {
            TransmissionHistoryManager.shared.recordReception(peerName: talker, dataSize: byte)
        }
        spegniIndicatore(fra: 2)
    }

    /// Un messaggio arriva tutto insieme e poi suona anche due minuti: finche' si sente, chi parla resta scritto.
    private func spegniIndicatore(fra secondi: TimeInterval) {
        spegniIndicatore?.cancel()
        let spegni = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.audioManager.chiudiSeFerma()
            guard !self.audioManager.isSounding else { return self.spegniIndicatore(fra: 0.5) }
            self.isReceiving = false
            self.currentTalkerName = nil
            self.syncWalkieLiveActivity()
        }
        spegniIndicatore = spegni
        DispatchQueue.main.asyncAfter(deadline: .now() + secondi, execute: spegni)
    }
}

// MARK: - Tentativi di collegamento

extension MultipeerManager {
    /// Chiave stabile di un peer per `fasiCollegamento`: due MCPeerID dello
    /// stesso telefono (stesso avvio) hanno lo stesso hash.
    nonisolated static func chiave(_ peer: MCPeerID) -> String { "\(peer.hash)" }

    func faseCollegamento(_ peer: MCPeerID) -> Tentativi.Fase? {
        fasiCollegamento[Self.chiave(peer)]
    }

    /// Riprova dell'utente su una riga ferma: serie nuova, anche dopo un no.
    func riprova(_ peer: MCPeerID) {
        invitePeer(peer, daUtente: true)
    }

    #if DEBUG && targetEnvironment(simulator)
    /// `-screenshotPairing YES`: due telefoni finti in Esplora, uno trovato e
    /// uno fermo dopo tre inviti scaduti, per vedere la scheda d'aiuto nel
    /// simulatore, dove Multipeer non trova nessuno.
    func mostraPerProva() {
        let fermo = MCPeerID(displayName: "iPhone di Marco")
        let trovato = MCPeerID(displayName: "iPad di Giulia")
        discoveredPeers = [fermo, trovato]
        let chiave = Self.chiave(fermo)
        let ora = Date()
        for _ in 1...Tentativi.massimo {
            _ = tentativi.invito(chiave, ora: ora, daUtente: false)
            _ = tentativi.caduto(chiave, motivo: .scaduto, ora: ora)
        }
        peerPerChiave[chiave] = fermo
        pubblicaFasi()
        logger.logNetworkInfo("prova: \(discoveredPeers.count) telefoni finti in Esplora")
    }
    #endif

    /// "Cerca di nuovo": ricerca da capo e righe ferme ripulite.
    func cercaDiNuovo() {
        for (chiave, fase) in tentativi.fasi where !fase.inCorso && fase != .collegato {
            tentativi.dimentica(chiave)
            peerPerChiave[chiave] = nil
        }
        pubblicaFasi()
        riavviaRicerca(motivo: "richiesta dall'utente")
        nuovaRicerca()
    }

    fileprivate func pubblicaFasi() {
        if fasiCollegamento != tentativi.fasi { fasiCollegamento = tentativi.fasi }
    }

    fileprivate func invitoIncrociato(_ peer: MCPeerID) -> Bool {
        guard let inviato = invitiInVolo[peer] else { return false }
        return Date().timeIntervalSince(inviato) < connectionTimeout + 2
    }

    fileprivate func segnaAccettato(_ peer: MCPeerID) {
        let chiave = Self.chiave(peer)
        peerPerChiave[chiave] = peer
        tentativi.accettato(chiave, ora: Date())
        pubblicaFasi()
        avviaOrologio()
    }

    /// Un tentativo e' finito senza collegamento: motivo a Firebase, e il giro
    /// dopo se `Tentativi` lo concede. Sul main.
    fileprivate func chiudiTentativo(_ peer: MCPeerID, motivo: Tentativi.Motivo) {
        let chiave = Self.chiave(peer)
        peerPerChiave[chiave] = peer
        // Chi non risponde ha Talky chiusa, chi era gia' collegato se n'e' andato: guasto e' solo un si' che non si chiude.
        let guasto = tentativi.invitatoDaNoi(chiave) && motivo.siRiprova && motivo != .scaduto && !giaCollegati.contains(peer)
        let decisione = tentativi.caduto(chiave, motivo: motivo, ora: Date())
        // `gave_up` dice chi e' rimasto davvero fuori: un giro andato male spesso riesce al successivo.
        var finito = false
        if case .arrenditi = decisione { finito = true }
        Funnel.log(Funnel.connectionFailed, ["reason": motivo.rawValue, "transport": "multipeer", "gave_up": finito ? "yes" : "no"])
        if finito, guasto { Faults.shared.report(.linkGaveUp, "multipeer " + motivo.rawValue) }
        switch decisione {
        case .riprova(let numero, let fra):
            logger.logNetworkInfo("\(peer.displayName): \(motivo.rawValue), tentativo \(numero) fra \(Int(fra)) s")
            avviaOrologio()
        case .arrenditi(let motivo):
            logger.logNetworkInfo("\(peer.displayName): \(motivo.rawValue), niente altri tentativi")
        }
        pubblicaFasi()
    }

    fileprivate func azzeraTentativi() {
        tentativi.dimenticaTutto()
        peerPerChiave.removeAll()
        cedutoIl.removeAll()
        pubblicaFasi()
    }

    fileprivate func nuovaRicerca() {
        ricercaDal = Date()
        ripartenzeRicerca = 0
        ultimaRipartenza = nil
    }

    fileprivate func avviaOrologio() {
        guard orologio == nil else { return }
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            self?.battito()
        }
        RunLoop.main.add(timer, forMode: .common)
        orologio = timer
    }

    fileprivate func fermaOrologio() {
        orologio?.invalidate()
        orologio = nil
    }

    /// Ogni secondo a ricerca accesa: niente tentativi appesi, i giri
    /// automatici al loro momento e la ricerca da capo se non si vede nessuno.
    private func battito() {
        let ora = Date()

        for (chiave, motivo) in tentativi.scaduti(ora: ora) {
            guard let peer = peerPerChiave[chiave] else {
                tentativi.dimentica(chiave)
                continue
            }
            logger.logNetworkWarning("\(peer.displayName): fermo oltre il limite (\(motivo.rawValue)), si chiude")
            // Multipeer non ha chiuso da solo: lo si chiude, cosi' il giro dopo
            // parte da una sessione pulita e non da una negoziazione a meta'.
            session.cancelConnectPeer(peer)
            invitiInVolo[peer] = nil
            accettatiInAttesa.remove(peer)
            chiudiTentativo(peer, motivo: motivo)
        }

        for chiave in tentativi.pronti(ora: ora) {
            guard let peer = peerPerChiave[chiave] else {
                tentativi.dimentica(chiave)
                continue
            }
            if connectedPeers.contains(peer) {
                tentativi.collegato(chiave, ora: ora)
            } else if discoveredPeers.contains(peer) {
                invitePeer(peer, daUtente: false)
            } else if ora.timeIntervalSince(ricercaDal) > Tentativi.limiteInvito,
                      case .nuovoTentativo(_, let alle) = tentativi.fase(chiave),
                      ora.timeIntervalSince(alle) > Tentativi.limiteInvito {
                // Aspettato un invito intero che ricompaia: non c'e' piu'.
                tentativi.sparito(chiave, ora: ora)
            }
        }
        pubblicaFasi()

        let nessuno = discoveredPeers.isEmpty && connectedPeers.isEmpty
            && TalkyCrossPlatformManager.shared.connectedPeerCount == 0
        let quieto = invitiInVolo.isEmpty && invitiInCoda.isEmpty && accettatiInAttesa.isEmpty
        if isBrowsing, nessuno, quieto, UIApplication.shared.applicationState == .active,
           RipartenzaRicerca.tocca(inizio: ricercaDal, ultima: ultimaRipartenza, fatte: ripartenzeRicerca, ora: ora) {
            ripartenzeRicerca += 1
            ultimaRipartenza = ora
            riavviaRicerca(motivo: "nessuno trovato, \(ripartenzeRicerca) di \(RipartenzaRicerca.massimo)")
        }

        // A ricerca spenta e senza niente in corso il battito non serve.
        if !isBrowsing, !tentativi.fasi.values.contains(where: \.inCorso) {
            fermaOrologio()
        }
    }

    /// Un MCNearbyServiceBrowser fermato non si riaccende: rifatto partire, la
    /// cancellazione Bonjour rimasta in coda sul main run loop trova la sua
    /// sorgente gia' liberata e l'app si chiude (_BrowserCancel ->
    /// CFRunLoopSourceInvalidate). Succedeva alla ricerca da capo, dopo 20-50
    /// secondi da soli in Esplora; riprodotto e verificato sul Mac con
    /// scripts/prove/mc_riavvio.swift. Quindi si ferma e se ne fa uno nuovo.
    /// L'annuncio (MCNearbyServiceAdvertiser) si riaccende senza problemi.
    private func fermaBrowser() {
        Self.congeda(browser)
        browser = MCNearbyServiceBrowser(peer: myPeerID, serviceType: serviceType)
        browser.delegate = self
    }

    /// Ferma un browser e lo tiene in vita ancora un po'. Rilasciato subito,
    /// gli avvisi Bonjour gia' in coda sul main run loop trovano la memoria
    /// liberata e l'app si chiude (_MonitorCancel -> objc_loadWeak; si riproduce
    /// con `mc_riavvio rilasciato`).
    private static func congeda(_ browser: MCNearbyServiceBrowser) {
        browser.stopBrowsingForPeers()
        browser.delegate = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { withExtendedLifetime(browser) {} }
    }

    /// Ferma e riavvia annuncio e ricerca Multipeer e TALKY1, senza toccare
    /// le sessioni gia' collegate.
    fileprivate func riavviaRicerca(motivo: String) {
        logger.logNetworkInfo("Ricerca da capo: \(motivo)")
        let annunciava = isAdvertising
        let cercava = isBrowsing
        advertiser.stopAdvertisingPeer()
        fermaBrowser()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self else { return }
            // Nel frattempo qualcuno puo' aver spento il walkie.
            if annunciava, self.isAdvertising { self.advertiser.startAdvertisingPeer() }
            if cercava, self.isBrowsing { self.browser.startBrowsingForPeers() }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 10) { [weak self] in self?.togliFantasmi() }
        TalkyCrossPlatformManager.shared.riavvia()
        LocalNetworkGuard.shared.recheck()
    }

    /// Dopo una ripartenza l'uscita di chi aveva trovato il browser vecchio non arriva piu' a nessuno: chi il nuovo
    /// non ha ritrovato in dieci secondi non c'e'.
    private func togliFantasmi() {
        guard isBrowsing else { return }
        for (peer, trovato) in trovatoDa where trovato.browser !== browser && !connectedPeers.contains(peer) {
            let chiave = Self.chiave(peer)
            guard tentativi.fase(chiave)?.inCorso != true else { continue }
            trovatoDa[peer] = nil
            discoveredPeers.removeAll { $0 == peer }
            tentativi.dimentica(chiave)
            peerPerChiave[chiave] = nil
        }
        pubblicaFasi()
    }

    fileprivate func riprendiDopoPrimoPiano() {
        let eraInBackground = passataInBackground
        passataInBackground = false
        guard isBrowsing, connectedPeers.isEmpty, invitiInCoda.isEmpty else { return }
        // Una finestra di sistema o il Centro di Controllo non sono uno schermo spento:
        // ripartire qui staccava l'Android o il Mac con cui si stava parlando.
        guard eraInBackground || TalkyCrossPlatformManager.shared.connectedPeerCount == 0 else { return }
        riavviaRicerca(motivo: "app tornata in primo piano")
        nuovaRicerca()
        avviaOrologio()
    }

    /// Lo stesso MCPeerID a ogni avvio, come chiede Apple: con uno nuovo a ogni
    /// apertura gli altri telefoni vedono per un po' anche quello vecchio, che
    /// non risponde, e chi tocca quello resta senza collegamento.
    static func peerIDDiQuestoTelefono() -> MCPeerID {
        let nome = nomePerMultipeer(UIDevice.current.name)
        let chiave = "multipeer_peer_id"
        if let dati = UserDefaults.standard.data(forKey: chiave),
           let salvato = try? NSKeyedUnarchiver.unarchivedObject(ofClass: MCPeerID.self, from: dati),
           salvato.displayName == nome {
            return salvato
        }
        let nuovo = MCPeerID(displayName: nome)
        if let dati = try? NSKeyedArchiver.archivedData(withRootObject: nuovo, requiringSecureCoding: true) {
            UserDefaults.standard.set(dati, forKey: chiave)
        }
        return nuovo
    }

    /// Multipeer si ferma con un'eccezione se il nome supera 63 byte UTF-8 o e'
    /// vuoto: su iOS 15 il nome e' quello scelto dall'utente, e uno lungo con
    /// le emoji ci arriva.
    static func nomePerMultipeer(_ nome: String) -> String {
        var corto = nome.trimmingCharacters(in: .whitespacesAndNewlines)
        while corto.utf8.count > 63 { corto.removeLast() }
        return corto.isEmpty ? "Talky" : corto
    }
}

// MARK: - MCSessionDelegate

extension MultipeerManager: MCSessionDelegate {
    func session(_ session: MCSession, peer peerID: MCPeerID, didChange state: MCSessionState) {
        logger.logNetworkInfo("Peer \(peerID.displayName) cambiato stato: \(state.description)")
        
        DispatchQueue.main.async {
            switch state {
            case .connected:
                if !self.connectedPeers.contains(peerID) {
                    if self.connectedPeers.isEmpty { self.audioManager.prendiSessione() }
                    self.connectedPeers.append(peerID)
                    self.logger.logNetworkInfo("Peer \(peerID.displayName) connesso. Totale connessi: \(self.connectedPeers.count)")

                    // Aggiorna il monitoraggio delle performance
                    self.performanceMonitor.updateConnectionCount(self.connectedPeers.count)

                    // Traccia connessione in Firebase
                    self.firebaseManager.trackDeviceConnection()

                    // Feedback aptico e notifica per connessione
                    self.hapticManager.connectionEstablished()
                    self.notificationManager.sendConnectionEstablishedNotification(deviceName: peerID.displayName)
                    Funnel.once(Funnel.connectionEstablished, ["transport": "multipeer"])
                }
                if self.invitiInVolo.removeValue(forKey: peerID) != nil {
                    self.invitatiDaNoi.insert(peerID)
                }
                self.accettatiInAttesa.remove(peerID)
                self.cedutoIl[peerID] = nil
                self.giaCollegati.insert(peerID)
                if self.daAccoppiare.remove(peerID) != nil {
                    self.mandaSegretoCoppia(a: peerID)
                }
                let chiave = Self.chiave(peerID)
                self.peerPerChiave[chiave] = peerID
                self.tentativi.collegato(chiave, ora: Date())
                self.pubblicaFasi()
                self.connectionStatus = String(format: "status.connected_count".localized, self.connectedPeers.count)

                // Avvia heartbeat quando si connette il primo peer
                if self.connectedPeers.count == 1 {
                    self.startHeartbeat()
                }

                self.syncWalkieLiveActivity()

            case .notConnected:
                let wasConnected = self.connectedPeers.contains(peerID)
                self.connectedPeers.removeAll { $0 == peerID }
                self.daAccoppiare.remove(peerID)
                self.invitatiDaNoi.remove(peerID)
                self.logger.logNetworkInfo("Peer \(peerID.displayName) disconnesso. Totale connessi: \(self.connectedPeers.count)")
                self.connectionStatus = self.connectedPeers.isEmpty ? "status.disconnected".localized : String(format: "status.connected_count".localized, self.connectedPeers.count)
                
                // Aggiorna il monitoraggio delle performance
                self.performanceMonitor.updateConnectionCount(self.connectedPeers.count)
                
                // Feedback aptico e notifica per disconnessione solo se era precedentemente connesso
                if wasConnected {
                    // Traccia disconnessione in Firebase
                    self.firebaseManager.trackDeviceDisconnection()
                    Ricevute.shared.perso(Self.chiave(peerID))
                    
                    self.hapticManager.connectionLost()
                    self.notificationManager.sendConnectionLostNotification(deviceName: peerID.displayName)
                    self.handlePeerDisconnection(peerID)
                } else if let ceduto = self.cedutoIl[peerID], Date().timeIntervalSince(ceduto) < 5,
                          self.invitiInVolo[peerID] == nil {
                    // E' il nostro invito incrociato, rifiutato dall'altro come
                    // previsto: il collegamento passa dal suo.
                    self.logger.logNetworkInfo("Invito incrociato con \(peerID.displayName) chiuso, resta il suo")
                } else if let motivo = self.motivoFallimento(peerID) {
                    self.chiudiTentativo(peerID, motivo: motivo)
                }
                
                // Ferma heartbeat quando non ci sono più peer connessi
                if self.connectedPeers.isEmpty {
                    self.stopHeartbeat()
                }

                self.syncWalkieLiveActivity()

            case .connecting:
                self.logger.logNetworkDebug("Connessione in corso con \(peerID.displayName)")
                self.connectionStatus = "status.connecting".localized
                let chiave = Self.chiave(peerID)
                self.peerPerChiave[chiave] = peerID
                self.tentativi.inCollegamento(chiave, ora: Date())
                self.pubblicaFasi()
                
            @unknown default:
                self.logger.logNetworkWarning("Stato sconosciuto per peer \(peerID.displayName): \(state.rawValue)")
            }
        }
    }
    
    /// Perche' non si e' arrivati al collegamento, nil se non c'era un tentativo
    /// nostro in corso. Multipeer non dice se l'altro ha rifiutato o non ha
    /// risposto: un no arriva subito, un silenzio allo scadere del timeout.
    private func motivoFallimento(_ peerID: MCPeerID) -> Tentativi.Motivo? {
        let negato = LocalNetworkGuard.shared.isDenied
        if let inviato = invitiInVolo.removeValue(forKey: peerID) {
            if negato { return .permesso }
            // Un no arriva subito; dopo una negoziazione partita (`.connecting`)
            // un fallimento rapido e' la negoziazione, non un rifiuto.
            if case .collegamento = tentativi.fase(Self.chiave(peerID)) { return .negoziazione }
            return Date().timeIntervalSince(inviato) < connectionTimeout - 1 ? .rifiutato : .scaduto
        }
        if accettatiInAttesa.remove(peerID) != nil {
            return negato ? .permesso : .negoziazione
        }
        return nil
    }

    func session(_ session: MCSession, didReceive data: Data, fromPeer peerID: MCPeerID) {
        DispatchQueue.main.async {
            // Gestisci messaggi heartbeat
            if data == Data("HEARTBEAT".utf8) {
                self.logger.logNetworkDebug("Heartbeat ricevuto da \(peerID.displayName)")
                return
            }
            guard !data.isEmpty else {
                self.logger.logAudioDebug("Dati vuoti ricevuti da \(peerID.displayName)")
                return
            }

            // Versione vecchia: Float32 nudo, si suona e basta (senza id non si
            // puo' sapere se altrove e' gia' arrivato, quindi non si ritrasmette).
            guard let pacchetto = IntestazioneMultipeer.spacchetta(data) else {
                self.logger.logAudioInfo("Messaggio audio ricevuto da \(peerID.displayName): \(data.count) bytes")
                self.riproduci(data, talker: peerID.displayName)
                return
            }
            self.peerConPonte.insert(peerID)

            let trasmissione: Trasmissione
            var audio: Data
            switch pacchetto {
            case .ricevuta(let id):
                return Ricevute.shared.arrivato(id, a: Self.chiave(peerID), via: "multipeer")
            case .coppia(let segreto):
                // Solo da chi abbiamo invitato noi, e una volta: e' la sua
                // risposta al nostro tocco, non qualcosa che un peer qualsiasi
                // possa piantare.
                if self.invitatiDaNoi.remove(peerID) != nil {
                    CoppieFidate.salva(segreto, nome: peerID.displayName)
                    self.logger.logNetworkInfo("Coppia ricordata con \(peerID.displayName)")
                } else {
                    self.logger.logNetworkWarning("Segreto di coppia non richiesto da \(peerID.displayName), ignorato")
                }
                return
            case .trasmissione(let t, let a):
                trasmissione = t
                audio = a
            }

            // Con tutte le tratte intatte l'ha detto proprio questo peer: e' il suo uid.
            if trasmissione.ttl == Trasmissione.ttlIniziale, !trasmissione.origine.isEmpty {
                self.uidPerPeer[peerID] = trasmissione.origine
            }
            let prima = Ponte.shared.primaVolta(trasmissione.id)
            if trasmissione.vuoleRicevuta {
                Ricevute.shared.risponde(Self.chiave(peerID))
                Ponte.shared.quandoArrivato(trasmissione.id, su: .main) {
                    // Se non parte lo segnala chi la aspetta.
                    try? session.send(IntestazioneMultipeer.impacchettaRicevuta(id: trasmissione.id), toPeers: [peerID], with: .reliable)
                }
            }
            guard prima else {
                self.logger.logAudioDebug("Ponte: doppione da \(peerID.displayName) scartato")
                return
            }
            let nome = trasmissione.nomeOrigine.isEmpty ? peerID.displayName : trasmissione.nomeOrigine
            self.logger.logAudioInfo("Messaggio audio ricevuto da \(peerID.displayName) (ttl \(trasmissione.ttl)): \(audio.count) bytes")
            self.riproduci(audio, talker: nome)

            if trasmissione.ttl > 1 {
                if audio.count > VoiceMessage.floatBytes {
                    audio = audio.prefix(VoiceMessage.floatBytes)
                }
                let da = self.uidPerPeer[peerID]
                self.inoltra(trasmissione.perIlPonte(arrivataDa: da), audio: audio, tranneMultipeer: peerID, tranneUID: da)
            }
        }
    }

    /// Il segreto della coppia, generato da chi ha accettato a mano e mandato
    /// una volta dentro la sessione: da qui in poi i due telefoni si
    /// riconoscono negli inviti senza chiedere. Sul main.
    private func mandaSegretoCoppia(a peerID: MCPeerID) {
        let segreto = CoppieFidate.nuova(nome: peerID.displayName)
        do {
            try session.send(IntestazioneMultipeer.impacchettaCoppia(segreto: segreto), toPeers: [peerID], with: .reliable)
            logger.logNetworkInfo("Coppia proposta a \(peerID.displayName)")
        } catch {
            CoppieFidate.dimentica(segreto)
            logger.logNetworkError(error, context: "Invio segreto di coppia")
        }
    }
    
    /// Senza identita' (`securityIdentity: nil`) il certificato dell'altro
    /// e' sempre vuoto: lo si accetta esplicitamente. Su alcuni iOS, lasciato
    /// senza risposta, la negoziazione restava in "collegamento in corso".
    func session(_ session: MCSession, didReceiveCertificate certificate: [Any]?, fromPeer peerID: MCPeerID, certificateHandler: @escaping (Bool) -> Void) {
        certificateHandler(true)
    }

    func session(_ session: MCSession, didReceive stream: InputStream, withName streamName: String, fromPeer peerID: MCPeerID) {
        logger.logNetworkWarning("Stream ricevuto non gestito: \(streamName) da \(peerID.displayName)")
    }
    
    func session(_ session: MCSession, didStartReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, with progress: Progress) {
        logger.logNetworkWarning("Risorsa ricevuta non gestita: \(resourceName) da \(peerID.displayName)")
    }
    
    func session(_ session: MCSession, didFinishReceivingResourceWithName resourceName: String, fromPeer peerID: MCPeerID, at localURL: URL?, withError error: Error?) {
        if let error = error {
            logger.logNetworkError(error, context: "Ricezione risorsa \(resourceName)")
        } else {
            logger.logNetworkInfo("Risorsa \(resourceName) ricevuta da \(peerID.displayName)")
        }
    }
}

// MARK: - Extensions
extension MCSessionState {
    var description: String {
        switch self {
        case .notConnected: return "Non connesso"
        case .connecting: return "Connessione in corso"
        case .connected: return "Connesso"
        @unknown default: return "Stato sconosciuto (\(rawValue))"
        }
    }
}

// MARK: - MCNearbyServiceAdvertiserDelegate

extension MultipeerManager: MCNearbyServiceAdvertiserDelegate {
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer peerID: MCPeerID, withContext context: Data?, invitationHandler: @escaping (Bool, MCSession?) -> Void) {
        logger.logNetworkInfo("Ricevuto invito da: \(peerID.displayName)")

        // Filtro canale tramite il CONTEXT dell'invito (non più tramite `discoveredPeers`).
        // Il vecchio guard `discoveredPeers.contains(peerID)` era una race condition: se il
        // nostro browser non aveva ancora scoperto il mittente, l'invito VALIDO veniva
        // rifiutato in silenzio → l'utente vedeva "non si connette" pur essendo vicino.
        // Prima riga: il canale del mittente (context nil = versione molto vecchia, "public").
        // Dalle versioni con il ponte, altre righe "chiave=valore" (vedi `contestoInvito`).
        let righe = context.flatMap { String(data: $0, encoding: .utf8) }?.components(separatedBy: "\n") ?? []
        let invitedChannel = righe.first ?? "public"
        func valori(_ chiave: String) -> [String] {
            righe.dropFirst().filter { $0.hasPrefix(chiave + "=") }.map { String($0.dropFirst(chiave.count + 1)) }
        }
        let uidNelContesto = valori("uid").first
        let quando = valori("ts").first.flatMap(Int.init)
        let firme = Array(valori("t").prefix(CoppieFidate.firmePerInvito))
        let haPonte = righe.count > 1
        guard invitedChannel == currentChannelID else {
            logger.logNetworkError(WalkieTalkieError.invalidPeer, context: "Invito da canale diverso: '\(invitedChannel)' ≠ '\(currentChannelID)'")
            invitationHandler(false, nil)
            return
        }

        DispatchQueue.main.async {
            if let uidNelContesto { self.uidPerPeer[peerID] = uidNelContesto }
            if haPonte { self.peerConPonte.insert(peerID) }

            if self.declinedPeers.contains(peerID) {
                self.logger.logNetworkInfo("Invito di \(peerID.displayName) declinato: rifiutato da poco")
                invitationHandler(false, nil)
                return
            }

            guard self.connectedPeers.count + self.accettatiInAttesa.count < self.maxConcurrentConnections else {
                self.logger.logNetworkWarning("Invito di \(peerID.displayName) declinato: gruppo pieno")
                invitationHandler(false, nil)
                return
            }

            // Ci siamo invitati a vicenda nello stesso momento: due si' aprono
            // due negoziazioni per la stessa coppia e Multipeer resta appeso
            // ("bleibt hängen"). Vale un invito solo, quello dell'uid minore,
            // e l'altro telefono fa lo stesso conto.
            if self.invitoIncrociato(peerID) {
                if Tentativi.accettoIlSuo(suo: self.uidPerPeer[peerID], mio: self.instanceID) {
                    self.logger.logNetworkInfo("Invito incrociato con \(peerID.displayName): vale il suo")
                    self.invitiInVolo[peerID] = nil
                    self.cedutoIl[peerID] = Date()
                    self.accettatiInAttesa.insert(peerID)
                    self.segnaAccettato(peerID)
                    invitationHandler(true, self.session)
                } else {
                    self.logger.logNetworkInfo("Invito incrociato con \(peerID.displayName): vale il mio")
                    invitationHandler(false, nil)
                }
                return
            }

            // "64 clicks to accept for one 8 person call" (recensione App Store):
            // chi e' gia' stato accettato, chi e' sul nostro canale privato e chi
            // stiamo invitando noi entra senza domande.
            let coppia = quando.map {
                CoppieFidate.riconosce(firme: firme, quando: $0, invitato: self.instanceID, nome: peerID.displayName)
            } ?? false
            if let motivo = self.motivoAccettazioneAutomatica(peerID, coppia: coppia) {
                self.logger.logNetworkInfo("Invito auto-accettato (\(motivo)) da \(peerID.displayName)")
                self.accettatiInAttesa.insert(peerID)
                self.segnaAccettato(peerID)
                invitationHandler(true, self.session)
                return
            }

            // Lo stesso dispositivo richiede mentre la domanda e' ancora a
            // schermo: resta la stessa domanda, cambia solo l'invito a cui
            // risponde (il piu' recente, che non e' ancora scaduto dall'altra parte).
            let invito = (id: UUID(), peer: peerID, arrivato: Date(), handler: invitationHandler)
            if let i = self.invitiInCoda.firstIndex(where: { $0.peer == peerID }) {
                self.invitiInCoda[i].handler(false, nil)
                self.invitiInCoda[i] = invito
                if i == 0 { self.mostraInvito(invito.id, peer: peerID, arrivato: invito.arrivato) }
                return
            }

            self.invitiInCoda.append(invito)
            if self.invitiInCoda.count == 1 {
                self.mostraInvito(invito.id, peer: peerID, arrivato: invito.arrivato)
            }
        }
    }
    
    func advertiser(_ advertiser: MCNearbyServiceAdvertiser, didNotStartAdvertisingPeer error: Error) {
        logger.logNetworkError(error, context: "Errore avvio advertising")
        Faults.shared.report(.searchFailed, "multipeer advertise", error)
        DispatchQueue.main.async {
            self.lastError = WalkieTalkieError.networkConnectionFailed(underlying: error)
            self.connectionStatus = "check_wifi_bluetooth".localized
        }
    }
}

// MARK: - MCNearbyServiceBrowserDelegate

extension MultipeerManager: MCNearbyServiceBrowserDelegate {
    func browser(_ browser: MCNearbyServiceBrowser, foundPeer peerID: MCPeerID, withDiscoveryInfo info: [String : String]?) {
        // Evita auto-invito e invita solo peer diversi
        guard peerID != myPeerID else {
            logger.logNetworkDebug("Ignorato auto-discovery del proprio peer")
            return
        }

        // Filtro per canale: il peer è visibile solo se condivide lo stesso channelID.
        // Peer senza chiave "channel" sono considerati "public" (retro-compatibilità).
        let peerChannel = info?["channel"] ?? "public"
        guard peerChannel == currentChannelID else {
            logger.logNetworkDebug("Peer \(peerID.displayName) ignorato: canale '\(peerChannel)' diverso da '\(currentChannelID)'")
            return
        }

        logger.logNetworkInfo("Trovato peer: \(peerID.displayName) (canale: \(peerChannel))")
        
        DispatchQueue.main.async {
            if let uid = info?["uid"] { self.uidPerPeer[peerID] = uid }
            if info?["ponte"] == "1" { self.peerConPonte.insert(peerID) }
            if info?[Trasmissione.Chiave.ricevuta] == "1" { Ricevute.shared.risponde(Self.chiave(peerID)) }
            self.trovatoDa[peerID] = (browser, peerID)
            Funnel.once(Funnel.peerFound, ["transport": "multipeer"])
            if !self.discoveredPeers.contains(peerID) {
                self.discoveredPeers.append(peerID)
                self.logger.logNetworkInfo("Peer aggiunto alla lista: \(peerID.displayName)")
                
                // Invia notifica di nuovo dispositivo rilevato
                self.notificationManager.sendDeviceDetectedNotification(deviceName: peerID.displayName)
            }
        }
        
        // Discovery is passive: users connect from Explore via an explicit tap.
        // Auto-inviting every found peer caused unsolicited connection prompts
        // and retry loops when several Talky users were nearby on the public channel.
    }

    func browser(_ browser: MCNearbyServiceBrowser, lostPeer peerID: MCPeerID) {
        logger.logNetworkInfo("Perso peer: \(peerID.displayName)")
        DispatchQueue.main.async {
            if self.trovatoDa[peerID]?.browser === browser { self.trovatoDa[peerID] = nil }
            self.discoveredPeers.removeAll { $0 == peerID }
            // Una riga ferma su "Disponibile" o su un errore di un telefono che
            // non c'e' piu' non serve; un tentativo in corso invece finisce da
            // solo, con il suo motivo.
            let chiave = Self.chiave(peerID)
            if self.tentativi.fase(chiave)?.inCorso != true, !self.connectedPeers.contains(peerID) {
                self.tentativi.dimentica(chiave)
                self.peerPerChiave[chiave] = nil
                self.pubblicaFasi()
            }
        }
    }
    
    func browser(_ browser: MCNearbyServiceBrowser, didNotStartBrowsingForPeers error: Error) {
        logger.logNetworkError(error, context: "Errore avvio browsing")
        Faults.shared.report(.searchFailed, "multipeer browse", error)
        DispatchQueue.main.async {
            self.lastError = WalkieTalkieError.networkConnectionFailed(underlying: error)
            self.connectionStatus = "check_wifi_bluetooth".localized
        }
    }
}

// MARK: - Coppie fidate

/// Chi e' stato accettato a mano una volta rientra senza domanda. Non lo si
/// riconosce da qualcosa che si vede nella ricerca dei vicini (nome, uid), che
/// chiunque puo' copiare: alla prima accettazione i due telefoni si scambiano
/// dentro la sessione un segreto casuale, e negli inviti successivi chi invita
/// porta una firma di quel segreto legata all'uid di questo avvio di chi riceve
/// e all'ora. Il segreto non viaggia mai: una firma copiata vale solo per
/// quell'avvio, per pochi minuti e una volta.
///
/// Nel Portachiavi, non in UserDefaults: e' una chiave, non una preferenza.
/// Sul main, come gli inviti.
enum CoppieFidate {
    /// Al massimo tante firme in un invito: con il nome "iPhone" (da iOS 16
    /// quasi tutti) i segreti con lo stesso nome possono essere piu' d'uno.
    static let firmePerInvito = 8
    private static let massimo = 200
    /// Scarto fra gli orologi dei due telefoni accettato per una firma.
    private static let finestra: TimeInterval = 120
    private static let servizio = "talky.coppie.multipeer"
    private static let account = "v1"

    private struct Coppia: Codable {
        var segreto: Data
        var nome: String
        var usata: Date
    }

    /// Firme gia' viste: la stessa non apre due volte.
    private static var usate: [String: Date] = [:]

    static func nuova(nome: String) -> Data {
        var byte = [UInt8](repeating: 0, count: 32)
        if SecRandomCopyBytes(kSecRandomDefault, byte.count, &byte) != errSecSuccess {
            byte = (0..<32).map { _ in UInt8.random(in: .min ... .max) }
        }
        let segreto = Data(byte)
        salva(segreto, nome: nome)
        return segreto
    }

    static func salva(_ segreto: Data, nome: String) {
        var tutte = leggi().filter { $0.segreto != segreto }
        tutte.append(Coppia(segreto: segreto, nome: nome, usata: Date()))
        scrivi(Array(tutte.sorted { $0.usata < $1.usata }.suffix(massimo)))
    }

    static func dimentica(_ segreto: Data) {
        scrivi(leggi().filter { $0.segreto != segreto })
    }

    /// Le firme da mettere nell'invito a un peer con questo nome, dalla coppia
    /// usata piu' di recente. Vuoto se non lo abbiamo mai accettato.
    static func firme(per nome: String, invitato: String, quando: Int) -> [String] {
        leggi()
            .filter { $0.nome == nome }
            .sorted { $0.usata > $1.usata }
            .prefix(firmePerInvito)
            .map { firma($0.segreto, invitato: invitato, quando: quando) }
    }

    /// Vero se una delle firme viene da un segreto che abbiamo, e' per questo
    /// avvio, e' di adesso e non e' gia' stata usata.
    static func riconosce(firme: [String], quando: Int, invitato: String, nome: String) -> Bool {
        let adesso = Date()
        guard !firme.isEmpty,
              abs(adesso.timeIntervalSince1970 - TimeInterval(quando)) <= finestra else { return false }
        usate = usate.filter { adesso.timeIntervalSince($0.value) < finestra * 2 }
        let nuove = firme.filter { usate[$0] == nil }
        guard !nuove.isEmpty else { return false }

        var tutte = leggi()
        for i in tutte.indices {
            let attesa = firma(tutte[i].segreto, invitato: invitato, quando: quando)
            guard nuove.contains(attesa) else { continue }
            usate[attesa] = adesso
            tutte[i].usata = adesso
            // Il nome serve solo a scegliere quali firme mandare: se l'altro ha
            // rinominato il telefono lo si aggiorna, il segreto resta quello.
            tutte[i].nome = nome
            scrivi(tutte)
            return true
        }
        return false
    }

    private static func firma(_ segreto: Data, invitato: String, quando: Int) -> String {
        let messaggio = Data("talky-invito|\(invitato)|\(quando)".utf8)
        let codice = HMAC<SHA256>.authenticationCode(for: messaggio, using: SymmetricKey(data: segreto))
        return Data(codice).prefix(16).base64EncodedString()
    }

    private static var interrogazione: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: servizio,
         kSecAttrAccount as String: account]
    }

    private static func leggi() -> [Coppia] {
        var q = interrogazione
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var risultato: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &risultato) == errSecSuccess,
              let dati = risultato as? Data else { return [] }
        return (try? JSONDecoder().decode([Coppia].self, from: dati)) ?? []
    }

    private static func scrivi(_ coppie: [Coppia]) {
        guard let dati = try? JSONEncoder().encode(coppie) else { return }
        let stato = SecItemUpdate(interrogazione as CFDictionary, [kSecValueData as String: dati] as CFDictionary)
        guard stato == errSecItemNotFound else { return }
        var nuovo = interrogazione
        nuovo[kSecValueData as String] = dati
        // Dopo il primo sblocco: gli inviti arrivano anche a schermo spento.
        // Senza "ThisDeviceOnly", cosi' le coppie tornano con il backup.
        nuovo[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(nuovo as CFDictionary, nil)
    }
}
