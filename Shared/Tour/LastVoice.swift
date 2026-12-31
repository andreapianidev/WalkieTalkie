//creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - LastVoice.swift
import AVFoundation
import Combine
import SwiftUI

/// L'ultimo messaggio ricevuto dal walkie, da riascoltare. Sta solo in memoria e
/// sparisce chiudendo l'app: la voce degli altri non finisce mai su disco.
/// Tutto sul main.
final class LastVoice: NSObject, ObservableObject, AVAudioPlayerDelegate {
    static let shared = LastVoice()

    @Published private(set) var talker: String?
    @Published private(set) var isPlaying = false

    private(set) var wav = Data()
    private var player: AVAudioPlayer?

    /// Un tocco per sbaglio sul tasto non deve cancellare il messaggio vero di prima.
    static let shortest: TimeInterval = 0.4
    private static let rate = 48_000

    /// `pcm` e' mono a 48 kHz: Float32 fra iPhone, PCM16 da Mac e Android.
    func keep(_ pcm: Data, float: Bool, from talker: String) {
        let width = float ? 4 : 2
        guard Double(pcm.count) / Double(width * Self.rate) >= Self.shortest else { return }
        stop()
        wav = Self.header(bytes: pcm.count, float: float) + pcm
        self.talker = talker
    }

    func toggle() {
        guard !isPlaying else { return stop() }
        let player: AVAudioPlayer
        do { player = try AVAudioPlayer(data: wav) } catch { return Faults.shared.report(.voiceNotPlayed, "replay", error) }
        #if targetEnvironment(simulator)
        player.volume = 0
        #endif
        player.delegate = self
        self.player = player
        isPlaying = player.play()
        if !isPlaying { Faults.shared.report(.voiceNotPlayed, "replay") }
    }

    /// Anche quando arriva una voce dal vivo o si preme per parlare.
    func stop() {
        player?.stop()
        player = nil
        if isPlaying { isPlaying = false }
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { if self.player === player { self.stop() } }
    }

    private static func header(bytes: Int, float: Bool) -> Data {
        let width = float ? 4 : 2
        var data = Data("RIFF".utf8)
        func put<T: FixedWidthInteger>(_ value: T) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        put(UInt32(36 + bytes))
        data.append(Data("WAVEfmt ".utf8))
        put(UInt32(16))
        put(UInt16(float ? 3 : 1))
        put(UInt16(1))
        put(UInt32(rate))
        put(UInt32(rate * width))
        put(UInt16(width))
        put(UInt16(width * 8))
        data.append(Data("data".utf8))
        put(UInt32(bytes))
        return data
    }
}

/// Il contenuto del tasto: chi lo monta decide colori e forma.
struct LastVoiceLabel: View {
    let talker: String
    let isPlaying: Bool

    var body: some View {
        Label {
            Text(verbatim: "\(Tour.text("hear_again")) · \(talker)")
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        } icon: {
            Image(systemName: isPlaying ? "stop.fill" : "gobackward")
        }
    }
}
