//creato da Andrea Piani - 16/10/26 - https://www.andreapiani.com - LiveTypes.swift
//  Talky
//
//  Ascolto dal vivo: tipi comuni a HF (KiwiSDR) e POC (Mumble).
//  Portato da RadioKit di Etere, ridotto alla sola ricezione.

import Foundation

/// Un blocco di audio ricevuto, mono, in float.
nonisolated struct PCMChunk: Sendable {
    var samples: [Float]
    var sampleRate: Double

    /// Inviluppo 0...1, abbastanza per un indicatore di livello.
    var envelope: Float {
        min(1, rms * 2.2)
    }

    /// Livello RMS dei campioni, 0...1.
    var rms: Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for s in samples { sum += s * s }
        return (sum / Float(samples.count)).squareRoot()
    }
}

/// Perché un collegamento non va. Il testo per l'utente lo sceglie l'interfaccia.
nonisolated enum LiveProblem: Sendable, Equatable {
    case full          // ricevitore o server pieno
    case refused       // rifiuto esplicito (indirizzo bloccato, password)
    case down          // fuori servizio
    case closed        // chiusura dall'altra parte, tempo limite
    case timeout       // nessuna risposta
    case needsCertificate
}

nonisolated enum LinkState: Sendable, Equatable {
    case idle
    case connecting
    case online
    case refused(LiveProblem)
    case dropped(LiveProblem)
}

nonisolated enum LiveEvent: Sendable {
    case link(LinkState)
    /// Chi sta parlando adesso su un canale POC, nil a fine passaggio.
    case talker(String?)
    /// Persone nel canale POC, noi esclusi.
    case audience(Int)
    /// Nome del canale in cui siamo davvero entrati.
    case channel(String)
    /// Segnale in dBm misurato dal ricevitore HF.
    case signal(dBm: Double)
    /// Livello dell'audio in arrivo, 0...1.
    case level(Float)
    /// Lo squelch CB si e' aperto o chiuso.
    case squelch(Bool)
    /// Una riga dello spettro del ricevitore intorno alla sintonia.
    case sweep(SpectrumSweep)
    /// Il ricevitore manda lo spettro (true) oppure no (false): una volta sola.
    case spectrum(Bool)
    /// Nel canale POC in cui siamo si puo' parlare (permesso Speak, nessun muto dal server).
    case mayTalk(Bool)
    /// Siamo dentro il canale della stanza privata (dopo la risposta del custode).
    case inRoom(Bool)
    /// Un messaggio scritto da un altro nella stanza privata.
    case note(sender: String, text: String)
}

/// Un messaggio scritto in una stanza privata. Il server lo passa a chi c'e'
/// in quel momento e non lo conserva: vive finche' si resta nella stanza.
nonisolated struct RoomNote: Identifiable, Sendable, Equatable {
    static let maxLength = 500
    /// Quanti se ne tengono in memoria, i piu' recenti.
    static let kept = 200

    let id = UUID()
    let sender: String
    let text: String
    let mine: Bool
    let date = Date()

    /// Quello che si manda: una riga sola, che il server altrimenti
    /// accorcerebbe da se', e non piu' di `maxLength` caratteri.
    static func tidy(_ raw: String) -> String {
        String(oneLine(raw).prefix(maxLength))
    }

    static func oneLine(_ raw: String) -> String {
        raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Per Mumble il testo e' HTML: < > & viaggiano come entita'.
    static func toWire(_ text: String) -> String {
        text.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    static func fromWire(_ text: String) -> String {
        tidy(text.replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&"))
    }
}

/// Quanto si aspetta prima di riprovare a entrare in una stanza. Chi c'era gia'
/// ha un paio di minuti di tentativi: un ascensore, una galleria, il cambio di
/// rete. Chi non e' mai entrato ne ha uno solo, e sa subito che non risponde.
nonisolated enum RoomRetry {
    static let pauses = [2, 3, 5, 10, 15, 15, 15, 15, 15, 15]

    static func pause(after tries: Int, insist: Bool) -> Int? {
        tries < (insist ? pauses.count : 1) ? pauses[tries] : nil
    }
}

/// Una riga della cascata di un KiwiSDR: potenza per fetta di frequenza,
/// dal bordo sinistro in su.
nonisolated struct SpectrumSweep: Sendable {
    var startHz: Double
    var binHz: Double
    var dBm: [Float]

    var endHz: Double { startHz + binHz * Double(dBm.count) }
}

nonisolated enum Emission: String, Sendable, Codable, CaseIterable {
    case lsb = "LSB"
    case usb = "USB"
    case am = "AM"
    case fm = "FM"
    case cw = "CW"
}

nonisolated struct Tuning: Sendable, Hashable, Codable {
    var hz: Int
    var emission: Emission
    var bandwidth: Int

    static let hfRange = 100_000 ... 30_000_000

    /// "5.505" per 5 505 000 Hz.
    var megahertzText: String {
        String(format: "%.3f", Double(hz) / 1_000_000)
    }
}

/// Quanto si prova gratis ogni giorno, SCAN compreso. Finito, l'ascolto si
/// ferma finche' non arriva Talky Pro o il pass, oppure il giorno dopo.
nonisolated enum FreeListening {
    static let secondsPerDay = 600
}

/// Il contatore di una prova giornaliera: riparte da zero quando cambia il giorno.
nonisolated struct DailyAllowance {
    let dayKey: String
    let usedKey: String
    var defaults: UserDefaults = .standard
    var now: () -> Date = Date.init

    private var today: String {
        let d = Calendar.current.dateComponents([.year, .month, .day], from: now())
        return "\(d.year ?? 0)-\(d.month ?? 0)-\(d.day ?? 0)"
    }

    private var used: Int {
        defaults.string(forKey: dayKey) == today ? defaults.integer(forKey: usedKey) : 0
    }

    var secondsLeft: Int { max(0, FreeListening.secondsPerDay - used) }

    func spend(_ seconds: Int) {
        let total = used + seconds
        defaults.set(today, forKey: dayKey)
        defaults.set(total, forKey: usedKey)
    }
}

/// Convenzione IARU per l'HF: S9 vale -73 dBm, ogni unita' S 6 dB.
nonisolated enum SignalScale {
    static func label(dBm: Double) -> String {
        if dBm <= -73 {
            let units = max(0, 9 + (dBm + 73) / 6)
            return "S\(Int(units.rounded(.down)))"
        }
        return "S9+\(Int(min(60, dBm + 73).rounded()))"
    }

    /// 0...1 su tutta la scala S0...S9+40, per una barra.
    static func fraction(dBm: Double) -> Double {
        let low = -127.0, high = -33.0
        return max(0, min(1, (dBm - low) / (high - low)))
    }
}

nonisolated enum LinkError: Error {
    case closed(LiveProblem)
    case timeout
}
