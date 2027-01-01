//creato da Andrea Piani - 12/11/26 - https://www.andreapiani.com - PhoneLink.swift
//  TalkyWatch
//
//  L'altro capo di WristLink: dall'iPhone arrivano stazioni, preferite,
//  Talky Pro e stato del walkie; verso l'iPhone va il PTT. Il contesto
//  ricevuto lo conserva watchOS, quindi al riavvio le stazioni ci sono gia'
//  anche con l'iPhone lontano.

import AVFAudio
import Combine
import Foundation
import OSLog
import WatchConnectivity

final class PhoneLink: NSObject, ObservableObject {
    static let shared = PhoneLink()
    private let log = os.Logger(subsystem: "com.Andrea-Piani.WalkieTalkie.watchkitapp", category: "phone")

    @Published private(set) var stations: [WristStation] = []
    @Published private(set) var favorites: [WristStation] = []
    @Published private(set) var phonePro = false
    @Published private(set) var peers = 0
    @Published private(set) var channel = ""
    /// La stanza privata aperta sull'iPhone, vuota se non c'e'.
    @Published private(set) var room = ""
    @Published private(set) var roomsOpen = true
    @Published private(set) var roomPeers = 0
    @Published private(set) var talker = ""

    private let talk = WristTalk()
    private var turn: UInt8 = 0
    /// La pagina del walkie e' davanti: la voce della stanza si vuole qui.
    private var isListening = false
    /// La radio del Watch lascia l'audio alla stanza.
    var onRoomAudio: () -> Void = {}

    /// Il passaggio in corso non arriva piu' alla stanza: il tasto non deve dire "in onda".
    let turnLost = PassthroughSubject<Void, Never>()
    private var lostPackets = 0

    enum Push: Equatable {
        case sent(peers: Int)
        case phoneAway
    }

    enum RoomPush {
        case onAir, connecting, openPhone, phoneAway, micDenied
        /// Il permesso e' appena stato chiesto: il tasto va premuto di nuovo.
        case askedMic
    }

    func start() {
        #if DEBUG
        if ShotMode.on {
            stations = ShotMode.stations
            favorites = Array(stations.prefix(3))
            phonePro = true
            peers = 2
            if ShotMode.room {
                room = "K7P2-QX9A"
                roomPeers = 3
            }
            return
        }
        #endif
        guard WCSession.isSupported(), WCSession.default.delegate == nil else { return }
        WCSession.default.delegate = self
        // Va in coda: arriva anche se in quel momento l'iPhone e' lontano.
        Faults.shared.deliver { fault, detail, code in
            WCSession.default.transferUserInfo([WristKey.fault: fault.rawValue, WristKey.faultDetail: detail, WristKey.faultCode: code])
        }
        #if DEBUG && targetEnvironment(simulator)
        SimulatedLink.startIfAsked()
        #endif
        WCSession.default.activate()
    }

    /// Premuto (true) o lasciato (false) il tasto PTT del Watch.
    func ptt(_ down: Bool) async -> Push {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return .phoneAway }
        let result: Push = await withCheckedContinuation { cont in
            session.sendMessage([WristKey.ptt: down], replyHandler: { reply in
                cont.resume(returning: .sent(peers: reply[WristKey.peers] as? Int ?? 0))
            }, errorHandler: { _ in
                cont.resume(returning: .phoneAway)
            })
        }
        log.notice("PTT \(down ? "premuto" : "lasciato"): \(String(describing: result))")
        // La risposta si e' persa, ma la pressione puo' essere arrivata: l'iPhone non resti in trasmissione.
        if down, result == .phoneAway {
            session.sendMessage([WristKey.ptt: false], replyHandler: { _ in }, errorHandler: nil)
        }
        return result
    }

    // MARK: stanza privata

    /// Il microfono parte subito, prima della risposta: la prima sillaba non si perde.
    func pressRoom() async -> RoomPush {
        switch AVAudioApplication.shared.recordPermission {
        case .undetermined:
            return await AVAudioApplication.requestRecordPermission() ? .askedMic : .micDenied
        case .denied: return .micDenied
        default: break
        }
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return .phoneAway }
        onRoomAudio()
        turn &+= 1
        let mine = turn
        lostPackets = 0
        async let answer = ask(WristPacket(.press, turn: mine))
        let started = talk.startMic { voice in
            WCSession.default.sendMessageData(WristPacket(.voice, turn: mine, voice: voice).data, replyHandler: nil) { error in
                Task { @MainActor in PhoneLink.shared.lostPacket(of: mine, error) }
            }
        }
        let reply = await answer
        guard started else {
            _ = await ask(WristPacket(.release, turn: mine))
            return .micDenied
        }
        guard reply == .onAir else {
            if turn == mine { talk.stopMic() }
            log.notice("stanza: passaggio rifiutato, \(String(describing: reply))")
            return switch reply {
            case .connecting: .connecting
            case .openPhone: .openPhone
            default: .phoneAway
            }
        }
        return .onAir
    }

    func releaseRoom() {
        talk.stopMic()
        send(WristPacket(.release, turn: turn))
    }

    /// Un pacchetto perso non si sente, tre vogliono dire che l'iPhone non riceve piu'.
    private func lostPacket(of over: UInt8, _ error: Error) {
        guard over == turn else { return }
        lostPackets += 1
        guard lostPackets == 3 else { return }
        Faults.shared.report(.voiceNotSent, "room", error)
        turnLost.send()
    }

    func listen(_ on: Bool) {
        isListening = on
        if !on {
            talk.stop()
            talker = ""
        }
        send(WristPacket(on ? .listening : .notListening))
    }

    private func send(_ packet: WristPacket) {
        let session = WCSession.default
        guard session.activationState == .activated, session.isReachable else { return }
        session.sendMessageData(packet.data, replyHandler: nil, errorHandler: nil)
    }

    private func ask(_ packet: WristPacket) async -> WristAnswer? {
        await withCheckedContinuation { cont in
            WCSession.default.sendMessageData(packet.data, replyHandler: { cont.resume(returning: WristAnswer($0)) },
                                              errorHandler: { _ in cont.resume(returning: nil) })
        }
    }

    private func apply(_ context: [String: Any]) {
        if let data = context[WristKey.catalog] as? Data {
            do {
                stations = try JSONDecoder().decode([WristStation].self, from: data)
            } catch {
                Faults.shared.report(.watchLinkFailed, "catalog", error)
            }
        }
        let ids = context[WristKey.favorites] as? [Int] ?? []
        favorites = ids.compactMap { id in stations.first { $0.id == id } }
        phonePro = context[WristKey.pro] as? Bool ?? false
        peers = context[WristKey.peers] as? Int ?? 0
        channel = context[WristKey.channel] as? String ?? ""
        let before = room
        room = context[WristKey.room] as? String ?? ""
        roomPeers = context[WristKey.roomPeers] as? Int ?? 0
        roomsOpen = context[WristKey.roomsOpen] as? Bool ?? true
        // Stanza aperta con la pagina gia' davanti: l'iPhone non sa ancora
        // che la voce si vuole qui.
        if room != before, !room.isEmpty, isListening { listen(true) }
        log.notice("dall'iPhone \(self.stations.count) stazioni, \(self.favorites.count) preferite, \(self.peers) collegati")
    }
}

extension PhoneLink: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        let saved = session.receivedApplicationContext
        Task { @MainActor in self.apply(saved) }
    }

    nonisolated func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) {
        Task { @MainActor in self.apply(context) }
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in if self.isListening { self.listen(true) } }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        if let over = message[WristKey.turnOver] as? Int {
            Task { @MainActor in if over == Int(self.turn) { self.turnLost.send() } }
        }
        guard let name = message[WristKey.talker] as? String else { return }
        Task { @MainActor in self.talker = name }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData data: Data) {
        guard let packet = WristPacket(data), packet.kind == .voice else { return }
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard self.isListening else { return }
                self.onRoomAudio()
                self.talk.play(packet.voice)
            }
        }
    }
}
