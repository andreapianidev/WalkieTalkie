import AVFoundation

// Il crash "Input HW format and tap format not matching" (iPhone 4.2.1 e 4.3) e la voce a velocita' sbagliata.
// Con l'argomento "rotto" apre il tap come faceva l'app quando i due formati non coincidono: deve morire.
let engine = AVAudioEngine(), input = engine.inputNode
guard let mic = input.micFormat else { print("nessun microfono"); exit(2) }
print("microfono \(mic.sampleRate) Hz, \(mic.channelCount) canali")

if CommandLine.arguments.contains("rotto") {
    let wrong = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: mic.sampleRate == 24_000 ? 48_000 : 24_000,
                              channels: mic.channelCount, interleaved: false)!
    input.installTap(onBus: 0, bufferSize: 1024, format: wrong) { _, _ in }
    print("non e' morto"); exit(0)
}

var failures = 0
func check(_ ok: Bool, _ what: String) { print(ok ? "OK     " : "FALLITO", what); if !ok { failures += 1 } }

do { try input.tapMic(format: mic) { _, _ in }; check(true, "tap col formato del microfono") }
catch { check(false, "tap col formato del microfono: \(error)") }
if #available(macOS 27.0, *) {
    let wrong = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: mic.sampleRate == 24_000 ? 48_000 : 24_000,
                              channels: mic.channelCount, interleaved: false)!
    do { try input.tapMic(format: wrong) { _, _ in }; check(false, "formato sbagliato accettato") }
    catch { check(true, "formato sbagliato: errore, non chiusura") }
}
input.removeTap(onBus: 0)

// Un secondo di La a 440 Hz da ogni microfono: deve uscire un secondo a 48 kHz, ancora a 440 Hz.
for (rate, channels) in [(16_000.0, 1), (24_000, 1), (44_100, 1), (48_000, 1), (44_100, 2)] {
    let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: rate,
                               channels: AVAudioChannelCount(channels), interleaved: false)!
    let resampler = VoiceResampler()
    var out = Data(), n = 0
    while n < Int(rate) {
        let frames = min(1024, Int(rate) - n)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)!
        buffer.frameLength = AVAudioFrameCount(frames)
        for c in 0..<channels { for i in 0..<frames {
            buffer.floatChannelData![c][i] = Float(sin(2 * .pi * 440 * Double(n + i) / rate)) * 0.5
        } }
        out.append(resampler.pcm(from: buffer)); n += frames
    }
    let samples = out.withUnsafeBytes { Array($0.bindMemory(to: Float32.self)) }
    let crossings = zip(samples, samples.dropFirst()).filter { $0 < 0 && $1 >= 0 }.count
    let seconds = Double(samples.count) / 48_000, hz = Double(crossings) / seconds
    check(abs(seconds - 1) < 0.02 && abs(hz - 440) < 5,
          "\(Int(rate)) Hz x\(channels): \(String(format: "%.3f s, %.0f Hz", seconds, hz))")
}
exit(failures == 0 ? 0 : 1)
