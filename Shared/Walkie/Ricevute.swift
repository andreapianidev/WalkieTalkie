//creato da Andrea Piani - 31/12/26 - https://www.andreapiani.com - Ricevute.swift
//  Talky (iOS e Mac)
//
//  Chi riceve un messaggio intero lo dice a chi l'ha mandato. Senza, una voce
//  partita e mai arrivata non lascia nessun errore. Le versioni fino alla 4.7.2
//  non rispondono: da loro non ci si aspetta niente.

import Foundation

nonisolated final class Ricevute: @unchecked Sendable {
    static let shared = Ricevute()

    private struct Attesa {
        var mancano: Set<String>
        let via: String
        let entro: Date
    }

    private let lock = NSLock()
    /// Chi ha detto di saper rispondere, per uid o per telefono Multipeer.
    private var rispondono: Set<String> = []
    private var attese: [String: Attesa] = [:]
    private let segnala: @Sendable (String) -> Void

    init(segnala: @escaping @Sendable (String) -> Void = { Faults.shared.report(.voiceUnconfirmed, $0) }) {
        self.segnala = segnala
    }

    func risponde(_ peer: String) { lock.withLock { _ = rispondono.insert(peer) } }

    /// Partito adesso. Due minuti di voce su una rete lenta ci mettono: si aspetta in proporzione.
    func partito(_ id: String, a peers: some Sequence<String>, via: String, byte: Int, ora: Date = Date()) {
        let pazienza = 30 + Double(byte) / 100_000
        let aspetta: Bool = lock.withLock {
            let mancano = rispondono.intersection(peers)
            guard !mancano.isEmpty else { return false }
            attese[id + via] = Attesa(mancano: mancano, via: via, entro: ora + pazienza)
            return true
        }
        guard aspetta else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + pazienza) { [weak self] in self?.scade(id, via: via) }
    }

    func arrivato(_ id: String, a peer: String, via: String) {
        lock.withLock {
            rispondono.insert(peer)
            attese[id + via]?.mancano.remove(peer)
            if attese[id + via]?.mancano.isEmpty == true { attese[id + via] = nil }
        }
    }

    /// Se n'e' andato prima di rispondere.
    func perso(_ peer: String) {
        let via: Set<String> = lock.withLock {
            var via: Set<String> = []
            for (id, attesa) in attese where attesa.mancano.contains(peer) {
                via.insert(attesa.via)
                attese[id]?.mancano.remove(peer)
                if attese[id]?.mancano.isEmpty == true { attese[id] = nil }
            }
            return via
        }
        via.forEach { segnala("\($0) left") }
    }

    func scade(_ id: String, via: String, ora: Date = Date()) {
        guard let attesa = lock.withLock({ attese.removeValue(forKey: id + via) }) else { return }
        // Scaduta da un pezzo: iOS teneva Talky addormentata, e la risposta puo' essere ancora da leggere.
        guard ora.timeIntervalSince(attesa.entro) < 5 else { return }
        segnala("\(via) no answer")
    }
}
