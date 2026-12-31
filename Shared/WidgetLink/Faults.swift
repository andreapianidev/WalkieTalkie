//creato da Andrea Piani - 31/12/26 - https://www.andreapiani.com - Faults.swift
//  Talky (iOS, Mac e Watch)
//
//  I guasti che non chiudono l'app: la radio che non parte, la voce che non
//  parte o non si sente, il microfono muto. Il nome dice quale, il dettaglio
//  dove. Mai nomi di persone, di telefoni o di stanze.

import Foundation
import Network

nonisolated enum Fault: String, CaseIterable, Sendable {
    /// La stazione ha risposto con un errore, o non risponde affatto.
    case radioFailed = "fault_radio_failed"
    /// Nessun errore, ma dopo `Faults.patience` non si sente ancora niente.
    case radioSilent = "fault_radio_silent"
    /// Suonava e si e' interrotta.
    case radioStopped = "fault_radio_stopped"
    case micFailed = "fault_mic_failed"
    /// Tasto tenuto premuto, microfono aperto, nessun suono registrato.
    case micSilent = "fault_mic_silent"
    case voiceNotSent = "fault_voice_not_sent"
    /// Partita senza errori, ma l'altro telefono non ha risposto di averla ricevuta.
    case voiceUnconfirmed = "fault_voice_unconfirmed"
    case voiceNotPlayed = "fault_voice_not_played"
    /// Un telefono vicino visto e mai collegato, finiti i tentativi.
    case linkGaveUp = "fault_link_gave_up"
    /// Talky non riesce a farsi vedere o a cercare gli altri.
    case searchFailed = "fault_search_failed"
    /// Una propria trasmissione da riascoltare che non si e' salvata.
    case recordingFailed = "fault_recording_failed"
    case liveFailed = "fault_live_failed"
    case roomFailed = "fault_room_failed"
    /// Il Watch non riceve piu' stazioni e preferite dall'iPhone.
    case watchLinkFailed = "fault_watch_link"
    case storeEmpty = "fault_store_empty"
    case purchaseFailed = "fault_purchase_failed"

    /// Senza rete questi falliscono per forza: non e' un guasto di Talky.
    var needsInternet: Bool {
        switch self {
        case .radioFailed, .radioSilent, .radioStopped, .liveFailed, .roomFailed, .storeEmpty, .purchaseFailed: return true
        case .micFailed, .micSilent, .voiceNotSent, .voiceUnconfirmed, .voiceNotPlayed, .linkGaveUp, .searchFailed, .watchLinkFailed, .recordingFailed: return false
        }
    }
}

nonisolated final class Faults: @unchecked Sendable {
    static let shared = Faults(network: NWPathMonitor())

    typealias Send = @Sendable (_ fault: Fault, _ detail: String, _ code: Int) -> Void

    /// Quanto si lascia a una radio per farsi sentire.
    static let patience: TimeInterval = 20
    /// Lo stesso guasto si racconta una volta ogni tanto: chi riprova dieci volte non vale dieci.
    static let quiet: TimeInterval = 600
    static let perLaunch = 30

    private let lock = NSLock()
    private let network: NWPathMonitor?
    private var online = true
    private var last: [String: Date] = [:]
    private var sent = 0
    private var send: Send?

    init(network: NWPathMonitor? = nil) {
        self.network = network
        network?.pathUpdateHandler = { [weak self] path in self?.set(online: path.status == .satisfied) }
        network?.start(queue: DispatchQueue(label: "talky.faults"))
    }

    /// Dove finiscono: Firebase su iPhone e Mac. Il Watch li passa all'iPhone.
    func deliver(to send: @escaping Send) { lock.withLock { self.send = send } }

    var isOnline: Bool { lock.withLock { online } }

    func set(online: Bool) { lock.withLock { self.online = online } }

    func report(_ fault: Fault, _ detail: String, _ error: Error? = nil, now: Date = Date()) {
        if let error, Self.isExpected(error) { return }
        let code = error.map(Self.root)
        let text = code.map { "\(detail) \($0.domain) \($0.code)" } ?? detail
        let key = fault.rawValue + text
        let out: Send? = lock.withLock {
            if fault.needsInternet, !online { return nil }
            if let before = last[key], now.timeIntervalSince(before) < Self.quiet { return nil }
            guard sent < Self.perLaunch, let send else { return nil }
            last[key] = now
            sent += 1
            return send
        }
        out?(fault, text, code?.code ?? 0)
    }

    /// La causa vera: AVFoundation avvolge l'errore di rete nel suo.
    static func root(_ error: Error) -> NSError {
        var error = error as NSError
        while let inner = error.userInfo[NSUnderlyingErrorKey] as? NSError { error = inner }
        return error
    }

    /// Telefono senza rete, telefonata in corso, acquisto annullato: Talky non c'entra.
    static func isExpected(_ error: Error) -> Bool {
        let cause = root(error)
        switch cause.domain {
        case NSURLErrorDomain:
            return [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost, NSURLErrorDataNotAllowed,
                    NSURLErrorInternationalRoamingOff, NSURLErrorCallIsActive, NSURLErrorCancelled].contains(cause.code)
        case NSOSStatusErrorDomain, "com.apple.coreaudio.avfaudio":
            // '!pri' e '!int' di AVAudioSession: il microfono o l'altoparlante sono di una telefonata.
            return [0x2170_7269, 0x2169_6E74].contains(cause.code)
        case "SKErrorDomain":
            return cause.code == 2
        default:
            return false
        }
    }

    /// PCM Float32 tutto a zero: il microfono era aperto ma non dava niente.
    static func isDead(_ floatPCM: Data) -> Bool { !floatPCM.contains { $0 != 0 } }
}
