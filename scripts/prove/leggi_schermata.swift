// Legge il testo di una schermata con Vision e lo stampa, una riga per blocco.
// Serve a prova_lingue.sh per dire se l'app e' partita nella lingua giusta
// senza guardare le immagini a una a una.
//
// Uso: xcrun swift leggi_schermata.swift <immagine.png> <lingua> [lingua...]
// Le lingue sono quelle di Vision (it-IT, ja-JP, zh-Hans, th-TH, ...).

import AppKit
import Foundation
import Vision

let argomenti = CommandLine.arguments
guard argomenti.count >= 3,
      let immagine = NSImage(contentsOfFile: argomenti[1]),
      let cg = immagine.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write("uso: leggi_schermata.swift <png> <lingua>...\n".data(using: .utf8)!)
    exit(2)
}

let richiesta = VNRecognizeTextRequest()
richiesta.recognitionLevel = .accurate
richiesta.usesLanguageCorrection = false
let disponibili = (try? richiesta.supportedRecognitionLanguages()) ?? []
// Una lingua che Vision non conosce (malese, indonesiano) si legge con
// l'inglese: l'alfabeto e' lo stesso, al confronto bastano le lettere.
let chieste = argomenti.dropFirst(2).filter { disponibili.contains($0) }
richiesta.recognitionLanguages = chieste.isEmpty ? ["en-US"] : Array(chieste)

try VNImageRequestHandler(cgImage: cg).perform([richiesta])
for riga in richiesta.results ?? [] {
    if let testo = riga.topCandidates(1).first?.string { print(testo) }
}
