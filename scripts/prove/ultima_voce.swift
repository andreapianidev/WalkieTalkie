//creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - ultima_voce.swift
// Il riascolto dell'ultimo messaggio, muto: formati, durata, fine da sola, tocchi per sbaglio.
import AVFoundation

enum Tour { static func text(_ key: String) -> String { key } }

func controlla(_ ok: Bool, _ cosa: String) {
    print(ok ? "OK   \(cosa)" : "NO   \(cosa)")
    if !ok { exit(1) }
}
func attendi(_ s: Double) { RunLoop.main.run(until: Date() + s) }

let voce = LastVoice.shared
let float = Data(count: 48_000 * 4), pcm16 = Data(count: 48_000 * 2)

voce.keep(Data(count: 4_800), float: false, from: "Nessuno")
controlla(voce.talker == nil, "un tocco di 0,05 s non si tiene")
for (dati, eFloat, nome) in [(float, true, "iPhone"), (pcm16, false, "Android")] {
    voce.keep(dati, float: eFloat, from: nome)
    let durata = (try? AVAudioPlayer(data: voce.wav))?.duration ?? 0
    controlla(voce.talker == nome && abs(durata - 1) < 0.01, "\(nome): un secondo resta un secondo (\(durata))")
    voce.toggle()
    controlla(voce.isPlaying, "\(nome): suona")
    attendi(2.5)
    controlla(!voce.isPlaying, "\(nome): finisce da solo")
}
voce.keep(Data(count: 4_800), float: false, from: "Nessuno")
controlla(voce.talker == "Android", "un tocco per sbaglio non cancella il messaggio di prima")
voce.toggle(); voce.toggle()
controlla(!voce.isPlaying, "il secondo tocco ferma")
voce.toggle(); voce.keep(float, float: true, from: "Altro")
controlla(!voce.isPlaying && voce.talker == "Altro", "un messaggio nuovo ferma il riascolto")
