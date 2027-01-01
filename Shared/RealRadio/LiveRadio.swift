//creato da Andrea Piani - 16/10/26 - https://www.andreapiani.com - LiveRadio.swift
//  Talky
//
//  Il ricevitore dal vivo: HF e CB dai KiwiSDR pubblici, POC dai canali
//  pubblici Mumble. Solo ascolto, solo servizi gratuiti senza chiavi. Sceglie il
//  ricevitore piu' adatto, passa al successivo se uno e' pieno o cade, e
//  per il POC propone solo canali dove c'e' davvero qualcuno.

import Foundation
import Combine

/// Un canale HF della lista di Talky: stazioni che trasmettono voce o
/// segnali tutto il giorno, piu' le frequenze di chiamata dei radioamatori.
nonisolated struct HFChannel: Identifiable, Hashable, Sendable {
    enum Kind: String, Sendable {
        case aviation, time, amateur, citizens, digital
    }

    let id: String
    let name: String
    let kind: Kind
    let tuning: Tuning
    /// Dove sta il trasmettitore: si ascolta da un ricevitore vicino, cosi'
    /// il segnale arriva davvero. Nil per le bande radioamatoriali, che si
    /// ascoltano vicino a chi usa l'app.
    let latitude: Double?
    let longitude: Double?

    static let all: [HFChannel] = [
        HFChannel(id: "shannon-volmet", name: "SHANNON VOLMET", kind: .aviation,
                  tuning: Tuning(hz: 5_505_000, emission: .usb, bandwidth: 2800), latitude: 52.70, longitude: -8.92),
        HFChannel(id: "raf-volmet", name: "RAF VOLMET", kind: .aviation,
                  tuning: Tuning(hz: 5_450_000, emission: .usb, bandwidth: 2800), latitude: 51.75, longitude: -1.58),
        HFChannel(id: "newyork-volmet", name: "NEW YORK VOLMET", kind: .aviation,
                  tuning: Tuning(hz: 6_604_000, emission: .usb, bandwidth: 2800), latitude: 40.78, longitude: -73.10),
        HFChannel(id: "shanwick", name: "SHANWICK OCEANIC", kind: .aviation,
                  tuning: Tuning(hz: 8_879_000, emission: .usb, bandwidth: 2800), latitude: 52.75, longitude: -8.93),
        HFChannel(id: "wwv-10", name: "WWV 10 MHz", kind: .time,
                  tuning: Tuning(hz: 10_000_000, emission: .am, bandwidth: 4000), latitude: 40.68, longitude: -105.04),
        HFChannel(id: "wwv-15", name: "WWV 15 MHz", kind: .time,
                  tuning: Tuning(hz: 15_000_000, emission: .am, bandwidth: 4000), latitude: 40.68, longitude: -105.04),
        HFChannel(id: "chu", name: "CHU CANADA", kind: .time,
                  tuning: Tuning(hz: 7_850_000, emission: .am, bandwidth: 4000), latitude: 45.30, longitude: -75.75),
        HFChannel(id: "ham-80", name: "80 m SSB", kind: .amateur,
                  tuning: Tuning(hz: 3_700_000, emission: .lsb, bandwidth: 2800), latitude: nil, longitude: nil),
        HFChannel(id: "ham-40", name: "40 m SSB", kind: .amateur,
                  tuning: Tuning(hz: 7_150_000, emission: .lsb, bandwidth: 2800), latitude: nil, longitude: nil),
        HFChannel(id: "ham-20", name: "20 m SSB", kind: .amateur,
                  tuning: Tuning(hz: 14_250_000, emission: .usb, bandwidth: 2800), latitude: nil, longitude: nil),
        HFChannel(id: "ft8-20", name: "FT8 20 m", kind: .digital,
                  tuning: Tuning(hz: 14_074_000, emission: .usb, bandwidth: 2800), latitude: nil, longitude: nil)
    ]
}

@available(iOS 16.0, macOS 13.0, *)
@MainActor
final class LiveRadio: ObservableObject {
    static let shared = LiveRadio()

    enum Band: String, Sendable, Identifiable {
        case hf, cb, poc

        var id: Self { self }

        /// HF e CB arrivano dagli stessi ricevitori KiwiSDR.
        var isKiwi: Bool { self != .poc }
    }

    /// Funzione Pro chiesta da chi non ce l'ha: l'interfaccia propone
    /// Talky Pro o, su iPhone, un video per 24 ore.
    enum ProPrompt: String, Identifiable {
        case scan, background, freeTime, room
        var id: String { rawValue }
    }

    /// Talky Pro (o, su iPhone, il pass di 24 ore guadagnato con un video):
    /// ascolto senza limite, SCAN automatico e ascolto a schermo spento.
    /// Ogni app imposta il suo controllo all'avvio.
    var proGate: () -> Bool = { true }

    /// Falso sull'App Store cinese (HomeShop): niente canali POC ne' stanze,
    /// da qualunque parte li si chieda.
    var roomsOpen = true {
        didSet {
            guard !roomsOpen else { return }
            room = nil
            if band == .poc { stop() }
        }
    }

    @Published private(set) var band: Band?
    @Published private(set) var hfIndex = 0
    @Published private(set) var tuning: Tuning = HFChannel.all[0].tuning
    @Published private(set) var pocChannels: [MumbleLiveChannel] = []
    /// Il server POC scelto da chi usa Talky, nil finche' non ne sceglie uno:
    /// a un server pubblico ci si collega solo dopo una scelta (issue #12).
    @Published private(set) var pocIndex: Int?
    @Published private(set) var isScouting = false
    /// Squelch CB acceso: fra un passaggio e l'altro non si sente il fruscio.
    @Published private(set) var squelchOn: Bool
    /// C'e' un segnale sulla frequenza CB adesso.
    @Published private(set) var squelchOpen = false
    /// Scansione CB: salta da un canale all'altro e si ferma quando qualcuno parla.
    /// Sul POC non c'e': vorrebbe dire entrare e uscire da un server dopo l'altro.
    @Published private(set) var isScanning = false
    @Published private(set) var scanHolding = false
    @Published private(set) var state: LinkState = .idle
    /// Ricevitore HF o server POC a cui siamo collegati.
    @Published private(set) var sourceName = ""
    @Published private(set) var sourcePlace = ""
    /// Quanto e' lontano da chi ascolta il ricevitore KiwiSDR, in km.
    @Published private(set) var receiverKm: Int?
    /// Canale POC in cui siamo davvero entrati.
    @Published private(set) var channelName = ""
    @Published private(set) var talker: String?
    @Published private(set) var audience: Int?
    @Published private(set) var signalDBm: Double?
    @Published private(set) var level: Float = 0
    @Published var proPrompt: ProPrompt?
    /// Nel canale POC si puo' parlare: il server lo permette a chi entra senza registrarsi.
    @Published private(set) var canTalk = false
    /// Stanza privata in cui si e' entrati, nil sui canali pubblici.
    @Published private(set) var room: TalkyRoom? {
        didSet {
            guard room != oldValue else { return }
            roomNotes = []
            unreadNotes = 0
            wasInRoom = false
        }
    }
    /// Si e' davvero dentro il canale della stanza, non solo collegati al server.
    @Published private(set) var inRoom = false
    /// I messaggi scritti nella stanza da quando ci si e' entrati.
    @Published private(set) var roomNotes: [RoomNote] = []
    @Published private(set) var unreadNotes = 0
    /// La finestra dei messaggi e' davanti: quelli che arrivano sono gia' letti.
    var isReadingNotes = false {
        didSet { if isReadingNotes { unreadNotes = 0 } }
    }
    @Published private(set) var isTalking = false
    /// Il microfono e' negato nelle impostazioni del sistema.
    @Published private(set) var micDenied = false
    /// Una segnalazione su un canale POC: server e motivo, per chi gestisce Talky.
    /// Ogni app la manda dove legge le sue statistiche.
    var onReport: (_ server: String, _ reason: String) -> Void = { _, _ in }
    /// Un ascolto andato bene: `solidListenSeconds` di fila in linea sullo
    /// stesso collegamento, una volta per collegamento. Ogni app lo passa alla
    /// sua richiesta di recensione: da Talky 4 il CB dal vivo e' quello che
    /// la gente usa di piu', e chi lo usa da solo non arrivava mai al voto.
    var onSolidListen: () -> Void = {}
    static let solidListenSeconds = 90
    /// Chiude il passaggio di Push to Talk di sistema (iPhone): quando Talky
    /// smette di parlare da sola, iOS non deve restare "in trasmissione".
    var endSystemTransmission: () -> Void = {}
    /// Secondi gratis rimasti oggi, nil con Pro o con il pass.
    @Published private(set) var freeSecondsLeft: Int?
    /// I minuti gratis di oggi sono finiti: la banda resta scelta, muta.
    @Published private(set) var isOutOfFreeTime = false
    /// Spettro e cascata del ricevitore KiwiSDR che si ascolta.
    let panorama = Panorama()
    /// Le bande di quello che si sente, per il display a barre del POC.
    let soundBands = SoundBands()
    /// Si sta passando a un altro ricevitore perche' questo non manda lo spettro.
    @Published private(set) var spectrumSearching = false
    /// Nessun ricevitore provato manda lo spettro: si ascolta senza.
    @Published private(set) var spectrumMissing = false
    /// Il ricevitore sta mandando la cascata. Finche' e' falso lo schermo
    /// mostra lo spettro dell'audio che arriva, come l'AudioScope di Etere.
    @Published private(set) var hasWaterfall = false
    /// La ricerca di qualcuno che parla in questo momento (`findVoice`), nil
    /// quando si ascolta una stazione scelta dall'elenco.
    enum Hunt: Equatable {
        case searching
        /// Si sta ascoltando una persona trovata sulle bande dei radioamatori.
        case voice
        /// Non parla nessuno: si ascolta il meteo per i piloti, che c'e' sempre.
        case weather
        case nothing
    }
    @Published private(set) var hunt: Hunt?
    /// Dove si cerca: le bande dei radioamatori o la CB.
    @Published private(set) var huntGround = HuntGround.amateur
    private var huntTask: Task<Void, Never>?
    /// Le voci gia' sentite: "Un'altra voce" non riporta sulla stessa.
    private var heardVoices: [Int] = []
    /// Ascolto fermato perche' l'app e' andata in background senza Pro.
    @Published private(set) var isSuspended = false
    @Published var volume: Float = 0.9 {
        didSet { applyVolume() }
    }
    /// La voce della stanza la sta suonando l'Apple Watch: qui si resta muti,
    /// ma collegati.
    var isHeardOnWrist = false {
        didSet { if isHeardOnWrist != oldValue { applyVolume() } }
    }
    /// Copia della voce delle stanze per l'Apple Watch.
    var roomVoice: (@Sendable (PCMChunk) -> Void)?

    var hfChannels: [HFChannel] { HFChannel.all }
    /// Il nome da mostrare in HF: la stazione scelta, o la frequenza della voce trovata.
    var hfTitle: String {
        switch hunt {
        case .searching, .voice: "\(tuning.megahertzText) MHz \(tuning.emission.rawValue)"
        case .weather, .nothing, nil: currentHF.name
        }
    }
    var hfKind: HFChannel.Kind { hunt == .voice || hunt == .searching ? .amateur : currentHF.kind }
    var currentHF: HFChannel { HFChannel.all[hfIndex] }
    var currentPOC: MumbleLiveChannel? { pocIndex.flatMap { pocChannels.indices.contains($0) ? pocChannels[$0] : nil } }
    var isOn: Bool { band != nil }

    private let player = LivePlayer()
    private var squelch: Squelch
    /// Ultima sintonia CB, per riaccendere dove si era rimasti.
    private var cbTuning: Tuning
    private var kiwi: KiwiListener?
    private var mumble: MumbleListener?
    private var pumps: [Task<Void, Never>] = []
    private var generation = 0
    private var wasOnline = false
    private var retried = false
    private var onlineSince: Date?
    /// Nella stanza ci si era gia' entrati: se cade la rete si insiste per rientrarci.
    private var wasInRoom = false
    private var roomRetries = 0

    private var receivers: [KiwiReceiver] = []
    private var candidates: [KiwiReceiver] = []
    private var candidateIndex = 0
    private var benched: [String: Date] = [:]
    /// Salti fatti per trovare un ricevitore con lo spettro, dall'ultima accensione.
    private var spectrumHops = 0
    private let spectrumMemory = SpectrumMemory()
    private var directoryTask: Task<Void, Never>?

    private var scoutTask: Task<Void, Never>?
    private var scoutedAt: Date?
    /// Server POC che non hanno risposto: non tornano in lista finche' non si aggiorna.
    private var badServers: Set<String> = []
    /// Il nome scelto da chi usa Talky, lo stesso a ogni collegamento.
    private var username: String { MumbleManners.nickname }
    private let mic = MumbleMic()
    private let wristMic = RelayedMic()
    /// Il passaggio in corso viene dall'Apple Watch.
    private var overFromWrist = false
    private var micPump: Task<Void, Never>?
    private var micFeed: AsyncStream<Data>.Continuation?
    /// Ogni pressione ha il suo numero: dopo ogni attesa in startTalking si
    /// controlla che sia ancora quella, cosi' un tocco breve non lascia
    /// acceso il microfono.
    private var press = 0
    /// Passaggio cominciato da Push to Talk di sistema: il microfono parte
    /// quando iOS ha attivato la sessione audio.
    private var overBySystem = false
    private var micWaiting = false
    /// La sessione audio di Push to Talk e' attiva adesso. Puo' arrivare
    /// prima che startTalking sia pronto, o non arrivare affatto se era gia'
    /// attiva: per questo e' uno stato e non solo un avviso.
    private var systemSessionActive = false

    private var scanTask: Task<Void, Never>?
    private var lastVoice = Date.distantPast
    private var scanSince = Date()

    private var listenTask: Task<Void, Never>?
    private let defaults = UserDefaults.standard
    private let freeTime = DailyAllowance(dayKey: "live_free_day", usedKey: "live_free_used")
    private static let cbHzKey = "live_cb_hz"
    private static let cbEmissionKey = "live_cb_emission"
    private static let squelchKey = "live_cb_squelch"

    private var lastLevelPush = Date.distantPast
    private var lastSignalPush = Date.distantPast

    private init() {
        let on = defaults.object(forKey: Self.squelchKey) as? Bool ?? true
        squelchOn = on
        squelch = Squelch(enabled: on)
        let hz = defaults.integer(forKey: Self.cbHzKey)
        let emission = defaults.string(forKey: Self.cbEmissionKey).flatMap(Emission.init(rawValue:))
        cbTuning = CitizensBand.dial.contains(hz)
            ? CitizensBand.tuning(hz: hz, emission: emission ?? CitizensBand.usualEmission(at: hz))
            : CitizensBand.firstTuning
        player.setVolume(volume)
    }

    // MARK: comandi

    func start(_ band: Band) {
        guard self.band != band, band != .poc || roomsOpen else { return }
        stopScan()
        disconnect()
        hunt = nil
        isSuspended = false
        if band.isKiwi, scoutTask != nil {
            scoutTask?.cancel()
            scoutTask = nil
            isScouting = false
        }
        self.band = band
        panorama.clear()
        refreshFreeTime()
        guard !isOutOfFreeTime || (band == .poc && room != nil) else {
            state = .idle
            proPrompt = .freeTime
            return
        }
        player.start()
        switch band {
        case .hf:
            tuning = currentHF.tuning
            loadReceivers()
            connectHF(fresh: true)
        case .cb:
            tuning = cbTuning
            loadReceivers()
            connectHF(fresh: true)
        case .poc:
            sourceName = ""
            sourcePlace = ""
            receiverKm = nil
            // Si torna solo nella stanza o sul server scelto prima; la lista
            // si rilegge con il ping, senza entrare da nessuna parte.
            if room != nil || currentPOC != nil {
                connectPOC()
            } else {
                state = .idle
            }
            if room == nil, pocChannels.isEmpty || (scoutedAt.map { Date().timeIntervalSince($0) > 600 } ?? true) {
                scoutPOC()
            }
        }
    }

    func stop() {
        stopScan()
        isSuspended = false
        isOutOfFreeTime = false
        disconnect()
        hunt = nil
        panorama.clear()
        scoutTask?.cancel()
        scoutTask = nil
        isScouting = false
        band = nil
        player.stop()
        state = .idle
    }

    /// Canale successivo o precedente nella banda accesa.
    func step(_ delta: Int) {
        switch band {
        case .hf where hunt == .voice || hunt == .searching:
            if hunt == .voice { findVoice() }
        case .hf:
            selectHF((hfIndex + delta + HFChannel.all.count) % HFChannel.all.count)
        case .cb:
            stepCB(delta)
        case .poc:
            guard !pocChannels.isEmpty else { return }
            let from = pocIndex ?? (delta > 0 ? -1 : 0)
            selectPOC((from + delta + pocChannels.count) % pocChannels.count)
        case nil:
            break
        }
    }

    func selectHF(_ index: Int) {
        guard HFChannel.all.indices.contains(index) else { return }
        let old = HFChannel.all[hfIndex]
        let hunting = hunt != nil
        hunt = nil
        hfIndex = index
        tuning = HFChannel.all[index].tuning
        guard band == .hf else { return }
        // Stesso ricevitore se il nuovo canale si ascolta dalla stessa zona.
        let sameArea = old.latitude == currentHF.latitude && old.longitude == currentHF.longitude
        if sameArea, !hunting, let kiwi, state == .online {
            player.flush()
            signalDBm = nil
            Task { await kiwi.tune(tuning) }
        } else {
            connectHF(fresh: true)
        }
    }

    /// Sintonia fine in HF e CB, a passi di kHz.
    func nudge(kHz: Int) {
        switch band {
        case .hf:
            let hz = min(Tuning.hfRange.upperBound, max(Tuning.hfRange.lowerBound, tuning.hz + kHz * 1000))
            tuning.hz = hz
            if let kiwi { Task { await kiwi.tune(tuning) } }
        case .cb:
            let range = CitizensBand.dial
            let hz = min(range.upperBound, max(range.lowerBound, tuning.hz + kHz * 1000))
            retuneCB(CitizensBand.tuning(hz: hz, emission: tuning.emission))
        case .poc, nil:
            break
        }
    }

    // MARK: CB

    /// Numero del canale CB su cui si e' sintonizzati, nil fuori canale.
    var cbChannel: Int? { CitizensBand.channel(at: tuning.hz) }
    var cbIsDX: Bool { CitizensBand.isDX(tuning.hz) }

    /// Canale 1...40.
    func selectCBChannel(_ number: Int) {
        guard (1 ... 40).contains(number) else { return }
        let hz = CitizensBand.channels[number - 1]
        retuneCB(CitizensBand.tuning(hz: hz, emission: emissionFollowing(to: hz)))
    }

    /// Frequenza scritta a mano, in Hz. Falso se e' fuori dalla CB.
    @discardableResult
    func tuneCB(hz: Int) -> Bool {
        guard CitizensBand.dial.contains(hz) else { return false }
        retuneCB(CitizensBand.tuning(hz: hz, emission: emissionFollowing(to: hz)))
        return true
    }

    /// Dai canali alla zona DX e ritorno.
    func toggleCBSection() {
        if cbIsDX {
            selectCBChannel(19)
        } else {
            retuneCB(CitizensBand.tuning(hz: CitizensBand.dxCall, emission: .usb))
        }
    }

    /// AM, FM, LSB, USB: in CB si usano tutte e quattro.
    func cycleCBMode() {
        guard band == .cb else { return }
        let order: [Emission] = [.am, .fm, .lsb, .usb]
        let next = order[((order.firstIndex(of: tuning.emission) ?? -1) + 1) % order.count]
        retuneCB(CitizensBand.tuning(hz: tuning.hz, emission: next))
    }

    func toggleSquelch() {
        squelchOn.toggle()
        squelch.isEnabled = squelchOn
        defaults.set(squelchOn, forKey: Self.squelchKey)
    }

    /// Canale dopo canale fra i 40, a passi di 5 kHz nella zona DX. Fuori
    /// griglia (dopo una sintonia fine) va al primo canale nella direzione.
    private func stepCB(_ delta: Int) {
        let hz = tuning.hz
        if CitizensBand.isDX(hz) {
            let steps = CitizensBand.dxSteps
            let target = delta > 0 ? steps.first { $0 > hz } ?? steps[0]
                                   : steps.last { $0 < hz } ?? steps[steps.count - 1]
            retuneCB(CitizensBand.tuning(hz: target, emission: tuning.emission))
            return
        }
        if let number = CitizensBand.channel(at: hz) {
            selectCBChannel((number - 1 + delta + 40) % 40 + 1)
            return
        }
        let channels = CitizensBand.channels
        let ahead = channels.indices.filter { delta > 0 ? channels[$0] > hz : channels[$0] < hz }
        let pick = delta > 0 ? ahead.min { channels[$0] < channels[$1] } : ahead.max { channels[$0] < channels[$1] }
        selectCBChannel((pick ?? (delta > 0 ? 0 : 39)) + 1)
    }

    /// L'emissione di solito segue il canale (AM fino al 35, LSB dal 36,
    /// USB in DX); se l'ha scelta chi ascolta (FM, per esempio) resta quella.
    private func emissionFollowing(to hz: Int) -> Emission {
        let usualHere = CitizensBand.usualEmission(at: tuning.hz)
        guard band == .cb, tuning.emission != usualHere else { return CitizensBand.usualEmission(at: hz) }
        return tuning.emission
    }

    private func retuneCB(_ t: Tuning) {
        endHunt()
        cbTuning = t
        defaults.set(t.hz, forKey: Self.cbHzKey)
        defaults.set(t.emission.rawValue, forKey: Self.cbEmissionKey)
        guard band == .cb else { return }
        tuning = t
        squelch.retuned(to: t)
        squelchOpen = false
        if isScanning { scanSince = Date() }
        if let kiwi {
            if !isScanning { player.flush() }
            Task { await kiwi.tune(t) }
        } else if case .refused = state {
            // Caduta senza rete: cambiare canale e' un modo di riprovare.
            connectHF(fresh: true)
        }
    }

    func selectPOC(_ index: Int) {
        guard pocChannels.indices.contains(index) else { return }
        room = nil
        pocIndex = index
        guard band == .poc else { return }
        connectPOC()
    }

    /// Rilegge i server pubblici per trovare quelli con persone collegate adesso.
    func rescanPOC() {
        guard band == .poc else { return }
        room = nil
        disconnect()
        pocChannels = []
        pocIndex = nil
        badServers = []
        scoutPOC()
    }

    // MARK: scansione CB

    func toggleScan() {
        isScanning ? stopScan() : startScan()
    }

    func startScan() {
        guard band == .cb, !isScanning else { return }
        // Lo SCAN si prova dentro i minuti gratis: chi non l'ha mai sentito
        // fermarsi su una voce non sa perche' dovrebbe pagarlo.
        guard proGate() || !isOutOfFreeTime else {
            proPrompt = .scan
            return
        }
        endHunt()
        isScanning = true
        scanHolding = false
        scanSince = Date()
        scanTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard let self, self.isScanning, self.band == .cb else { return }
                self.cbScanTick()
            }
        }
    }

    func stopScan() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        scanHolding = false
    }

    /// Come lo SCAN di un baracchino: un attimo su ogni canale, fermo finche'
    /// lo squelch resta aperto, avanti 3 secondi dopo che il segnale e' sparito.
    /// Scorre la parte in cui si e': i 40 canali o la zona DX.
    private func cbScanTick() {
        let now = Date()
        guard state == .online else {
            scanSince = now
            return
        }
        if squelch.isOpen {
            scanHolding = true
            lastVoice = now
            return
        }
        if scanHolding {
            // Se era solo rumore o una portante muta, avanti subito.
            guard squelch.closedOnNoise || now.timeIntervalSince(lastVoice) > 3 else { return }
            scanHolding = false
            scanSince = now
            stepCB(1)
            return
        }
        // Assestamento dopo il cambio, piu' qualche pacchetto per decidere.
        if now.timeIntervalSince(scanSince) > Squelch.settle + 0.45 {
            stepCB(1)
        }
    }

    // MARK: background

    /// L'app va in background senza Pro: l'ascolto si ferma ma la banda
    /// resta scelta, cosi' al ritorno riparte da sola.
    func suspendForBackground() {
        guard band != nil, !isSuspended, !proGate() else { return }
        stopScan()
        disconnect()
        player.stop()
        state = .idle
        isSuspended = true
    }

    /// Ritorno in primo piano dopo una sospensione: riparte e propone il Pro.
    func resumeFromBackground() {
        // Le stanze non consumano i minuti gratis: un invitato che li ha
        // finiti sui canali pubblici rientra comunque nella sua stanza.
        guard isSuspended, let band, !isOutOfFreeTime || (band == .poc && room != nil) else { return }
        isSuspended = false
        player.start()
        switch band {
        case .hf, .cb: resumeKiwi()
        case .poc: resumePOC()
        }
        proPrompt = .background
    }

    // MARK: qualcuno che parla

    /// Trova una persona che sta parlando adesso e ci si sintonizza. Toccato di
    /// nuovo ne cerca un'altra. Sul POC non c'e': vorrebbe dire entrare in un
    /// server pubblico dopo l'altro (issue #12).
    func findVoice(on ground: HuntGround = .amateur) {
        stopScan()
        scoutTask?.cancel()
        scoutTask = nil
        isScouting = false
        if hunt == .voice { heardVoices.append(tuning.hz) }
        disconnect()
        isSuspended = false
        room = nil
        band = ground == .citizens ? .cb : .hf
        huntGround = ground
        panorama.clear()
        refreshFreeTime()
        guard !isOutOfFreeTime else {
            hunt = nil
            state = .idle
            proPrompt = .freeTime
            return
        }
        hunt = .searching
        // Da subito la banda dove si cerca, non la stazione ascoltata prima.
        let here = ApproximatePlace.current
        if let band = ground.bands(latitude: here.latitude, longitude: here.longitude).first { tuning = band.middle }
        state = .connecting
        sourceName = ""
        sourcePlace = ""
        receiverKm = nil
        spectrumMissing = false
        spectrumSearching = false
        hasWaterfall = false
        if receivers.isEmpty { receivers = KiwiDirectory.cached() }
        let gen = generation
        huntTask = Task { [weak self] in
            // L'elenco dice chi ha posto adesso: quello di ieri manda a vuoto.
            let fresh = (try? await KiwiDirectory.fetch()) ?? []
            guard let self, self.generation == gen, !Task.isCancelled else { return }
            if !fresh.isEmpty { self.receivers = fresh }
            guard !self.receivers.isEmpty else {
                self.hunt = .nothing
                self.state = .refused(.down)
                Faults.shared.report(.liveFailed, "no receivers")
                return
            }
            let show: @Sendable (KiwiReceiver, SpectrumSweep, Tuning) -> Void = { [weak self] receiver, sweep, tuning in
                Task { @MainActor [weak self] in self?.watchHunt(gen, receiver, sweep, tuning) }
            }
            let found = await VoiceHunt.find(on: ground, among: self.huntWaves(ground), skipping: self.heardVoices, watch: show)
            guard self.generation == gen, !Task.isCancelled else {
                if let found { await found.line.listener.disconnect() }
                return
            }
            if let found {
                self.adopt(found)
            } else if ground == .citizens {
                self.tuning = self.cbTuning
                self.player.start()
                self.connectHF(fresh: true)
                self.hunt = .nothing
            } else {
                self.listenToWeather()
            }
        }
    }

    /// Tre vicini, altri tre vicini, poi l'Europa e la costa est americana,
    /// dove si parla a quasi tutte le ore.
    private func huntWaves(_ ground: HuntGround) -> [[KiwiReceiver]] {
        let near = rankReceivers(latitude: nil, longitude: nil)
        if ground == .citizens {
            let known = Set(near.map(\.id)), size = VoiceHunt.togetherCB
            let far = Self.cbCountries(at: .now).flatMap { rankReceivers(latitude: $0.latitude, longitude: $0.longitude).prefix(2) }
            return [Array(near.prefix(size)), Array(near.dropFirst(size)), far.filter { !known.contains($0.id) }].filter { !$0.isEmpty }
        }
        var waves = [near.prefix(VoiceHunt.together), near.dropFirst(VoiceHunt.together).prefix(VoiceHunt.together)].map(Array.init)
        let known = Set(near.map(\.id))
        let europe = rankReceivers(latitude: 48, longitude: 9), america = rankReceivers(latitude: 40, longitude: -76)
        waves.append((europe.prefix(2) + america.prefix(1)).filter { !known.contains($0.id) })
        return waves.filter { !$0.isEmpty }
    }

    /// Dove la CB si usa davvero e adesso e' giorno: di notte i 27 MHz si
    /// chiudono e restano solo i vicini. I tre posti col sole piu' alto.
    private static func cbCountries(at date: Date) -> [(latitude: Double, longitude: Double)] {
        let hours = date.timeIntervalSince1970 / 3600
        func fromNoon(_ longitude: Double) -> Double {
            let local = (hours + longitude / 15).truncatingRemainder(dividingBy: 24)
            return abs(local - 12.5)
        }
        return [(51, 9), (52, 20), (38, -5), (36, -82), (34, -112), (-23, -47), (-34, 151), (36, 139), (28, 77)]
            .sorted { fromNoon($0.1) < fromNoon($1.1) }.prefix(3).map { (latitude: $0.0, longitude: $0.1) }
    }

    /// Una scelta fatta a mano in CB ferma la ricerca. Se non c'e' ancora un
    /// ricevitore si torna a quello vicino.
    private func endHunt() {
        guard band == .cb, hunt != nil else { return }
        let searching = hunt == .searching
        hunt = nil
        guard searching else { return }
        tuning = cbTuning
        connectHF(fresh: true)
    }

    /// Durante la ricerca lo schermo mostra la banda del primo ricevitore che
    /// risponde: ogni riga chiara e' qualcuno che trasmette.
    private func watchHunt(_ gen: Int, _ receiver: KiwiReceiver, _ sweep: SpectrumSweep, _ tuning: Tuning) {
        guard generation == gen, hunt == .searching else { return }
        if sourceName.isEmpty { show(receiver) }
        guard sourceName == receiver.name else { return }
        hasWaterfall = true
        self.tuning = tuning
        panorama.add(sweep, dialHz: tuning.hz, passband: KiwiFrame.passband(tuning))
    }

    private func show(_ receiver: KiwiReceiver) {
        sourceName = receiver.name
        sourcePlace = receiver.location
        let here = ApproximatePlace.current
        receiverKm = Int(receiver.distance(toLatitude: here.latitude, longitude: here.longitude).rounded())
    }

    private func adopt(_ found: VoiceHunt.Found) {
        let line = found.line
        kiwi = line.listener
        show(line.listener.receiver)
        tuning = found.tuning
        panorama.clear()
        player.start()
        attach(audio: line.audio, events: line.events)
        Task { await line.adopt(zoom: huntGround == .citizens ? 9 : 10) }
        if huntGround == .citizens, let tuned = line.squelch {
            tuned.adopted(on: found.tuning, enabled: squelchOn)
            squelch = tuned
            squelchOpen = true
            lastVoice = Date()
            cbTuning = found.tuning
            // Se cade o si cambia canale si continua da qui.
            let receiver = line.listener.receiver
            candidates = [receiver] + rankReceivers(latitude: nil, longitude: nil).filter { $0.id != receiver.id }
            candidateIndex = 0
        }
        hunt = .voice
        state = .online
        hasWaterfall = found.hasSpectrum
        wasOnline = true
        onlineSince = Date()
        startListeningClock()
    }

    /// La persona trovata ha finito di parlare: se ne cerca un'altra da soli.
    private func voiceEnded(_ gen: Int) {
        guard generation == gen, hunt == .voice else { return }
        findVoice(on: huntGround)
    }

    /// Il VOLMET piu' vicino: una voce che legge il meteo ai piloti, giorno e notte.
    private func listenToWeather() {
        let here = ApproximatePlace.current
        let id = here.longitude < -40 && here.longitude > -170 ? "newyork-volmet" : "shannon-volmet"
        hfIndex = HFChannel.all.firstIndex { $0.id == id } ?? 0
        player.start()
        connectHF(fresh: true)
        hunt = .weather
    }

    /// Riprende HF o CB da dove si era: chi ascoltava una voce trovata ne
    /// cerca un'altra, perche' quella di prima avra' finito.
    private func resumeKiwi() {
        if hunt == .voice || hunt == .searching { findVoice(on: huntGround) } else { connectHF(fresh: true) }
    }

    // MARK: tempo d'ascolto

    /// Conta solo l'ascolto vero: collegati e con il ricevitore in linea.
    private func startListeningClock() {
        guard listenTask == nil else { return }
        listenTask = Task { [weak self] in
            var heard = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { continue }
                guard self.state == .online else { heard = 0; continue }
                self.spendFreeTime(1)
                // Con lo squelch chiuso non arriva audio da ascoltare: il
                // silenzio in CB si conta qui.
                if self.hunt == .voice, self.band == .cb, self.squelchOn,
                   Date().timeIntervalSince(self.lastVoice) > SilenceWatch.limit {
                    self.findVoice(on: .citizens)
                    return
                }
                heard += 1
                // Solo se l'ascolto e' ancora aperto: chi e' appena stato
                // fermato dai minuti gratuiti non ha avuto un ascolto riuscito.
                if heard == Self.solidListenSeconds, !self.isOutOfFreeTime, self.proPrompt == nil {
                    self.onSolidListen()
                }
            }
        }
    }

    private func spendFreeTime(_ seconds: Int) {
        // Nelle stanze private non si conta: chi e' stato invitato parla
        // con chi l'ha invitato finche' vuole, la stanza l'ha aperta un Pro.
        guard !proGate(), room == nil else {
            freeSecondsLeft = nil
            return
        }
        freeTime.spend(seconds)
        freeSecondsLeft = freeTime.secondsLeft
        guard freeSecondsLeft == 0 else { return }
        stopScan()
        disconnect()
        player.stop()
        state = .idle
        isOutOfFreeTime = true
        proPrompt = .freeTime
    }

    private func refreshFreeTime() {
        if proGate() {
            freeSecondsLeft = nil
            isOutOfFreeTime = false
        } else {
            freeSecondsLeft = freeTime.secondsLeft
            isOutOfFreeTime = freeSecondsLeft == 0
        }
    }

    /// Arrivati Pro o il pass, o cominciato un giorno nuovo: se l'ascolto era
    /// fermo per i minuti finiti, riparte sulla stessa banda.
    func entitlementsChanged() {
        let wasOut = isOutOfFreeTime
        refreshFreeTime()
        guard wasOut, !isOutOfFreeTime, let band else { return }
        if proPrompt == .freeTime { proPrompt = nil }
        player.start()
        switch band {
        case .hf, .cb: resumeKiwi()
        case .poc: resumePOC()
        }
    }

    // MARK: HF

    private func loadReceivers() {
        if receivers.isEmpty { receivers = KiwiDirectory.cached() }
        guard directoryTask == nil else { return }
        directoryTask = Task { [weak self] in
            let fresh = (try? await KiwiDirectory.fetch()) ?? []
            guard let self else { return }
            self.directoryTask = nil
            guard !fresh.isEmpty else {
                if self.receivers.isEmpty, self.band?.isKiwi == true {
                    self.state = .refused(.down)
                    Faults.shared.report(.liveFailed, "no receivers")
                }
                return
            }
            let hadNone = self.receivers.isEmpty
            self.receivers = fresh
            if hadNone, self.band?.isKiwi == true { self.connectHF(fresh: true) }
        }
    }

    private func connectHF(fresh: Bool) {
        disconnect()
        guard let band, band.isKiwi, !isSuspended else { return }
        if fresh {
            // La CB si ascolta vicino a chi usa l'app, come le bande radioamatoriali.
            candidates = band == .cb ? rankReceivers(latitude: nil, longitude: nil)
                                     : rankReceivers(latitude: currentHF.latitude, longitude: currentHF.longitude)
            candidateIndex = 0
            spectrumHops = 0
            spectrumSearching = false
            if band == .hf { tuning = currentHF.tuning }
        }
        guard !receivers.isEmpty else {
            state = .connecting
            return
        }
        guard candidates.indices.contains(candidateIndex) else {
            state = .refused(.full)
            Faults.shared.report(.liveFailed, "\(band) full")
            return
        }
        let receiver = candidates[candidateIndex]
        sourceName = receiver.name
        sourcePlace = receiver.location
        let here = ApproximatePlace.current
        receiverKm = Int(receiver.distance(toLatitude: here.latitude, longitude: here.longitude).rounded())
        wasOnline = false
        onlineSince = nil
        retried = fresh ? false : retried
        squelch.reset(for: tuning)
        squelchOpen = false
        spectrumMissing = false
        hasWaterfall = false
        panorama.clear()
        // CB: sei canali in vista (58 kHz); HF: 29 kHz, una manciata di stazioni SSB.
        let listener = KiwiListener(receiver: receiver, tuning: tuning, squelch: band == .cb ? squelch : nil,
                                    spectrumZoom: band == .cb ? 9 : 10)
        kiwi = listener
        attach(audio: listener.audio, events: listener.events)
        Task { await listener.connect() }
    }

    /// I ricevitori con posti liberi, dal piu' vicino alla stazione (o a chi
    /// ascolta, per le bande radioamatoriali).
    private func rankReceivers(latitude: Double?, longitude: Double?) -> [KiwiReceiver] {
        let here = ApproximatePlace.current
        let lat = latitude ?? here.latitude
        let lon = longitude ?? here.longitude
        let now = Date()
        // Chi di recente non ha mandato lo spettro scivola in fondo, come se
        // fosse 5000 km piu' lontano: resta una riserva se gli altri sono pieni.
        func rank(_ r: KiwiReceiver) -> Double {
            r.distance(toLatitude: lat, longitude: lon) + (spectrumMemory.lacksSpectrum(r.id) ? 5000 : 0)
        }
        return receivers
            .filter { $0.freeSlots > 0 && (benched[$0.id].map { $0 < now } ?? true) }
            .sorted { rank($0) < rank($1) }
            .prefix(10)
            .map { $0 }
    }

    private func hfFailed(_ problem: LiveProblem, refused: Bool) {
        // Senza rete fallirebbero tutti in un attimo: si aspetta, e si torna sullo stesso ricevitore.
        if !Faults.shared.isOnline {
            state = .connecting
            let gen = generation
            Task { [weak self] in
                while !Faults.shared.isOnline {
                    try? await Task.sleep(for: .seconds(1))
                    guard let self, self.generation == gen else { return }
                }
                self?.connectHF(fresh: false)
            }
            return
        }
        // La voce trovata e' caduta con il suo ricevitore: se ne cerca un'altra.
        if hunt == .voice {
            findVoice(on: huntGround)
            return
        }
        // Un collegamento che ha retto si e' guadagnato un'altra ripresa: conta
        // solo per chi cade subito, che altrimenti riproverebbe all'infinito.
        if let onlineSince, Date().timeIntervalSince(onlineSince) > 30 { retried = false }
        // Caduto dopo aver funzionato: un secondo tentativo sullo stesso.
        if !refused, wasOnline, !retried {
            retried = true
            let gen = generation
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self, self.generation == gen else { return }
                self.connectHF(fresh: false)
            }
            return
        }
        if candidates.indices.contains(candidateIndex) {
            benched[candidates[candidateIndex].id] = Date().addingTimeInterval(refused ? 600 : 150)
        }
        candidateIndex += 1
        retried = false
        if candidates.indices.contains(candidateIndex) {
            connectHF(fresh: false)
        } else {
            disconnect()
            state = .refused(problem)
            if let band { Faults.shared.report(.liveFailed, "\(band) \(problem)") }
        }
    }

    // MARK: parlare sul POC

    /// Premuto il tasto: microfono acceso, voce nel canale finche' non si rilascia.
    /// `bySystem`: il passaggio l'ha aperto Push to Talk di Apple, e il
    /// microfono aspetta che iOS attivi la sessione audio.
    /// `fromWrist`: la voce la manda l'Apple Watch, il microfono qui resta spento.
    func startTalking(bySystem: Bool = false, fromWrist: Bool = false) {
        guard band == .poc, canTalk, !isTalking, let listener = mumble else {
            // Push to Talk ha gia' aperto il passaggio: si richiude, altrimenti
            // iOS resta "in trasmissione" senza voce.
            if bySystem { endSystemTransmission() }
            return
        }
        isTalking = true
        overBySystem = bySystem
        overFromWrist = fromWrist
        if fromWrist { wristMic.begin() }
        press += 1
        let mine = press
        Task { [weak self] in
            let granted = fromWrist ? true : await MumbleMic.requestAccess()
            guard let self, self.press == mine, self.isTalking else { return }
            guard granted else {
                self.micDenied = true
                self.stopTalking()
                return
            }
            self.micDenied = false
            guard let over = await listener.beginTalking() else {
                if self.press == mine { self.stopTalking() }
                return
            }
            // Rilasciato mentre il server apriva il passaggio: si chiude subito.
            guard self.press == mine, self.isTalking, self.mumble === listener else {
                await listener.endTalking(over: over)
                return
            }
            let bitRate = await listener.voiceBitRate()
            guard self.press == mine, self.isTalking, self.mumble === listener else {
                await listener.endTalking(over: over)
                return
            }
            let (feed, sink) = AsyncStream.makeStream(of: Data.self, bufferingPolicy: .bufferingNewest(fromWrist ? 250 : 50))
            self.micFeed = sink
            // Un solo consumatore, cosi' i pacchetti partono nell'ordine in cui arrivano.
            self.micPump = Task.detached(priority: .userInitiated) {
                for await opus in feed { await listener.send(opus, over: over) }
                await listener.endTalking(over: over)
            }
            self.player.setVolume(0)
            if self.room != nil {
                // Il custode avvisa con Push to Talk chi della stanza non e' collegato.
                Task { await listener.keeperTalk() }
            }
            self.micBitRate = bitRate
            if fromWrist {
                if !self.wristMic.open(bitRate: bitRate, { sink.yield($0) }) { self.stopTalking() }
            } else if bySystem, !self.systemSessionActive {
                self.micWaiting = true
            } else {
                self.openMic(systemSession: bySystem)
            }
        }
    }

    private var micBitRate = 32_000

    private func openMic(systemSession: Bool) {
        guard isTalking, let sink = micFeed else { return }
        micWaiting = false
        mic.onLost = { [weak self] error in
            Task { @MainActor [weak self] in self?.micLost(error) }
        }
        do {
            try mic.start(systemSession: systemSession, bitRate: micBitRate) { sink.yield($0) }
        } catch {
            micLost(error)
        }
    }

    private func micLost(_ error: Error) {
        Faults.shared.report(.micFailed, room == nil ? "poc" : "room", error)
        stopTalking()
    }

    /// iOS ha attivato la sessione audio di Push to Talk.
    func systemAudioActivated() {
        systemSessionActive = true
        if micWaiting { openMic(systemSession: true) }
    }

    func systemAudioDeactivated() {
        systemSessionActive = false
    }

    /// Fine del passaggio, da qualunque parte arrivi: tasto rilasciato, gesto
    /// annullato, app in background, server che toglie la parola.
    func stopTalking() {
        guard isTalking else { return }
        isTalking = false
        press += 1
        micWaiting = false
        if overFromWrist {
            overFromWrist = false
            wristMic.close()
        } else {
            mic.stop()
        }
        micFeed?.finish()
        micFeed = nil
        micPump = nil
        applyVolume()
        if overBySystem {
            overBySystem = false
            endSystemTransmission()
        }
    }

    private func applyVolume() {
        player.setVolume(isTalking || isHeardOnWrist ? 0 : volume)
    }

    // MARK: Apple Watch nelle stanze

    /// Tasto premuto sul Watch. Le regole si accettano sull'iPhone, e senza
    /// Pro in background la stanza e' ferma: in quei casi serve il telefono.
    func pressFromWrist() -> WristPress {
        guard room != nil, !isSuspended, MumbleManners.rulesAccepted else { return .needsPhone }
        guard state == .online, inRoom, canTalk, !isTalking else { return .notReady }
        startTalking(fromWrist: true)
        return .talking
    }

    /// Nella stanza, collegati, e non c'e' ancora nessun altro.
    var isAloneInRoom: Bool { room != nil && state == .online && inRoom && audience == 0 }

    enum WristPress { case talking, notReady, needsPhone }

    func wristVoice(_ samples: [Float]) {
        guard overFromWrist else { return }
        wristMic.feed(samples)
    }

    func releaseFromWrist() {
        if overFromWrist { stopTalking() }
    }

    /// Il gettone Push to Talk di questo telefono al custode della stanza.
    /// Falso se non si e' ancora nel canale della stanza.
    func registerPushToTalk(token: String, environment: String) async -> Bool {
        guard room != nil, inRoom, let listener = mumble else { return false }
        return await listener.keeperPushToTalk(token: token, environment: environment)
    }

    /// Chi parla adesso non si sente piu' su questo server.
    func muteTalker() {
        guard let listener = mumble else { return }
        Task { _ = await listener.blockTalker() }
        talker = nil
    }

    /// Silenzia chi parla, avvisa chi gestisce Talky, e il server non
    /// compare piu' fra i canali di chi l'ha segnalato.
    func reportCurrent(reason: String) {
        guard let channel = currentPOC else { return }
        muteTalker()
        onReport(channel.server.id, reason)
        MumbleManners.hide(server: channel.server.id)
        pocChannels.removeAll { $0.server == channel.server }
        pocIndex = nil
        disconnect()
        state = pocChannels.isEmpty ? .refused(.down) : .idle
    }

    // MARK: stanze private

    /// Da soli, e senza niente da rileggere, i messaggi non servono: prima viene l'invito.
    var showsNotes: Bool { room != nil && inRoom && !(isAloneInRoom && roomNotes.isEmpty) }

    /// Scrive a chi e' nella stanza. Falso se non e' partito, e il testo resta a chi scrive.
    func writeNote(_ raw: String) async -> Bool {
        let text = RoomNote.tidy(raw)
        guard !text.isEmpty, let mine = room, MumbleManners.rulesAccepted, let listener = mumble,
              await listener.write(text) else { return false }
        if room == mine { keep(RoomNote(sender: username, text: text, mine: true)) }
        return true
    }

    private func keep(_ note: RoomNote) {
        roomNotes = (roomNotes + [note]).suffix(RoomNote.kept)
        if !note.mine, !isReadingNotes { unreadNotes += 1 }
    }

    /// Chi ha scritto quel messaggio non si legge e non si sente piu'.
    func muteSender(of note: RoomNote) {
        guard room != nil, !note.mine else { return }
        MumbleManners.block(note.sender, on: TalkyRoom.server.id)
        roomNotes.removeAll { !$0.mine && $0.sender == note.sender }
        unreadNotes = min(unreadNotes, roomNotes.filter { !$0.mine }.count)
        if talker == note.sender { muteTalker() }
    }

    private static let lastRoomKey = "mumble_last_room"

    /// L'ultima stanza aperta o in cui si e' entrati, per rientrarci.
    var lastRoom: TalkyRoom? { defaults.string(forKey: Self.lastRoomKey).flatMap(TalkyRoom.init(code:)) }

    /// Apre una stanza nuova. Aprirla e' di Talky Pro; entrarci con un invito no.
    func createRoom() {
        guard proGate() else {
            proPrompt = .room
            return
        }
        joinRoom(TalkyRoom.make())
    }

    func joinRoom(_ r: TalkyRoom) {
        guard roomsOpen else { return }
        stopScan()
        scoutTask?.cancel()
        scoutTask = nil
        isScouting = false
        room = r
        roomRetries = 0
        defaults.set(r.code, forKey: Self.lastRoomKey)
        isSuspended = false
        if band == .poc {
            retried = false
            connectPOC()
        } else {
            start(.poc)
        }
    }

    /// Nella stanza ma senza collegamento, finiti i tentativi: si rientra da soli appena serve.
    func rejoinRoom() {
        guard let room, band == .poc else { return }
        switch state {
        case .refused(.down), .dropped, .idle: joinRoom(room)
        default: break
        }
    }

    /// Fuori dalla stanza, di nuovo sui canali pubblici.
    func leaveRoom() {
        guard room != nil else { return }
        room = nil
        guard band == .poc else { return }
        disconnect()
        // Fuori dalla stanza i canali pubblici contano i minuti gratis.
        refreshFreeTime()
        if isOutOfFreeTime {
            state = .idle
            proPrompt = .freeTime
            return
        }
        resumePOC()
    }

    // MARK: POC

    /// Riprende il POC pubblico: sul server gia' scelto, se c'e'; altrimenti
    /// resta in attesa di una scelta, e la lista si legge solo se e' vuota.
    private func resumePOC() {
        if room != nil || currentPOC != nil {
            connectPOC()
        } else if pocChannels.isEmpty {
            scoutPOC()
        } else {
            state = .idle
        }
    }

    /// Cerca i server pubblici con persone collegate, con il ping UDP senza
    /// connessione (MumblePing). Qui non si entra in nessun server: ci si
    /// collega solo a quello che sceglie chi usa Talky.
    private func scoutPOC() {
        scoutTask?.cancel()
        isScouting = true
        if mumble == nil { state = .connecting }
        scoutTask = Task { [weak self] in
            var servers = MumbleDirectory.cached()
            if let fresh = try? await MumbleDirectory.fetch() { servers = fresh }
            let hidden = MumbleManners.hiddenServers.union(MumbleManners.closedServers)
            let ordered = Self.order(servers.filter { !hidden.contains($0.id) })
            var found: [MumbleLiveChannel] = []
            var offset = 0
            let batch = 12, maxServers = 96, enough = 20
            while offset < min(ordered.count, maxServers), found.count < enough, !Task.isCancelled {
                let slice = Array(ordered[offset ..< min(offset + batch, ordered.count)])
                offset += batch
                let live = await withTaskGroup(of: MumbleLiveChannel?.self) { group in
                    for server in slice {
                        group.addTask {
                            guard let users = await MumblePing.users(on: server), users > 0 else { return nil }
                            return MumbleLiveChannel(server: server, channel: "", users: users)
                        }
                    }
                    var all: [MumbleLiveChannel] = []
                    for await one in group {
                        if let one { all.append(one) }
                    }
                    return all
                }
                guard !Task.isCancelled, let self else { return }
                found += live
                self.publishScouted(found)
            }
            guard !Task.isCancelled, let self else { return }
            self.isScouting = false
            self.scoutedAt = Date()
            // Nessun collegamento da qui: si aspetta la scelta.
            if self.band == .poc, self.room == nil, self.mumble == nil, self.currentPOC == nil {
                self.state = self.pocChannels.isEmpty ? .refused(.down) : .idle
            }
        }
    }

    /// Il server scelto resta scelto anche se il ping non lo ritrova.
    private func publishScouted(_ found: [MumbleLiveChannel]) {
        let current = currentPOC
        // Riletto a ogni giro: un server segnalato mentre si cerca non deve tornare.
        let gone = badServers.union(MumbleManners.hiddenServers)
        var list = found.filter { !gone.contains($0.server.id) }.sorted { $0.users > $1.users }
        if let current, !list.contains(where: { $0.server == current.server }) { list.append(current) }
        pocChannels = list
        pocIndex = current.flatMap { c in list.firstIndex { $0.server == c.server } }
    }

    /// Prima i server che parlano di radio, poi quelli del paese di chi
    /// ascolta, poi gli altri in ordine sparso.
    nonisolated private static func order(_ servers: [MumbleServer]) -> [MumbleServer] {
        let radio = /(?i)radio|link|ham|ptt|walkie|qso|repeater|funk|cb|dmr|allstar|echolink/
        let country = Locale.current.region?.identifier ?? ""
        func score(_ s: MumbleServer) -> Int {
            (s.name.contains(radio) ? 2 : 0) + (s.countryCode == country ? 1 : 0)
        }
        return servers.shuffled().sorted { score($0) > score($1) }
    }

    private func connectPOC() {
        disconnect()
        guard band == .poc, !isSuspended, let target = room?.target ?? currentPOC else { return }
        sourceName = target.server.name
        sourcePlace = target.server.country
        channelName = room?.display ?? target.channel
        // Quante persone ci sono nel canale lo dice il server, una volta dentro.
        audience = nil
        wasOnline = false
        onlineSince = nil
        let listener = MumbleListener(target: target, username: username, room: room)
        mumble = listener
        attach(audio: listener.audio, events: listener.events)
        Task { await listener.connect() }
    }

    private func pocFailed(_ problem: LiveProblem, refused: Bool) {
        // Un collegamento che ha retto si e' guadagnato un'altra ripresa: conta
        // solo per chi cade subito, che altrimenti riproverebbe all'infinito.
        if let onlineSince, Date().timeIntervalSince(onlineSince) > 30 {
            retried = false
            roomRetries = 0
        }
        if room != nil {
            // La stanza non si sostituisce con un canale pubblico: si riprova,
            // poi si dice che il server non risponde.
            let insist = wasInRoom && problem != .refused
            if !refused, let pause = RoomRetry.pause(after: roomRetries, insist: insist) {
                roomRetries += 1
                disconnect()
                state = .connecting
                let gen = generation
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(pause))
                    guard let self, self.generation == gen else { return }
                    self.connectPOC()
                }
                return
            }
            roomRetries = 0
            disconnect()
            state = .refused(.down)
            Faults.shared.report(.roomFailed, "\(problem)")
            return
        }
        if !refused, wasOnline, !retried {
            retried = true
            let gen = generation
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(2))
                guard let self, self.generation == gen else { return }
                self.connectPOC()
            }
            return
        }
        retried = false
        // Server non raggiungibile: si toglie dalla lista e ci si ferma. Su un
        // altro si va solo se lo sceglie chi usa Talky.
        guard let bad = currentPOC else { return }
        badServers.insert(bad.server.id)
        if problem == .needsCertificate {
            // Ha detto no per regola sua: non e' un guasto, e non si ripropone.
            MumbleManners.rememberClosed(server: bad.server.id)
        } else {
            Faults.shared.report(.liveFailed, "poc \(problem)")
        }
        pocChannels.removeAll { $0.server == bad.server }
        pocIndex = nil
        disconnect()
        state = refused ? .refused(problem) : .dropped(problem)
    }

    // MARK: flussi

    private func attach(audio: AsyncStream<PCMChunk>, events: AsyncStream<LiveEvent>) {
        generation += 1
        let gen = generation
        let player = player
        let bands = soundBands
        let toWrist = room == nil ? nil : roomVoice
        bands.reset()
        state = .connecting
        talker = nil
        level = 0
        signalDBm = nil
        pumps.append(Task.detached(priority: .userInitiated) { [weak self] in
            var watch = SilenceWatch()
            for await chunk in audio {
                player.play(chunk)
                toWrist?(chunk)
                bands.ingest(chunk.samples, rate: chunk.sampleRate)
                if watch.isOver(after: chunk) { await self?.voiceEnded(gen) }
            }
        })
        pumps.append(Task { [weak self] in
            for await event in events {
                guard let self, self.generation == gen else { return }
                self.handle(event)
            }
        })
    }

    private func handle(_ event: LiveEvent) {
        switch event {
        case .link(let s):
            switch s {
            case .online:
                wasOnline = true
                onlineSince = Date()
                state = .online
                startListeningClock()
            case .refused(let p):
                band == .poc ? pocFailed(p, refused: true) : hfFailed(p, refused: true)
            case .dropped(let p):
                band == .poc ? pocFailed(p, refused: false) : hfFailed(p, refused: false)
            case .idle, .connecting:
                break
            }
        case .talker(let name):
            talker = name
            if name != nil { lastVoice = Date() }
        case .audience(let n):
            audience = n
        case .channel(let name):
            channelName = room?.display ?? name
        case .signal(let dBm):
            let now = Date()
            guard now.timeIntervalSince(lastSignalPush) > 0.25 else { return }
            lastSignalPush = now
            signalDBm = dBm
        case .squelch(let open):
            squelchOpen = open
        case .level(let v):
            let now = Date()
            if v > 0.02 { lastVoice = now }
            guard now.timeIntervalSince(lastLevelPush) > 0.1 || (v == 0 && level != 0) else { return }
            lastLevelPush = now
            level = v
        case .sweep(let sweep):
            panorama.add(sweep, dialHz: tuning.hz, passband: KiwiFrame.passband(tuning))
        case .spectrum(let ok):
            spectrumArrived(ok)
        case .mayTalk(let ok):
            canTalk = ok
            if !ok, isTalking { stopTalking() }
        case .inRoom(let ok):
            inRoom = ok
            if ok { wasInRoom = true }
        case .note(let sender, let text):
            keep(RoomNote(sender: sender, text: text, mine: false))
        }
    }

    /// Lo spettro e' parte di quello che si promette su HF e CB: se il
    /// ricevitore non lo manda si prova il successivo, fino a tre volte.
    private func spectrumArrived(_ ok: Bool) {
        guard candidates.indices.contains(candidateIndex) else { return }
        let receiver = candidates[candidateIndex]
        spectrumMemory.note(receiver.id, sends: ok)
        if ok {
            spectrumSearching = false
            spectrumMissing = false
            hasWaterfall = true
            return
        }
        if spectrumHops < 3, candidates.indices.contains(candidateIndex + 1), !isOutOfFreeTime {
            spectrumHops += 1
            spectrumSearching = true
            candidateIndex += 1
            connectHF(fresh: false)
        } else {
            spectrumSearching = false
            spectrumMissing = true
        }
    }

    private func disconnect() {
        if isTalking { stopTalking() }
        huntTask?.cancel()
        huntTask = nil
        canTalk = false
        inRoom = false
        listenTask?.cancel()
        listenTask = nil
        generation += 1
        pumps.forEach { $0.cancel() }
        pumps = []
        if let kiwi { Task { await kiwi.disconnect() } }
        if let mumble { Task { await mumble.disconnect() } }
        kiwi = nil
        mumble = nil
        player.flush()
        talker = nil
        level = 0
        signalDBm = nil
        squelchOpen = false
    }
}

/// Quali ricevitori hanno mandato lo spettro e quali no, ricordato fra un
/// avvio e l'altro: la volta dopo si va dritti su uno che lo manda. Un "no"
/// vale sei ore, perche' dipende da quanti ascoltano in quel momento.
@available(iOS 16.0, macOS 13.0, *)
nonisolated final class SpectrumMemory: @unchecked Sendable {
    private let key = "live_spectrum_missing"
    private let defaults = UserDefaults.standard

    func lacksSpectrum(_ id: String) -> Bool {
        guard let when = (defaults.dictionary(forKey: key) as? [String: Double])?[id] else { return false }
        return Date().timeIntervalSince1970 - when < 6 * 3600
    }

    func note(_ id: String, sends: Bool) {
        var map = (defaults.dictionary(forKey: key) as? [String: Double]) ?? [:]
        let now = Date().timeIntervalSince1970
        map = map.filter { now - $0.value < 6 * 3600 }
        map[id] = sends ? nil : now
        defaults.set(map, forKey: key)
    }
}

