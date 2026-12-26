//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - SimulatedLink.swift
//  Talky (iPhone e Apple Watch), solo Debug sul simulatore
//
//  Fra un iPhone e un Watch simulati WatchConnectivity spesso non parte: la
//  lista delle app del Watch non arriva mai e la sessione resta "non
//  installata". Con `-wristPipe 1` i metodi di WCSession passano da una
//  connessione locale fra i due simulatori, e il codice di Talky che li
//  chiama resta quello che va sullo Store. Lo usa prova_stanza_watch.sh.

#if DEBUG && targetEnvironment(simulator)
import Foundation
import Network
import ObjectiveC
import OSLog
import WatchConnectivity

nonisolated final class SimulatedLink: @unchecked Sendable {
    static let shared = SimulatedLink()
    private static let port: NWEndpoint.Port = 47_812

    private let log = os.Logger(subsystem: "com.Andrea-Piani.WalkieTalkie", category: "ponte")
    private let queue = DispatchQueue(label: "talky simulated link")
    private let lock = NSLock()
    private var listener: NWListener?
    private var wire: NWConnection?
    private var ready = false
    private var context: [String: Any]?
    private var asked: [Int: (Any) -> Void] = [:]
    private var lastAsk = 0

    private var isUp: Bool { lock.withLock { ready } }

    static func startIfAsked() {
        guard UserDefaults.standard.bool(forKey: "wristPipe"), shared.listener == nil, shared.wire == nil else { return }
        shared.takeOver()
        shared.open()
    }

    // MARK: i metodi di WCSession

    private func takeOver() {
        let up: @convention(block) (AnyObject) -> Bool = { [self] _ in isUp }
        for name in ["isPaired", "isWatchAppInstalled", "isReachable"] { replace(name, up) }
        let active: @convention(block) (AnyObject) -> Int = { _ in WCSessionActivationState.activated.rawValue }
        replace("activationState", active)
        let activate: @convention(block) (AnyObject) -> Void = { _ in
            WCSession.default.delegate?.session(WCSession.default, activationDidCompleteWith: .activated, error: nil)
        }
        replace("activateSession", activate)
        let update: @convention(block) (AnyObject, NSDictionary, UnsafeMutableRawPointer?) -> Bool = { [self] _, new, _ in
            let new = new as? [String: Any] ?? [:]
            lock.withLock { context = new }
            send("context", new)
            return true
        }
        replace("updateApplicationContext:error:", update)
        let message: @convention(block) (AnyObject, NSDictionary, (@convention(block) (NSDictionary) -> Void)?, (@convention(block) (NSError) -> Void)?) -> Void = { [self] _, body, reply, failed in
            guard isUp else { failed?(WCError(.notReachable) as NSError); return }
            nonisolated(unsafe) let reply = reply
            send("message", body, reply: reply.map { r in { r($0 as? NSDictionary ?? [:]) } })
        }
        replace("sendMessage:replyHandler:errorHandler:", message)
        let data: @convention(block) (AnyObject, NSData, (@convention(block) (NSData) -> Void)?, (@convention(block) (NSError) -> Void)?) -> Void = { [self] _, body, reply, failed in
            guard isUp else { failed?(WCError(.notReachable) as NSError); return }
            nonisolated(unsafe) let reply = reply
            send("data", body, reply: reply.map { r in { r($0 as? NSData ?? NSData()) } })
        }
        replace("sendMessageData:replyHandler:errorHandler:", data)
    }

    private func replace(_ name: String, _ block: Any) {
        let selector = NSSelectorFromString(name)
        guard let method = class_getInstanceMethod(WCSession.self, selector) else { return log.error("manca \(name)") }
        method_setImplementation(method, imp_implementationWithBlock(block))
    }

    // MARK: la connessione

    private func open() {
        #if os(iOS)
        guard let listener = try? NWListener(using: .tcp, on: Self.port) else { return log.error("porta occupata") }
        self.listener = listener
        listener.newConnectionHandler = { [self] in adopt($0) }
        listener.start(queue: queue)
        #else
        adopt(NWConnection(host: "127.0.0.1", port: Self.port, using: .tcp))
        #endif
    }

    private func adopt(_ connection: NWConnection) {
        lock.withLock {
            wire?.cancel()
            wire = connection
        }
        connection.stateUpdateHandler = { [self] state in
            guard lock.withLock({ wire === connection }) else { return }
            switch state {
            case .ready:
                lock.withLock { ready = true }
                log.notice("ponte aperto")
                read(connection)
                if let last = lock.withLock({ context }) { send("context", last) }
                stateChanged()
            case .failed, .cancelled, .waiting: lost(connection)
            default: break
            }
        }
        connection.start(queue: queue)
    }

    private func lost(_ connection: NWConnection) {
        guard lock.withLock({ () -> Bool in
            guard wire === connection else { return false }
            wire = nil
            ready = false
            asked = [:]
            return true
        }) else { return }
        connection.cancel()
        stateChanged()
        #if os(watchOS)
        queue.asyncAfter(deadline: .now() + 1) { [self] in open() }
        #endif
    }

    private func stateChanged() {
        let session = WCSession.default
        session.delegate?.sessionReachabilityDidChange?(session)
        #if os(iOS)
        session.delegate?.sessionWatchStateDidChange?(session)
        #endif
    }

    /// Quattro byte di lunghezza e un plist: tipo, numero della domanda, contenuto.
    private func send(_ kind: String, _ body: Any, reply: ((Any) -> Void)? = nil, answering: Int? = nil) {
        let (connection, id) = lock.withLock { () -> (NWConnection?, Int) in
            if let answering { return (wire, answering) }
            guard let reply else { return (wire, 0) }
            lastAsk += 1
            asked[lastAsk] = reply
            return (wire, lastAsk)
        }
        guard let connection, let plist = try? PropertyListSerialization.data(
            fromPropertyList: ["kind": kind, "id": id, "body": body], format: .binary, options: 0) else { return }
        let length = withUnsafeBytes(of: UInt32(plist.count).bigEndian) { Data($0) }
        connection.send(content: length + plist, completion: .idempotent)
    }

    private func read(_ connection: NWConnection) {
        connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { [self] head, _, _, _ in
            guard let head, head.count == 4 else { return lost(connection) }
            let length = head.reduce(0) { $0 << 8 | Int($1) }
            connection.receive(minimumIncompleteLength: length, maximumLength: length) { [self] body, _, _, _ in
                guard let body, body.count == length else { return lost(connection) }
                if let plist = try? PropertyListSerialization.propertyList(from: body, format: nil) as? [String: Any] { arrived(plist) }
                read(connection)
            }
        }
    }

    private func arrived(_ packet: [String: Any]) {
        guard let kind = packet["kind"] as? String, let id = packet["id"] as? Int, let body = packet["body"] else { return }
        let session = WCSession.default
        let answer: (Any) -> Void = { [self] in send("reply", $0, answering: id) }
        switch (kind, body) {
        case ("reply", _): lock.withLock { asked.removeValue(forKey: id) }?(body)
        case ("context", let body as [String: Any]): session.delegate?.session?(session, didReceiveApplicationContext: body)
        case ("message", let body as [String: Any]):
            if id == 0 { session.delegate?.session?(session, didReceiveMessage: body) } else {
                session.delegate?.session?(session, didReceiveMessage: body, replyHandler: answer)
            }
        case ("data", let body as Data):
            if id == 0 { session.delegate?.session?(session, didReceiveMessageData: body) } else {
                session.delegate?.session?(session, didReceiveMessageData: body, replyHandler: answer)
            }
        default: break
        }
    }
}
#endif
