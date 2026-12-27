//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - VoiceFinder.swift
//  Talky
//
//  Trova qualcuno che sta parlando adesso. Una frequenza radioamatoriale
//  fissa e' quasi sempre vuota: chi parla sta dove trova posto. Il ricevitore
//  pero' manda lo spettro di tutta la banda, e una voce in SSB li' si vede.

import Foundation

/// Su che onde si cerca qualcuno che parla.
nonisolated enum HuntGround: Sendable {
    case amateur, citizens

    func bands(latitude: Double, longitude: Double) -> [PhoneBand] {
        self == .citizens ? PhoneBand.citizens : PhoneBand.toTry(latitude: latitude, longitude: longitude)
    }
}

/// Il pezzo di una banda dove si parla: in SSB dove capita sulle bande dei
/// radioamatori e in DX, sui canali in CB.
nonisolated struct PhoneBand: Sendable, Equatable {
    let id: String
    let range: ClosedRange<Int>
    let emission: Emission
    /// I canali CB del pezzo, vuoto dove chi parla si mette dove trova posto.
    var channels: [Int] = []

    /// 30 MHz / 2^7: 234 kHz in vista, la banda intera in una riga sola.
    static let zoom = 7
    /// Righe che bastano a vedere una voce andare e venire: poco piu' di un secondo.
    static let rows = 11

    /// Dove non si sente un radioamatore: sulla 14.140 una stazione russa legge
    /// notizie di guerra tutto il giorno.
    static let avoided = [14_140_000]

    /// La CB in tre finestre: i canali dal 19 in su, quelli sotto, la zona DX
    /// intorno alla chiamata.
    static let citizens: [PhoneBand] = [
        27_180_000 ... 27_410_000, 26_960_000 ... 27_180_000
    ].map { range in
        PhoneBand(id: "cb\(range.lowerBound / 1_000_000)", range: range, emission: .am,
                  channels: CitizensBand.channels.filter(range.contains))
    } + [PhoneBand(id: "cbdx", range: 27_450_000 ... 27_670_000, emission: .usb)]

    var middle: Tuning { tuning(hz: (range.lowerBound + range.upperBound) / 2) }

    func tuning(hz: Int) -> Tuning { Tuning(hz: hz, emission: emission, bandwidth: 2700) }

    /// Le bande da provare, la piu' promettente per prima. Di giorno i 40 e i
    /// 20 metri, col buio gli 80 e i 40: dipende dal sole sopra il ricevitore,
    /// non dall'ora del telefono. In America la fonia sta piu' in alto.
    static func toTry(latitude: Double, longitude: Double, at date: Date = .now) -> [PhoneBand] {
        let americas = longitude < -30 && longitude > -170
        let m80 = PhoneBand(id: "80", range: americas ? 3_800_000 ... 3_990_000 : 3_610_000 ... 3_800_000, emission: .lsb)
        let m40 = PhoneBand(id: "40", range: americas ? 7_130_000 ... 7_300_000 : 7_080_000 ... 7_200_000, emission: .lsb)
        let m20 = PhoneBand(id: "20", range: 14_130_000 ... 14_345_000, emission: .usb)
        let hours = date.timeIntervalSince1970 / 3600 + longitude / 15
        let sun = hours - (hours / 24).rounded(.down) * 24
        switch sun {
        case 8 ..< 16: return [m40, m20, m80]
        case 16 ..< 19, 6 ..< 8: return [m40, m80, m20]
        default: return [m80, m40, m20]
        }
    }
}

/// Raccoglie le righe della cascata e dice dove c'e' una voce.
nonisolated struct VoiceFinder: Sendable {
    struct Voice: Sendable, Equatable {
        let tuning: Tuning
        /// Quanto promette: dB sopra il rumore, piu' il lato giusto e il ritmo.
        let strength: Double
    }

    let band: PhoneBand
    private var rows: [[Float]] = []
    private var startHz = 0.0
    private var binHz = 0.0

    init(band: PhoneBand) { self.band = band }

    var rowCount: Int { rows.count }

    mutating func add(_ sweep: SpectrumSweep) {
        // Le prime righe dopo un cambio di zoom sono ancora di quello di prima.
        guard sweep.startHz <= Double(band.range.lowerBound), sweep.endHz >= Double(band.range.upperBound),
              sweep.binHz < 400 else { return }
        if sweep.startHz != startHz || sweep.dBm.count != rows.first?.count {
            rows = []
            startHz = sweep.startHz
            binHz = sweep.binHz
        }
        rows.append(sweep.dBm)
    }

    /// Dove vale la pena ascoltare, il punto piu' promettente per primo. Una voce
    /// riempie 2,4 kHz da un lato solo della sintonia e va su e giu' con le
    /// parole: una portante e' una riga sottile, un disturbo largo non si muove.
    ///
    /// Soglie tarate il 25/12/2026 su 14 bande riprese da nove zone del mondo,
    /// con la sintonia giusta trovata dal classificatore di suoni: la voce e' la
    /// prima della lista in 10 casi. Sono larghe apposta, decide `SpeechEar`.
    func voices() -> [Voice] {
        guard rows.count >= 8, let bins = rows.first?.count else { return [] }
        var mean = [Double](repeating: 0, count: bins)
        for row in rows { for i in 0 ..< bins { mean[i] += Double(row[i]) } }
        for i in 0 ..< bins { mean[i] /= Double(rows.count) }
        let inBand = (bin(Double(band.range.lowerBound)) ... bin(Double(band.range.upperBound))).clamped(to: 0 ... bins - 1)
        let floor = Self.percentile(Array(mean[inBand]), 0.3)
        if !band.channels.isEmpty { return busyChannels(mean, floor: floor) }

        // Chi parla si mette quasi sempre sul kHz tondo.
        var found: [Voice] = []
        for hz in stride(from: band.range.lowerBound + 3000, through: band.range.upperBound - 3000, by: 1000)
        where !PhoneBand.avoided.contains(where: { abs($0 - hz) < 4000 }) {
            let side: Double = band.emission == .lsb ? -1 : 1
            func span(_ a: Double, _ b: Double) -> ClosedRange<Int> {
                let x = bin(Double(hz) + side * a), y = bin(Double(hz) + side * b)
                return min(x, y) ... max(x, y)
            }
            let voice = span(300, 2500), low = span(200, 1100), outside = span(-1000, -200)
            guard [voice, low, outside].allSatisfy({ $0.lowerBound >= 0 && $0.upperBound < bins }) else { continue }
            func above(_ r: ClosedRange<Int>) -> Double { mean[r].reduce(0, +) / Double(r.count) - floor }
            let level = above(voice)
            guard level > 3, Self.percentile(Array(mean[voice]), 0.4) - floor > 1 else { continue }
            let beat = rows.map { row in row[voice].reduce(0) { $0 + Double($1) } / Double(voice.count) }
            let swing = Self.percentile(beat, 0.9) - Self.percentile(beat, 0.1)
            guard swing > 5 else { continue }
            // Il grosso della voce sta sotto il kHz e dall'altra parte della
            // sintonia non c'e' niente: e' cio' che dice da che lato mettersi.
            found.append(Voice(tuning: band.tuning(hz: hz),
                               strength: level + above(low) / 2 - 1.5 * max(0, above(outside)) + min(swing, 10) / 2))
        }
        // Le sintonie accanto alla stessa voce sono la stessa voce.
        var kept: [Voice] = []
        for v in found.sorted(by: { $0.strength > $1.strength })
        where !kept.contains(where: { abs($0.tuning.hz - v.tuning.hz) < 2000 }) { kept.append(v) }
        return kept
    }

    /// I canali CB con dentro qualcosa, il piu' forte per primo. Se e' una voce
    /// lo dice `SpeechEar`: qui l'AM si riconosce dalla portante, una riga
    /// sottile in mezzo al canale, e l'FM perche' lo riempie tutto. Gli altri
    /// modi del canale restano come seconda prova.
    private func busyChannels(_ mean: [Double], floor: Double) -> [Voice] {
        band.channels.flatMap { hz -> [Voice] in
            func peak(_ from: Double, _ to: Double) -> Double {
                let range = bin(Double(hz) + from) ... bin(Double(hz) + to)
                guard range.lowerBound >= 0, range.upperBound < mean.count else { return -200 }
                return mean[range].max() ?? -200
            }
            let carrier = peak(-500, 500) - floor
            let sides = (peak(-3500, -1000) + peak(1000, 3500)) / 2 - floor
            let level = max(carrier, sides)
            guard level > 6 else { return [] }
            let number = CitizensBand.channel(at: hz) ?? 0
            let modes: [Emission] = number >= 36 ? [.lsb, .am, .fm] : carrier - sides > 8 ? [.am, .fm] : [.fm, .am]
            return modes.enumerated().map { turn, mode in
                Voice(tuning: CitizensBand.tuning(hz: hz, emission: mode), strength: level - Double(turn) * 12)
            }
        }
        .sorted { $0.strength > $1.strength }
    }

    private func bin(_ hz: Double) -> Int { Int(((hz - startHz) / binHz).rounded()) }

    private static func percentile(_ v: [Double], _ p: Double) -> Double {
        let s = v.sorted()
        return s.isEmpty ? 0 : s[min(s.count - 1, Int(Double(s.count) * p))]
    }
}
