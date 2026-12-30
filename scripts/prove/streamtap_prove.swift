//creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - streamtap_prove.swift
// Accende e spegne lo spettro di una radio HLS centinaia di volte, a ogni distanza fra 0 e 20 ms.
import Foundation

let url = URL(string: CommandLine.arguments[1])!
let giri = 600
for giro in 0 ..< giri {
    let tap = StreamTap(url: url, bands: SoundBands())
    tap.start()
    usleep(UInt32(giro % 60) * 333)
    tap.stop()
}
// Le sessioni si chiudono dopo l'ultimo giro HLS: se una solleva, succede qui.
Thread.sleep(forTimeInterval: 2)
print("OK   \(giri) accensioni e spegnimenti, nessuna chiusura")
