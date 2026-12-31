//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - WristTalk.swift
//  TalkyWatch
//
//  Le stanze private dal polso: si parla nel microfono del Watch e si sente
//  dal suo altoparlante. Alla stanza e' collegato l'iPhone, che puo' restare
//  in tasca: qui si registra, si suona e si passa la voce con WristVoice.

@preconcurrency import AVFoundation
import Foundation

/// Microfono e altoparlante del Watch, uno alla volta come in ogni walkie.
nonisolated final class WristTalk: @unchecked Sendable {
    private let queue = DispatchQueue(label: "talky wrist audio", qos: .userInteractive)
    private let wire = AVAudioFormat(standardFormatWithSampleRate: WristVoice.rate, channels: 1)!

    private let ear = AVAudioEngine()
    private var converter: AVAudioConverter?
    private var spoken: [Float] = []
    private var onVoice: ((Data) -> Void)?
    private var recorded = 0
    private var heardSound = false

    private let mouth = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private var waiting: [AVAudioPCMBuffer] = []
    private var queued = 0
    private var arrivals = 0

    #if DEBUG
    private let meter = WristMeter("dalla stanza")
    private let sentMeter = WristMeter("dal Watch, partiti")
    private var tone: DispatchSourceTimer?
    #endif

    init() {
        mouth.attach(player)
        mouth.connect(player, to: mouth.mainMixerNode, format: wire)
        // Muto nel simulatore, come LivePlayer.
        #if targetEnvironment(simulator)
        mouth.mainMixerNode.outputVolume = 0
        #endif
    }

    // MARK: parlare

    /// `packet` riceve 120 ms di voce alla volta. Falso se il microfono non parte.
    func startMic(_ packet: @escaping (Data) -> Void) -> Bool {
        queue.sync {
            hush()
            guard takeSession() else { return false }
            #if DEBUG
            if ShotMode.tone { return startTone(packet) }
            #endif
            let input = ear.inputNode
            let format = input.inputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0,
                  let converter = AVAudioConverter(from: format, to: wire) else {
                Faults.shared.report(.micFailed, "no input")
                return false
            }
            self.converter = converter
            spoken = []
            recorded = 0
            heardSound = false
            onVoice = packet
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                self?.queue.async { self?.ingest(buffer) }
            }
            ear.prepare()
            do {
                try ear.start()
                return true
            } catch {
                Faults.shared.report(.micFailed, "engine", error)
                input.removeTap(onBus: 0)
                onVoice = nil
                return false
            }
        }
    }

    /// Spegne il microfono dopo aver mandato anche l'ultimo pezzo.
    func stopMic() {
        queue.sync {
            guard onVoice != nil else { return }
            #if DEBUG
            if let tone {
                tone.cancel()
                self.tone = nil
                onVoice = nil
                return
            }
            #endif
            ear.inputNode.removeTap(onBus: 0)
            ear.stop()
            if !spoken.isEmpty { onVoice?(WristVoice.pack(spoken)) }
            spoken = []
            onVoice = nil
            if recorded > Int(WristVoice.rate), !heardSound { Faults.shared.report(.micSilent, "room") }
        }
    }

    #if DEBUG
    private func startTone(_ packet: @escaping (Data) -> Void) -> Bool {
        onVoice = packet
        var frame = 0
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 0.12, repeating: 0.12, leeway: .milliseconds(5))
        timer.setEventHandler { [sentMeter] in
            let voice = (frame ..< frame + WristVoice.packetFrames).map { 0.4 * sinf(2 * .pi * 440 * Float($0 % 16_000) / 16_000) }
            frame += WristVoice.packetFrames
            packet(WristVoice.pack(voice))
            sentMeter.add(voice)
        }
        timer.resume()
        tone = timer
        return true
    }
    #endif

    private func ingest(_ buffer: AVAudioPCMBuffer) {
        guard let converter, let onVoice,
              let out = AVAudioPCMBuffer(pcmFormat: wire, frameCapacity: AVAudioFrameCount(
                Double(buffer.frameLength) * WristVoice.rate / buffer.format.sampleRate) + 64) else { return }
        var given = false
        converter.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        guard let voice = out.floatChannelData?[0] else { return }
        let fresh = UnsafeBufferPointer(start: voice, count: Int(out.frameLength))
        spoken += fresh
        recorded += fresh.count
        if !heardSound { heardSound = fresh.contains { $0 != 0 } }
        while spoken.count >= WristVoice.packetFrames {
            onVoice(WristVoice.pack(spoken.prefix(WristVoice.packetFrames)))
            spoken.removeFirst(WristVoice.packetFrames)
        }
    }

    // MARK: sentire

    func play(_ voice: Data) {
        queue.async { [self] in
            guard onVoice == nil, let buffer = AVAudioPCMBuffer(pcmFormat: wire, frameCapacity: AVAudioFrameCount(voice.count)),
                  !voice.isEmpty else { return }
            let samples = WristVoice.unpack(voice)
            #if DEBUG
            if ShotMode.tone { meter.add(samples) }
            #endif
            buffer.frameLength = AVAudioFrameCount(samples.count)
            samples.withUnsafeBufferPointer { buffer.floatChannelData![0].update(from: $0.baseAddress!, count: $0.count) }
            if !mouth.isRunning {
                guard takeSession() else { return }
                mouth.prepare()
                do {
                    try mouth.start()
                } catch {
                    Faults.shared.report(.voiceNotPlayed, "room", error)
                    return
                }
            }
            arrivals += 1
            let mine = arrivals
            if queued > 0 {
                schedule(buffer)
            } else {
                // Un cuscino all'inizio di ogni passaggio: il Bluetooth consegna a scatti.
                waiting.append(buffer)
                if waiting.count >= 3 { release() }
            }
            queue.asyncAfter(deadline: .now() + 0.3) { [weak self] in
                if let self, arrivals == mine { release() }
            }
            queue.asyncAfter(deadline: .now() + 4) { [weak self] in
                if let self, arrivals == mine, onVoice == nil { letGo() }
            }
        }
    }

    /// La pagina non e' piu' davanti: silenzio, e l'audio torna libero.
    func stop() {
        stopMic()
        queue.async { [self] in letGo() }
    }

    private func release() {
        guard !waiting.isEmpty, mouth.isRunning else { return }
        waiting.forEach(schedule)
        waiting = []
        if !player.isPlaying { player.playIfRunning() }
        #if DEBUG
        if ShotMode.tone { WristMeter.log.notice("altoparlante: \(self.player.isPlaying && self.mouth.isRunning ? "suona" : "MUTO")") }
        #endif
    }

    private func schedule(_ buffer: AVAudioPCMBuffer) {
        queued += 1
        player.scheduleBuffer(buffer, completionCallbackType: .dataConsumed) { [weak self] _ in
            self?.queue.async { if let self { self.queued = max(0, self.queued - 1) } }
        }
    }

    private func hush() {
        guard mouth.isRunning else { return }
        player.stop()
        mouth.stop()
        waiting = []
        queued = 0
    }

    private func letGo() {
        let wasOn = mouth.isRunning
        hush()
        if wasOn { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    }

    private func takeSession() -> Bool {
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, policy: .default)
            try session.setActive(true)
            return true
        } catch {
            Faults.shared.report(.micFailed, "session", error)
            return false
        }
    }
}

private extension AVAudioPlayerNode {
    /// Come in MicTap.swift, che il Watch non compila: a motore fermo `play()` chiude l'app.
    nonisolated func playIfRunning() {
        guard engine?.isRunning == true else { return }
        if #available(watchOS 27.0, macOS 27.0, *) { try? playAudio() } else { play() }
    }
}
