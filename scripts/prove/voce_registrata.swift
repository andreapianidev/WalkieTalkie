// La voce dal microfono al filo: scritta e presa da due thread insieme, e un messaggio lungo intero a pezzi.
import AVFoundation

func check(_ ok: Bool, _ what: String) { print(ok ? "OK  " : "NO  ", what); if !ok { exit(1) } }

@main struct Prova {
    static func main() {
        let voice = PCMAccumulator()
        let chunk = Data(repeating: 7, count: 4096)
        let done = DispatchGroup()
        var taken = 0
        DispatchQueue.global().async(group: done) { for _ in 0 ..< 40_000 { voice.append(chunk) } }
        while done.wait(timeout: .now()) == .timedOut { taken += voice.drain().count }
        taken += voice.drain().count
        check(taken == 40_000 * 4096, "40.000 scritture e prelievi insieme: nessun byte perso")

        let short = PCMAccumulator(seconds: 1)
        for _ in 0 ..< 100 { short.append(chunk) }
        check(short.drain().count == 48_000 * 4, "il limite di durata taglia al secondo giusto")

        let limit = 1024 * 1024
        for seconds in [1, 10, 11, 30, 120] {
            let pcm = Data((0 ..< seconds * 96_000).map { UInt8(truncatingIfNeeded: $0 &* 31) })
            let parts = VoiceMessage.frames(pcm, size: limit)
            check(parts.reduce(Data(), +) == pcm && parts.allSatisfy { $0.count <= limit && $0.count % 2 == 0 },
                  "\(seconds) s: \(parts.count) pezzi, tutto l'audio")
        }

        let engine = AVAudioEngine(), player = AVAudioPlayerNode()
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: nil)
        check(!player.playIfRunning(), "motore fermo: non si suona e non si chiude")
    }
}
