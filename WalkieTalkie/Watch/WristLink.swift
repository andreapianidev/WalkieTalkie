//creato da Andrea Piani - 12/11/26 - https://www.andreapiani.com - WristLink.swift
//  Talky
//
//  Il filo fra Talky sull'iPhone e Talky sull'Apple Watch (issue #11).
//  Al Watch va quello che da solo non sa: le stazioni con i loro stream, le
//  preferite, Talky Pro e lo stato del walkie. Dal Watch arriva il PTT:
//  tenuto premuto sul polso, l'iPhone trasmette con il suo microfono.
//  Nelle stanze private invece si parla e si sente dal Watch: la voce passa
//  da qui nei due sensi (WristVoice) e l'iPhone puo' restare in tasca.

import Combine
import Foundation
import OSLog
import WatchConnectivity

final class WristLink: NSObject {
    static let shared = WristLink()

    /// Il Watch chiede di trasmettere (`object` true) o di smettere (false).
    /// La raccoglie ContentView, che ha il walkie e i suoi controlli.
    static let pttRequest = Notification.Name("talky.wrist.ptt")

    private let log = os.Logger(subsystem: "com.Andrea-Piani.WalkieTalkie", category: "wrist")
    private var bag: Set<AnyCancellable> = []
    private var peers = 0
    private var channel = ""
    private var room = ""
    private var roomPeers = 0
    /// Il passaggio aperto dal Watch, e quando e' arrivata l'ultima voce.
    private var turn: UInt8?
    private var heardAt = Date.distantPast
    /// Il Watch tiene premuto il PTT del walkie: se si allontana, il rilascio non arriva.
    private var holdsPTT = false
    private var watchdog: Task<Void, Never>?
    private var filler = WristFiller()
    private let feed = WristFeed()
    /// L'ultimo contesto mandato: all'avvio push() arriva da piu' parti
    /// (attivazione, stato del Watch, walkie, preferite, Pro) e senza questo
    /// si rimandavano 19 KB uguali cinque volte in due secondi.
    private var sent: Snapshot?

    private struct Snapshot: Equatable {
        let catalog: Data
        let favorites: [Int]
        let pro: Bool
        let peers: Int
        let channel: String
        let room: String
        let roomPeers: Int
        let roomsOpen: Bool
    }

    private var session: WCSession? { WCSession.isSupported() ? WCSession.default : nil }

    var hasTalkyOnWatch: Bool { session.map { $0.activationState == .activated && $0.isPaired && $0.isWatchAppInstalled } ?? false }

    func start() {
        guard let session, session.delegate == nil else { return }
        session.delegate = self
        #if DEBUG && targetEnvironment(simulator)
        SimulatedLink.startIfAsked()
        #endif
        session.activate()
        // receive(on:) perche' @Published avvisa prima di cambiare il valore.
        RadioManager.shared.$favoriteStationIds.dropFirst().receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.push() }.store(in: &bag)
        IAPManager.shared.$isProUser.dropFirst().removeDuplicates().receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.push() }.store(in: &bag)
        HomeShop.shared.$roomsOpen.dropFirst().receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.push() }.store(in: &bag)
        if #available(iOS 16.0, *) { followRoom() }
    }

    // MARK: stanza privata

    @available(iOS 16.0, *)
    private func followRoom() {
        let live = LiveRadio.shared
        live.roomVoice = { [feed] chunk in feed.add(chunk) }
        feed.onLost = {
            DispatchQueue.main.async { MainActor.assumeIsolated { WristLink.shared.wristListens(false) } }
        }
        live.$room.combineLatest(live.$audience)
            .receive(on: RunLoop.main)
            .sink { [weak self] room, audience in
                guard let self else { return }
                self.room = room?.display ?? ""
                self.roomPeers = room == nil ? 0 : audience ?? 0
                if room == nil { self.wristListens(false) }
                self.push()
            }
            .store(in: &bag)
        // Caduta la stanza o finito il tempo di parola: chi tiene premuto sul polso deve saperlo.
        live.$isTalking.dropFirst().removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, let over = self.turn, !LiveRadio.shared.isTalking else { return }
                self.endTurn()
                self.session?.sendMessage([WristKey.turnOver: Int(over)], replyHandler: nil, errorHandler: nil)
            }
            .store(in: &bag)
        live.$talker.removeDuplicates()
            .receive(on: RunLoop.main)
            .sink { [weak self] name in
                guard let self, self.feed.isOn else { return }
                self.session?.sendMessage([WristKey.talker: name ?? ""], replyHandler: nil, errorHandler: nil)
            }
            .store(in: &bag)
    }

    /// Con la pagina del walkie aperta sul polso la voce suona li' e non anche
    /// dall'iPhone; appena il Watch si spegne torna sul telefono.
    @available(iOS 16.0, *)
    private func wristListens(_ on: Bool) {
        let now = on && LiveRadio.shared.room != nil
        feed.isOn = now
        LiveRadio.shared.isHeardOnWrist = now
    }

    @available(iOS 16.0, *)
    private func received(_ packet: WristPacket) -> Data {
        let live = LiveRadio.shared
        switch packet.kind {
        case .listening, .notListening:
            wristListens(packet.kind == .listening)
        case .press:
            switch live.pressFromWrist() {
            case .needsPhone: return WristAnswer.openPhone.data
            case .notReady: return WristAnswer.connecting.data
            case .talking: break
            }
            log.notice("stanza: passaggio dal Watch")
            turn = packet.turn
            filler = WristFiller()
            heardAt = Date()
            guardTurn()
            return WristAnswer.onAir.data
        case .voice:
            guard packet.turn == turn else { break }
            heardAt = Date()
            live.wristVoice(filler.fill(WristVoice.unpack(packet.voice)))
        case .release:
            guard packet.turn == turn else { break }
            endTurn()
        }
        return Data()
    }

    @available(iOS 16.0, *)
    private func endTurn() {
        turn = nil
        watchdog?.cancel()
        watchdog = nil
        LiveRadio.shared.releaseFromWrist()
    }

    /// Il Watch si e' allontanato a meta' passaggio: il rilascio non arrivera'
    /// mai, e la stanza non deve restare occupata.
    @available(iOS 16.0, *)
    private func guardTurn() {
        watchdog?.cancel()
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled else { return }
                if Date().timeIntervalSince(self.heardAt) > 2 { return self.endTurn() }
            }
        }
    }

    /// Dal walkie: quanti sono collegati e su che canale.
    func walkie(peers: Int, channel: String) {
        guard peers != self.peers || channel != self.channel else { return }
        self.peers = peers
        self.channel = channel
        push()
    }

    /// Il contesto sostituisce il precedente: al Watch arriva sempre l'ultimo,
    /// anche se in quel momento e' spento.
    private func push() {
        guard let session, session.activationState == .activated,
              session.isPaired, session.isWatchAppInstalled else {
            log.notice("Watch non pronto: attiva \(self.session?.activationState == .activated), accoppiato \(self.session?.isPaired == true), Talky sul Watch \(self.session?.isWatchAppInstalled == true)")
            return
        }
        let radio = RadioManager.shared
        let stations = radio.radioStations.map {
            WristStation(id: $0.id, name: $0.name, flag: $0.flagEmoji, place: $0.countryName,
                         dial: $0.displayLabel, url: $0.streamURL, isPro: $0.isPro)
        }
        // Chiavi in ordine: senza, le stesse stazioni danno ogni volta byte
        // diversi e ripartivano tutte a ogni passaggio, insieme alla voce.
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        guard let catalog = try? encoder.encode(stations) else { return }
        let favorites = radio.radioStations.map(\.id).filter { radio.favoriteStationIds.contains($0) }
        let now = Snapshot(catalog: catalog, favorites: favorites, pro: IAPManager.shared.isProUser,
                           peers: peers, channel: channel, room: room, roomPeers: roomPeers, roomsOpen: HomeShop.shared.roomsOpen)
        guard now != sent else { return }
        do {
            try session.updateApplicationContext([
                WristKey.catalog: now.catalog,
                WristKey.favorites: now.favorites,
                WristKey.pro: now.pro,
                WristKey.peers: now.peers,
                WristKey.channel: now.channel,
                WristKey.room: now.room,
                WristKey.roomPeers: now.roomPeers,
                WristKey.roomsOpen: now.roomsOpen,
            ])
            sent = now
            log.notice("al Watch \(stations.count) stazioni, \(favorites.count) preferite, \(now.peers) collegati, \(now.roomPeers) nella stanza, \(catalog.count) byte")
        } catch {
            Faults.shared.report(.watchLinkFailed, "context", error)
        }
    }
}

extension WristLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.push() }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    /// Cambio di Watch: si riattiva per quello nuovo.
    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any],
                             replyHandler: @escaping ([String: Any]) -> Void) {
        guard let down = message[WristKey.ptt] as? Bool else {
            replyHandler([:])
            return
        }
        Task { @MainActor in
            self.log.notice("PTT dal Watch: \(down ? "premuto" : "lasciato")")
            self.holdsPTT = down
            NotificationCenter.default.post(name: Self.pttRequest, object: down)
            replyHandler([WristKey.peers: self.peers])
        }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard !session.isReachable else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                if self.holdsPTT {
                    self.holdsPTT = false
                    NotificationCenter.default.post(name: Self.pttRequest, object: false)
                }
                if #available(iOS 16.0, *) { self.wristListens(false) }
            }
        }
    }

    /// I guasti del Watch, gia' filtrati li': qui si passano soltanto a Firebase.
    nonisolated func session(_ session: WCSession, didReceiveUserInfo info: [String: Any]) {
        guard let fault = (info[WristKey.fault] as? String).flatMap(Fault.init) else { return }
        fault.record(detail: "watch " + (info[WristKey.faultDetail] as? String ?? ""), code: info[WristKey.faultCode] as? Int ?? 0)
    }

    // La coda principale tiene i pacchetti nell'ordine in cui arrivano, cosa
    // che un Task per pacchetto non garantisce.
    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) {
        guard #available(iOS 16.0, *), let packet = WristPacket(data) else { return }
        DispatchQueue.main.async { MainActor.assumeIsolated { _ = self.received(packet) } }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data,
                             replyHandler: @escaping (Data) -> Void) {
        guard #available(iOS 16.0, *), let packet = WristPacket(data) else { return replyHandler(Data()) }
        nonisolated(unsafe) let reply = replyHandler
        DispatchQueue.main.async { MainActor.assumeIsolated { reply(self.received(packet)) } }
    }
}

/// La voce della stanza verso il Watch, a pacchetti da 120 ms.
nonisolated private final class WristFeed: @unchecked Sendable {
    private let queue = DispatchQueue(label: "talky wrist feed", qos: .userInitiated)
    private var thinner = WristThinner()
    private var pending: [Float] = []
    private var arrivals = 0
    private var on = false
    /// Il Watch non riceve piu': la voce deve tornare sull'iPhone.
    var onLost: @Sendable () -> Void = {}

    var isOn: Bool {
        get { queue.sync { on } }
        set {
            queue.sync {
                guard on != newValue else { return }
                on = newValue
                pending = []
                thinner = WristThinner()
            }
        }
    }

    /// Voce Mumble, mono a 48 kHz.
    func add(_ chunk: PCMChunk) {
        queue.async { [self] in
            guard on else { return }
            pending += thinner.thin(chunk.samples)
            while pending.count >= WristVoice.packetFrames { send(WristVoice.packetFrames) }
            // La coda del passaggio: senza altro audio parte anche se e' corta.
            arrivals += 1
            let mine = arrivals
            queue.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                guard let self, on, arrivals == mine, !pending.isEmpty else { return }
                send(pending.count)
            }
        }
    }

    private func send(_ count: Int) {
        let packet = WristPacket(.voice, voice: WristVoice.pack(pending.prefix(count)))
        pending.removeFirst(count)
        let lost = onLost
        WCSession.default.sendMessageData(packet.data, replyHandler: nil) { _ in lost() }
    }
}
