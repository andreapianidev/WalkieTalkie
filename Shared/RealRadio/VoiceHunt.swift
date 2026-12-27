//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - VoiceHunt.swift
//  Talky
//
//  La ricerca di qualcuno che parla, dal tocco alla voce. Tre ricevitori
//  alla volta, perche' solo uno su quattro ha ancora posto per lo spettro: ognuno
//  guarda le sue bande, si ferma su quello che sembra una voce e la fa sentire
//  al classificatore di suoni del telefono. Il primo che ne trova una vince.

import AVFoundation
import Foundation
import SoundAnalysis

/// Dice se in un pezzo d'audio c'e' qualcuno che parla, con il classificatore
/// di Apple: gira sul telefono, senza permessi e senza mandare niente fuori.
@available(iOS 16.0, macOS 13.0, *)
nonisolated final class SpeechEar: @unchecked Sendable {
    /// Misurato su ricevitori veri: la voce in SSB sta fra 0,5 e 0,95, il
    /// fruscio, i segnali digitali e una voce sintonizzata male sotto 0,3.
    static let speaking = 0.5
    static let window = 1.5

    /// Quanto somiglia a una voce, 0...1.
    static func speech(in samples: [Float], rate: Double) -> Double {
        guard Double(samples.count) >= rate * window,
              // SoundAnalysis chiude l'app se la frequenza non e' intera, e i Kiwi mandano 11998,97 Hz.
              let format = AVAudioFormat(standardFormatWithSampleRate: rate.rounded(), channels: 1),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let request = try? SNClassifySoundRequest(classifierIdentifier: .version1) else { return 0 }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: samples.count) }
        request.windowDuration = CMTime(seconds: window, preferredTimescale: 1000)
        request.overlapFactor = 0.5
        let best = Best()
        let analyzer = SNAudioStreamAnalyzer(format: format)
        guard (try? analyzer.add(request, withObserver: best)) != nil else { return 0 }
        analyzer.analyze(buffer, atAudioFramePosition: 0)
        analyzer.completeAnalysis()
        return best.value
    }

    private final class Best: NSObject, SNResultsObserving {
        var value = 0.0
        func request(_ request: SNRequest, didProduce result: SNResult) {
            guard let sounds = result as? SNClassificationResult else { return }
            value = max(value, sounds.classification(forIdentifier: "speech")?.confidence ?? 0)
        }
    }
}

/// Conta da quanto non si sente parlare, una finestra ogni cinque secondi.
@available(iOS 16.0, macOS 13.0, *)
nonisolated struct SilenceWatch {
    /// Fra un passaggio e l'altro chi risponde ci mette qualche secondo: sotto
    /// questo tempo e' una pausa, non la fine.
    static let limit = 30.0
    private var window: [Float] = []
    private var seconds = 0.0
    private var quiet = 0.0

    mutating func isOver(after chunk: PCMChunk) -> Bool {
        let length = Double(chunk.samples.count) / chunk.sampleRate
        seconds += length
        quiet += length
        guard seconds >= 3.3 else { return false }
        window += chunk.samples
        guard seconds >= 5 else { return false }
        if SpeechEar.speech(in: window, rate: chunk.sampleRate) >= 0.3 { quiet = 0 }
        window = []
        seconds = 0
        return quiet >= Self.limit
    }
}

/// Un ricevitore durante la ricerca. Chi vince viene adottato da `LiveRadio`:
/// da li' audio ed eventi passano da `audio` ed `events` senza ricollegarsi.
@available(iOS 16.0, macOS 13.0, *)
actor HuntLine {
    nonisolated let listener: KiwiListener
    nonisolated let audio: AsyncStream<PCMChunk>
    nonisolated let events: AsyncStream<LiveEvent>
    /// Solo in CB. Durante la ricerca lascia passare tutto e intanto impara il
    /// rumore di fondo: chi adotta il ricevitore lo trova gia' tarato.
    nonisolated let squelch: Squelch?
    private let audioSink: AsyncStream<PCMChunk>.Continuation
    private let eventSink: AsyncStream<LiveEvent>.Continuation

    private var finder: VoiceFinder?
    private var heard: [Float]?
    private var rate = 12_000.0
    private var online = false
    private var gone = false
    /// Il ricevitore da' l'audio ma non la cascata: i posti per lo spettro sono
    /// meno di quelli per ascoltare.
    private(set) var isBlind = false
    private var meter: Double?
    private var adopted = false
    private var onSweep: (@Sendable (SpectrumSweep, Tuning) -> Void)?
    private var tuned: Tuning
    private let hasChannels: Bool

    init(receiver: KiwiReceiver, bands: [PhoneBand]) {
        tuned = bands[0].middle
        hasChannels = bands.contains { !$0.channels.isEmpty }
        squelch = hasChannels ? Squelch(enabled: false) : nil
        listener = KiwiListener(receiver: receiver, tuning: bands[0].middle, squelch: squelch, spectrumZoom: PhoneBand.zoom)
        (audio, audioSink) = AsyncStream.makeStream(of: PCMChunk.self, bufferingPolicy: .bufferingNewest(32))
        (events, eventSink) = AsyncStream.makeStream(of: LiveEvent.self, bufferingPolicy: .bufferingNewest(128))
    }

    /// La prima voce su questo ricevitore, nil se non ce n'e'.
    func search(_ bands: [PhoneBand], skipping: [Int], watch: @escaping @Sendable (SpectrumSweep, Tuning) -> Void) async -> Tuning? {
        onSweep = watch
        Task { for await chunk in listener.audio { self.take(chunk) }; self.audioSink.finish() }
        Task { for await event in listener.events { self.take(event) }; self.eventSink.finish() }
        await listener.connect()
        for band in bands {
            finder = VoiceFinder(band: band)
            tuned = band.middle
            await listener.tune(band.middle, zoom: PhoneBand.zoom)
            // Il rifiuto della cascata puo' arrivare prima che si apra l'audio: senza audio non si sa ancora niente.
            let seen = await wait(7, until: { self.isBlind && self.online || self.finder.map { $0.rowCount >= PhoneBand.rows } ?? false })
            if hasChannels, online, !gone, !seen || isBlind {
                isBlind = true
                return await searchByMeter(bands, skipping: skipping)
            }
            guard seen else { return nil }
            let voices = (finder?.voices() ?? []).filter { v in !skipping.contains { abs($0 - v.tuning.hz) < 2000 } }
            for voice in voices.prefix(band.channels.isEmpty ? 5 : 6) {
                guard !Task.isCancelled, !gone else { return nil }
                if let good = await confirm(voice.tuning) { return good }
            }
        }
        return nil
    }

    /// Senza cascata, come lo SCAN di un baracchino: un attimo su ogni canale CB
    /// a leggere l'S-meter, poi si ascoltano i piu' forti. Sulle altre bande i
    /// punti da provare sarebbero troppi.
    private func searchByMeter(_ bands: [PhoneBand], skipping: [Int]) async -> Tuning? {
        let channels = bands.flatMap(\.channels).filter { !skipping.contains($0) }
        var levels: [(hz: Int, dBm: Double)] = []
        for hz in channels {
            guard !Task.isCancelled, !gone else { return nil }
            tuned = CitizensBand.tuning(hz: hz, emission: .am)
            await listener.tune(tuned)
            // La prima lettura dopo il cambio e' ancora del canale di prima.
            try? await Task.sleep(for: .milliseconds(320))
            meter = nil
            guard await wait(2, until: { self.meter != nil }), let meter else { return nil }
            levels.append((hz, meter))
        }
        guard !levels.isEmpty else { return nil }
        let floor = levels.map(\.dBm).sorted()[levels.count / 3]
        for busy in levels.filter({ $0.dBm > floor + 6 }).sorted(by: { $0.dBm > $1.dBm }).prefix(4) {
            let last: Emission = (CitizensBand.channel(at: busy.hz) ?? 0) >= 36 ? .lsb : .fm
            for mode in [Emission.am, last] {
                guard !Task.isCancelled, !gone else { return nil }
                if let good = await confirm(CitizensBand.tuning(hz: busy.hz, emission: mode)) { return good }
            }
        }
        return nil
    }

    /// Si sintonizza e ascolta. Fra un passaggio e l'altro c'e' silenzio, quindi
    /// chi non ha ancora parlato ha un secondo turno.
    private func confirm(_ tuning: Tuning) async -> Tuning? {
        tuned = tuning
        await listener.tune(tuning, zoom: PhoneBand.zoom)
        // I pacchetti della sintonia di prima sono ancora per strada.
        try? await Task.sleep(for: .milliseconds(500))
        heard = []
        for seconds in [1.7, 3.2] {
            guard await wait(5, until: { Double(self.heard?.count ?? 0) >= self.rate * seconds }) else { return nil }
            let tail = Array((heard ?? []).suffix(Int(rate * 1.7)))
            let rate = rate
            let speech = await Task.detached(priority: .userInitiated) { SpeechEar.speech(in: tail, rate: rate) }.value
            if speech >= SpeechEar.speaking { return tuning }
            if speech < 0.15 { return nil }
        }
        return nil
    }

    private func wait(_ seconds: Double, until done: () -> Bool) async -> Bool {
        let end = ContinuousClock.now + .seconds(seconds)
        while !done() {
            guard !gone, !Task.isCancelled, ContinuousClock.now < end else { return false }
            try? await Task.sleep(for: .milliseconds(50))
        }
        return true
    }

    /// Da qui il ricevitore e' di `LiveRadio`: si riparte da quello che si e'
    /// appena sentito, cosi' la prima parola arriva subito.
    func adopt(zoom: Int) async {
        adopted = true
        onSweep = nil
        if let heard, !heard.isEmpty { audioSink.yield(PCMChunk(samples: heard.suffix(Int(rate * 1.5)), sampleRate: rate)) }
        heard = nil
        await listener.tune(tuned, zoom: zoom)
    }

    private func take(_ chunk: PCMChunk) {
        rate = chunk.sampleRate
        if adopted { audioSink.yield(chunk) } else { heard?.append(contentsOf: chunk.samples) }
    }

    private func take(_ event: LiveEvent) {
        switch event {
        case .link(.online): online = true
        case .link(.refused), .link(.dropped): gone = true
        case .spectrum(false): if hasChannels { isBlind = true } else { gone = true }
        case .signal(let dBm): meter = max(meter ?? -200, dBm)
        case .sweep(let sweep):
            finder?.add(sweep)
            onSweep?(sweep, tuned)
        default: break
        }
        if adopted { eventSink.yield(event) }
    }
}

@available(iOS 16.0, macOS 13.0, *)
nonisolated enum VoiceHunt {
    static let together = 3
    /// In CB si parla meno e molti ricevitori non rispondono: se ne provano di piu'.
    static let togetherCB = 5

    struct Found: Sendable {
        let line: HuntLine
        let tuning: Tuning
        let hasSpectrum: Bool
    }

    /// Quando parte ogni gruppo di ricevitori, in secondi. Chi apre Talky vuole
    /// sentire la gente vicina: lontano si va solo se li' intorno non parla nessuno.
    static let starts = [0.0, 5, 15]

    /// Prima i ricevitori vicini, poi quelli dove a quest'ora si parla di piu':
    /// di notte in Asia e' giorno in Europa. Un gruppo parte anche se quello
    /// prima sta ancora cercando. Nil se non parla nessuno.
    static func find(on ground: HuntGround = .amateur, among waves: [[KiwiReceiver]], skipping: [Int],
                     watch: @escaping @Sendable (KiwiReceiver, SpectrumSweep, Tuning) -> Void) async -> Found? {
        let (results, sink) = AsyncStream.makeStream(of: Found?.self)
        // Fuori da un gruppo: quello aspetterebbe anche i ricevitori che non
        // rispondono, dieci secondi di silenzio con la voce gia' trovata.
        var searches: [Task<Void, Never>] = []
        for (turn, wave) in waves.enumerated() {
            for (place, receiver) in wave.enumerated() {
                searches.append(Task {
                    if turn > 0 { try? await Task.sleep(for: .seconds(starts[min(turn, starts.count - 1)])) }
                    let found = Task.isCancelled ? nil : await search(receiver, on: ground, startingAt: place, skipping: skipping, watch: watch)
                    if let found, case .terminated = sink.yield(found) {
                        // Arrivata seconda: il ricevitore si libera subito.
                        await found.line.listener.disconnect()
                    } else if found == nil {
                        sink.yield(nil)
                    }
                })
            }
        }
        let all = searches
        return await withTaskCancellationHandler {
            var pending = all.count
            for await found in results {
                pending -= 1
                if let found {
                    sink.finish()
                    all.forEach { $0.cancel() }
                    // Trovate nello stesso istante: restano in coda, si chiudono.
                    Task { for await late in results { await late?.line.listener.disconnect() } }
                    return found
                }
                if pending == 0 { break }
            }
            sink.finish()
            return nil
        } onCancel: {
            all.forEach { $0.cancel() }
            sink.finish()
        }
    }

    private static func search(_ receiver: KiwiReceiver, on ground: HuntGround, startingAt place: Int, skipping: [Int],
                               watch: @escaping @Sendable (KiwiReceiver, SpectrumSweep, Tuning) -> Void) async -> Found? {
        var bands = ground.bands(latitude: receiver.latitude, longitude: receiver.longitude)
        if ground == .citizens {
            // Ognuno comincia da un pezzo diverso: insieme coprono subito tutta la CB.
            let first = place % bands.count
            bands = Array(bands[first...] + bands[..<first])
        }
        let line = HuntLine(receiver: receiver, bands: bands)
        if let tuning = await line.search(bands, skipping: skipping, watch: { watch(receiver, $0, $1) }), !Task.isCancelled {
            return Found(line: line, tuning: tuning, hasSpectrum: await !line.isBlind)
        }
        await line.listener.disconnect()
        return nil
    }
}
