// Aggiunto in coda a LivePlayer.swift da prova_passaggio_breve.sh, per leggerne la coda.

extension LivePlayer {
    var waiting: AVAudioFramePosition { queue.sync { holdingFrames } }
    var queued: AVAudioFramePosition { backlog.value }
}

@main enum ShortOver {
    static func main() async throws {
        let player = LivePlayer()
        player.setVolume(0)
        player.start()
        let packet = PCMChunk(samples: [Float](repeating: 0.1, count: 960), sampleRate: 48_000)
        var wrong = 0
        func check(_ ok: Bool, _ what: String) { print(ok ? "ok  " : "NO  ", what); if !ok { wrong += 1 } }

        for _ in 0 ..< 5 { player.play(packet) }
        check(player.waiting == 4800, "100 ms restano nel cuscino")
        try await Task.sleep(for: .milliseconds(320))
        check(player.waiting == 0, "senza altro audio il cuscino si svuota")
        try await Task.sleep(for: .milliseconds(600))
        check(player.queued == 0, "e viene suonato")

        for _ in 0 ..< 5 { player.play(packet) }
        try await Task.sleep(for: .milliseconds(150))
        player.play(packet)
        try await Task.sleep(for: .milliseconds(150))
        check(player.waiting == 5760, "se l'audio continua ad arrivare il cuscino aspetta")
        player.flush()
        try await Task.sleep(for: .milliseconds(300))
        check(player.waiting == 0 && player.queued == 0, "cambiato canale non suona niente di vecchio")

        for _ in 0 ..< 13 { player.play(packet) }
        check(player.waiting == 0 && player.queued > 0, "un passaggio normale parte a 250 ms")
        exit(wrong == 0 ? 0 : 1)
    }
}
