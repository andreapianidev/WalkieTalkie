//creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - altoparlante_polso.swift
//  L'altoparlante del Watch quando il motore si ferma a meta' messaggio (telefonata, cuffie).
//  Dal 27 `play()` a motore fermo non chiude piu' l'app: quella caduta qui non si puo' rifare.
//  prova_altoparlante_polso.sh lo attacca in fondo a WristTalk.swift, cosi' vede le parti private.

/// Sul Mac AVAudioSession non c'e': qui basta che dica sempre di si'.
final class AVAudioSession {
    enum Category { case playAndRecord }
    enum Mode { case `default` }
    enum Policy { case `default` }
    enum Option { case notifyOthersOnDeactivation }
    nonisolated(unsafe) static let shared = AVAudioSession()
    static func sharedInstance() -> AVAudioSession { shared }
    func setCategory(_: Category, mode: Mode, policy: Policy) throws {}
    func setActive(_: Bool, options: Option? = nil) throws {}
}

extension WristTalk {
    func muto() { mouth.mainMixerNode.outputVolume = 0 }
    func fermaIlMotore() { queue.sync { mouth.stop() } }
    var suona: Bool { queue.sync { mouth.isRunning && player.isPlaying } }
    /// Il motore cade proprio fra il controllo e `play`.
    func partitoDaFermo() -> Bool { queue.sync { mouth.stop(); player.stop(); player.playIfRunning(); return player.isPlaying } }
}

@main struct Prova {
    static func check(_ ok: Bool, _ what: String) { print(ok ? "OK  " : "NO  ", what); if !ok { exit(1) } }

    static func main() {
        let polso = WristTalk()
        polso.muto()
        let pezzo = WristVoice.pack((0 ..< WristVoice.packetFrames).map { 0.3 * sinf(2 * .pi * 440 * Float($0) / 16_000) })
        func parla(_ n: Int) { for _ in 0 ..< n { polso.play(pezzo); usleep(60_000) } }

        parla(8)
        check(polso.suona, "il messaggio suona")
        polso.fermaIlMotore()
        parla(8)
        check(polso.suona, "motore fermato a meta': il resto del messaggio si sente")
        check(!polso.partitoDaFermo(), "motore fermo: non parte")
    }
}
