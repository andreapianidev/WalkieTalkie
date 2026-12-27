//creato da Andrea Piani - 27/12/26 - https://www.andreapiani.com - guida_bande.swift
//  Disegna sul Mac ogni pagina della guida alle bande e ogni stato della
//  ricerca di una voce. Le viste sono quelle dell'app; di finto c'e' solo la
//  radio, che dice di essere nello stato da disegnare.

import AppKit
import SwiftUI

enum Tour {
    static func text(_ key: String) -> String { Bundle.main.localizedString(forKey: key, value: nil, table: "Tour") }
}

@MainActor final class LiveRadio: ObservableObject {
    static let shared = LiveRadio()
    enum Band: String, Identifiable { case hf, cb, poc; var id: Self { self } }
    enum Hunt { case searching, voice, weather, nothing }
    @Published var hunt: Hunt?
    var huntGround = HuntGround.citizens
    var state = LinkState.online
    var cbChannel: Int? = 19
    var receiverKm: Int? = 389
    let tuning = CitizensBand.tuning(hz: 27_185_000, emission: .am)
    func findVoice(on ground: HuntGround = .amateur) {}
}

@main
struct GuidaBande {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let ambiente = ProcessInfo.processInfo.environment
        let cartella = URL(fileURLWithPath: ambiente["USCITA"]!), nome = ambiente["NOME"]!
        let misura = ambiente["MISURA"]!.split(separator: "x").compactMap { Double($0) }
        let scuro = ambiente["SCURO"] == "1"
        let ink: Color = scuro ? .white : .black, paper = scuro ? Color(white: 0.2) : Color(red: 1, green: 0.84, blue: 0)
        let verso: LayoutDirection = nome == "ar" ? .rightToLeft : .leftToRight

        func disegna(_ titolo: String, _ vista: some View, larghezza: Double, altezza: Double?) {
            let ospite = NSHostingView(rootView: vista.frame(width: larghezza).environment(\.layoutDirection, verso).environment(\.colorScheme, scuro ? .dark : .light))
            ospite.frame = CGRect(x: 0, y: 0, width: larghezza, height: altezza ?? ospite.fittingSize.height)
            let finestra = NSWindow(contentRect: ospite.frame.offsetBy(dx: -4000, dy: -4000), styleMask: .borderless, backing: .buffered, defer: false)
            finestra.contentView = ospite
            ospite.layoutSubtreeIfNeeded()
            RunLoop.main.run(until: Date().addingTimeInterval(0.12))
            guard let immagine = ospite.bitmapImageRepForCachingDisplay(in: ospite.bounds) else { exit(1) }
            ospite.cacheDisplay(in: ospite.bounds, to: immagine)
            try? immagine.representation(using: .png, properties: [:])?.write(to: cartella.appendingPathComponent("\(nome)-\(titolo).png"))
        }

        for band in [LiveRadio.Band.hf, .cb, .poc] {
            for i in BandGuidePage.all(for: band).indices {
                disegna("\(band.rawValue)-\(i + 1)",
                        BandGuide(band: band, ink: ink, paper: paper, onStart: {}, onClose: {}, index: i).background(paper),
                        larghezza: misura[0], altezza: misura[1])
            }
        }
        for ground in [HuntGround.citizens, .amateur] {
            for (n, stato) in [LiveRadio.Hunt.searching, .voice, .weather, .nothing].enumerated() where ground == .amateur || stato != .weather {
                LiveRadio.shared.huntGround = ground
                LiveRadio.shared.hunt = stato
                disegna("ricerca-\(ground == .citizens ? "cb" : "hf")-\(n + 1)", HuntCard().padding(12).background(paper), larghezza: misura[0], altezza: nil)
            }
        }
        if let scene = ambiente["SCENE"] {
            // Ogni scena in sei momenti, per vedere il movimento.
            for scena in BandScene.allCases {
                let film = HStack(spacing: 4) { ForEach(0 ..< 6) { BandDrawing(scene: scena, time: Double($0) + 0.4).frame(width: 320) } }
                disegna("scena-\(scena.rawValue)", film.padding(4), larghezza: 1960, altezza: 208)
            }
            _ = scene
        }
        print("\(nome): fatto")
    }
}
