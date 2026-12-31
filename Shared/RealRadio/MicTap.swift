import AVFoundation

nonisolated enum MicProblem: Int, Error {
    case noInput = 1, noEncoder
}

extension AVAudioInputNode {
    /// Quello che il microfono produce adesso. `outputFormat` puo' restare a 48 kHz mentre l'ingresso
    /// vero lavora a 16 o 24 kHz (cuffie Bluetooth) o a 44,1: aprire il tap con quello chiude l'app.
    nonisolated var micFormat: AVAudioFormat? {
        let format = inputFormat(forBus: 0)
        return format.sampleRate > 0 && format.channelCount > 0 ? format : nil
    }

    /// Da iOS 27 un formato cambiato all'ultimo momento torna come errore invece di chiudere l'app.
    nonisolated func tapMic(format: AVAudioFormat, _ block: @escaping AVAudioNodeTapBlock) throws {
        removeTap(onBus: 0)
        if #available(iOS 27.0, macOS 27.0, *) {
            try __installTap(onBus: 0, bufferSize: 1024, format: format, error: (), block: block)
        } else {
            installTap(onBus: 0, bufferSize: 1024, format: format, block: block)
        }
    }
}

extension AVAudioPlayerNode {
    /// Falso se il motore e' fermo: cuffie staccate o uscita cambiata un attimo prima. Li' `play()` puo' chiudere l'app.
    @discardableResult
    nonisolated func playIfRunning() -> Bool {
        guard engine?.isRunning == true else { return false }
        if #available(iOS 27.0, macOS 27.0, *) { return (try? playAudio()) != nil }
        play()
        return true
    }
}

/// Quanto dura al massimo un messaggio del walkie, uguale su iPhone, Mac e Android
/// (`TalkyProtocol.MAX_MESSAGE_BYTES`). Chi registra si ferma qui e manda; chi riceve,
/// riascolta o fa da ponte ne tiene altrettanto, cosi' arriva sempre intero.
nonisolated enum VoiceMessage {
    static let longest: Double = 120
    static let pcm16Bytes = Int(longest * VoiceResampler.rate) * 2
    static let floatBytes = pcm16Bytes * 2

    /// Il PCM16 nei frame che ogni Talky accetta. `size` e' pari: un campione non si spezza.
    static func frames(_ pcm16: Data, size: Int) -> [Data] {
        stride(from: 0, to: pcm16.count, by: size).map { Data(pcm16.dropFirst($0).prefix(size)) }
    }
}

/// La voce registrata: il microfono la scrive dal suo thread mentre il principale la prende o la butta.
nonisolated final class PCMAccumulator: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()
    private let maxBytes: Int

    init(seconds: Double = .infinity) {
        maxBytes = seconds.isFinite ? Int(VoiceResampler.rate * seconds) * MemoryLayout<Float32>.size : .max
    }

    func reset() { lock.withLock { data = Data() } }

    func append(_ chunk: Data) {
        lock.withLock {
            if data.count < maxBytes { data.append(chunk.prefix(maxBytes - data.count)) }
        }
    }

    func drain() -> Data {
        lock.withLock {
            defer { data = Data() }
            return data
        }
    }
}

/// La voce come viaggia fra i telefoni: Float32 mono a 48 kHz, qualunque sia il microfono.
nonisolated final class VoiceResampler {
    static let rate: Double = 48_000
    private let wire = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate, channels: 1, interleaved: false)!
    private var converter: AVAudioConverter?

    func pcm(from buffer: AVAudioPCMBuffer) -> Data {
        if converter?.inputFormat != buffer.format { converter = AVAudioConverter(from: buffer.format, to: wire) }
        let room = AVAudioFrameCount(Double(buffer.frameLength) * Self.rate / buffer.format.sampleRate) + 64
        guard buffer.frameLength > 0, let converter,
              let out = AVAudioPCMBuffer(pcmFormat: wire, frameCapacity: room) else { return Data() }
        var given = false
        converter.convert(to: out, error: nil) { _, status in
            status.pointee = given ? .noDataNow : .haveData
            defer { given = true }
            return given ? nil : buffer
        }
        guard let voice = out.floatChannelData?[0] else { return Data() }
        return Data(bytes: voice, count: Int(out.frameLength) * MemoryLayout<Float32>.size)
    }
}
