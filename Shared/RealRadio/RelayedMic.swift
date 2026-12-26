//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - RelayedMic.swift
//  Talky (iOS e Mac)
//
//  Il posto del microfono quando la voce arriva da un altro apparecchio:
//  l'Apple Watch nelle stanze private. Stessi pacchetti Opus di MumbleMic.
//  Non accende niente sull'iPhone, quindi funziona anche dalla tasca, dove
//  iOS non lascia aprire il microfono.

import Foundation

nonisolated final class RelayedMic: @unchecked Sendable {
    private let lock = NSLock()
    /// Quello che arriva mentre il server apre il passaggio resta qui.
    private var pending: [Float] = []
    private var encoder: OpusEncoder?
    private var onPacket: ((Data) -> Void)?

    func begin() {
        lock.withLock {
            pending = []
            encoder = nil
            onPacket = nil
        }
    }

    func open(bitRate: Int, _ packet: @escaping (Data) -> Void) -> Bool {
        lock.withLock {
            guard let ready = OpusEncoder(bitRate: bitRate) else { return false }
            encoder = ready
            onPacket = packet
            drain()
            return true
        }
    }

    /// Voce mono a 48 kHz.
    func feed(_ samples: [Float]) {
        lock.withLock {
            pending += samples
            drain()
        }
    }

    /// Manda anche l'ultimo pezzo piu' corto di un pacchetto.
    func close() {
        lock.withLock {
            let frame = Int(OpusEncoder.frames), over = pending.count % frame
            if over > 0 { pending += [Float](repeating: 0, count: frame - over) }
            drain()
            pending = []
            encoder = nil
            onPacket = nil
        }
    }

    private func drain() {
        guard let encoder, let onPacket else { return }
        let frame = Int(OpusEncoder.frames)
        while pending.count >= frame {
            if let opus = encoder.encode(Array(pending.prefix(frame))) { onPacket(opus) }
            pending.removeFirst(frame)
        }
    }
}
