//creato da Andrea Piani - 12/11/26 - https://www.andreapiani.com - ShotMode.swift
//  TalkyWatch
//
//  Solo Debug, per le schermate dello Store dal simulatore, dove non c'e' un
//  iPhone che mandi le stazioni. Si accende con gli argomenti di lancio:
//  -wristShots 1 (stazioni vere del catalogo, due dispositivi sul walkie),
//  -wristPage 0/1/2 (radio, walkie, bande), -wristPlay <id> (suona quella).
//  -wristProbe 1, con l'iPhone accoppiato: aspetta le stazioni, poi preme e
//  lascia il PTT da solo.
//  -wristTone 1: nelle stanze il microfono manda un tono a 440 Hz e si misura
//  la voce che arriva (scripts/prove/prova_stanza_watch.sh).
//  -wristMic 1: due secondi di microfono vero, contati e mai mandati.

#if DEBUG
import Foundation
import OSLog

enum ShotMode {
    static var on: Bool { UserDefaults.standard.bool(forKey: "wristShots") }
    /// -wristRoom 1: la pagina del walkie dentro una stanza privata.
    static var room: Bool { UserDefaults.standard.bool(forKey: "wristRoom") }
    static var page: Int { UserDefaults.standard.integer(forKey: "wristPage") }
    /// Id della stazione da far suonare all'avvio, 0 per nessuna.
    static var play: Int { UserDefaults.standard.integer(forKey: "wristPlay") }
    static var probe: Bool { UserDefaults.standard.bool(forKey: "wristProbe") }

    nonisolated static var tone: Bool { UserDefaults.standard.bool(forKey: "wristTone") }
    static var mic: Bool { UserDefaults.standard.bool(forKey: "wristMic") }

    static func runMic() async {
        let talk = WristTalk(), heard = WristMeter("microfono")
        let started = talk.startMic { heard.add(WristVoice.unpack($0)) }
        WristMeter.log.notice("prova microfono: \(started ? "partito" : "NON partito")")
        try? await Task.sleep(for: .seconds(2))
        talk.stop()
    }

    static func runProbe(_ phone: PhoneLink) async {
        for _ in 0 ..< 60 where phone.stations.isEmpty {
            try? await Task.sleep(for: .milliseconds(500))
        }
        _ = await phone.ptt(true)
        try? await Task.sleep(for: .seconds(1))
        _ = await phone.ptt(false)
    }

    /// Le stesse voci di RadioManager.catalog sull'iPhone, con il paese nella
    /// lingua del simulatore come lo manderebbe l'iPhone.
    static var stations: [WristStation] {
        let rows: [(Int, String, String, String, String, String)] = [
            (19, "FIP", "🇫🇷", "FR", "105.1", "http://icecast.radiofrance.fr/fip-hifi.aac"),
            (33, "Classic FM", "🇬🇧", "GB", "100.0", "http://ice-the.musicradio.com/ClassicFMMP3"),
            (49, "Radio Swiss Jazz", "🇨🇭", "CH", "JAZZ", "http://stream.srg-ssr.ch/m/rsj/mp3_128"),
            (1, "RTL 102.5", "🇮🇹", "IT", "102.5", "https://dd782ed59e2a4e86aabf6fc508674b59.msvdn.net/audiostream/S97044836/tbbP8T1ZRPBL/playlist_audio.m3u8"),
            (21, "1LIVE", "🇩🇪", "DE", "106.7", "http://wdr-1live-live.icecast.wdr.de/wdr/1live/live/mp3/128/stream.mp3"),
            (28, "Cadena SER", "🇪🇸", "ES", "105.4", "https://playerservices.streamtheworld.com/api/livestream-redirect/CADENASER.mp3"),
            (155, "NPR News", "🇺🇸", "US", "NEWS", "https://npr-ice.streamguys1.com/live.mp3"),
            (16, "NRJ", "🇫🇷", "FR", "100.3", "https://streaming.nrjaudio.fm/oumvmk8fnozc"),
            (3, "Rai Radio 1", "🇮🇹", "IT", "89.7", "http://icestreaming.rai.it/1.mp3"),
        ]
        return rows.map { id, name, flag, region, dial, url in
            WristStation(id: id, name: name, flag: flag,
                         place: Locale.current.localizedString(forRegionCode: region) ?? region,
                         dial: dial, url: url, isPro: id > 30)
        }
    }
}

/// Quanta voce passa e che tono ha: scrive una riga mezzo secondo dopo l'ultimo pezzo.
nonisolated final class WristMeter: @unchecked Sendable {
    static let log = os.Logger(subsystem: "com.Andrea-Piani.WalkieTalkie.watchkitapp", category: "prova")
    private let queue = DispatchQueue(label: "talky wrist meter")
    private let name: String
    private var samples: [Float] = []
    private var last = Date()
    private var gap = 0.0
    private var arrivals = 0

    init(_ name: String) { self.name = name }

    func add(_ voice: [Float]) {
        queue.async { [self] in
            if samples.isEmpty { Self.log.notice("\(self.name): primo pezzo") } else { gap = max(gap, Date().timeIntervalSince(last)) }
            last = Date()
            samples += voice
            arrivals += 1
            let mine = arrivals
            queue.asyncAfter(deadline: .now() + 0.5) { [self] in if arrivals == mine { report() } }
        }
    }

    private func report() {
        let seconds = Double(samples.count) / WristVoice.rate
        let hz = Double(zip(samples, samples.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count) / seconds
        let level = (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
        Self.log.notice("\(self.name): \(seconds, format: .fixed(precision: 2)) s, \(Int(hz)) Hz, volume \(level), buco massimo \(Int(self.gap * 1000)) ms")
        samples = []
        gap = 0
    }
}
#endif
