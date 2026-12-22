import AVFoundation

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
