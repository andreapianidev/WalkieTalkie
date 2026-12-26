//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - WristVoice.swift
//  Talky (iPhone e Apple Watch)
//
//  La voce delle stanze private fra l'orologio e il suo iPhone. Viaggia nei
//  messaggi di WatchConnectivity a 16 kHz mu-law: 16 KB al secondo, che il
//  Bluetooth regge, e nessun codec da chiedere a watchOS.

import Foundation

/// Un messaggio: tipo, numero del passaggio, voce.
nonisolated struct WristPacket: Equatable, Sendable {
    enum Kind: UInt8, Sendable {
        /// Dal Watch: tasto premuto, voce, tasto lasciato.
        case press = 1, voice, release
        /// Dal Watch: la pagina del walkie e' davanti (o non piu'), la voce della stanza va al polso.
        case listening, notListening
    }

    let kind: Kind
    /// Un passaggio in ritardo non deve finire dentro quello dopo.
    var turn: UInt8 = 0
    var voice = Data()

    init(_ kind: Kind, turn: UInt8 = 0, voice: Data = Data()) {
        self.kind = kind
        self.turn = turn
        self.voice = voice
    }

    init?(_ data: Data) {
        guard data.count >= 2, let kind = Kind(rawValue: data[data.startIndex]) else { return nil }
        self.init(kind, turn: data[data.startIndex + 1], voice: Data(data.dropFirst(2)))
    }

    var data: Data { Data([kind.rawValue, turn]) + voice }
}

/// La risposta dell'iPhone al tasto premuto sul Watch.
nonisolated enum WristAnswer: UInt8, Sendable {
    case onAir = 1
    /// La stanza si sta ancora collegando.
    case connecting
    /// Serve l'iPhone in mano: regole da accettare o ascolto fermo senza Pro.
    case openPhone

    var data: Data { Data([rawValue]) }
    init?(_ data: Data) {
        guard let first = data.first else { return nil }
        self.init(rawValue: first)
    }
}

nonisolated enum WristVoice {
    static let rate = 16_000.0
    /// 120 ms a messaggio: meno messaggi per il Bluetooth, ritardo che non si nota.
    static let packetFrames = 1920

    static func pack(_ samples: some Sequence<Float>) -> Data { Data(samples.map(encode)) }
    static func unpack(_ data: Data) -> [Float] { data.map(decode) }

    /// Mu-law G.711.
    private static func encode(_ sample: Float) -> UInt8 {
        let pcm = Int(max(-1, min(1, sample)) * 32_767)
        let sign: UInt8 = pcm < 0 ? 0x80 : 0
        let magnitude = min(abs(pcm), 32_635) + 132
        var exponent = 7, mask = 0x4000
        while exponent > 0, magnitude & mask == 0 {
            exponent -= 1
            mask >>= 1
        }
        return ~(sign | UInt8(exponent << 4) | UInt8((magnitude >> (exponent + 3)) & 0x0F))
    }

    private static func decode(_ byte: UInt8) -> Float {
        let bits = ~byte
        let exponent = Int(bits >> 4) & 7
        let magnitude = ((Int(bits & 0x0F) << 3) + 132) << exponent - 132
        return Float(bits & 0x80 == 0 ? magnitude : -magnitude) / 32_768
    }
}

/// Da 48 a 16 kHz: la media di tre campioni, con il resto tenuto per dopo.
nonisolated struct WristThinner {
    private var rest: [Float] = []

    mutating func thin(_ samples: [Float]) -> [Float] {
        rest += samples
        let whole = rest.count / 3
        let out = (0 ..< whole).map { (rest[$0 * 3] + rest[$0 * 3 + 1] + rest[$0 * 3 + 2]) / 3 }
        rest.removeFirst(whole * 3)
        return out
    }
}

/// Da 16 a 48 kHz in linea retta fra un campione e il successivo.
nonisolated struct WristFiller {
    private var last: Float = 0

    mutating func fill(_ samples: [Float]) -> [Float] {
        var out: [Float] = []
        out.reserveCapacity(samples.count * 3)
        for sample in samples {
            let step = (sample - last) / 3
            out += [last + step, last + step * 2, sample]
            last = sample
        }
        return out
    }
}
