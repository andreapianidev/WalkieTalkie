//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - stanza_guidata.swift
//  La guida della stanza vuota (RoomGuide) disegnata sul Mac, larga come un
//  iPhone SE, con i colori di iPhone e del Mac. Esce con errore se una riga
//  resta la chiave o se l'invito non porta alla pagina col codice.

import AppKit
import SwiftUI

@main
struct StanzaGuidata {
    @MainActor static func main() {
        let ambiente = ProcessInfo.processInfo.environment
        let cartella = URL(fileURLWithPath: ambiente["USCITA"]!), nome = ambiente["NOME"]!
        NSApplication.shared.setActivationPolicy(.prohibited)
        let stanza = TalkyRoom(code: "K7P2-QX9A")!
        let invito = RoomGuide.invite(stanza)
        let chiavi = ["guide_title", "guide_invite", "guide_join", "guide_talk", "guide_watch", "guide_send", "guide_invite_text"]
        guard chiavi.allSatisfy({ Tour.text($0) != $0 }), !invito.contains("%"), invito.contains("K7P2-QX9A"),
              invito.contains("https://www.andreapiani.com/talky/room/#K7P2QX9A ") else {
            print("\(nome): NON va, \(invito)")
            exit(1)
        }
        let giallo = Color(red: 1, green: 0.84, blue: 0)
        let viste = HStack(alignment: .top, spacing: 0) {
            RoomGuide(room: stanza, hasWatch: true, ink: .black, accent: .black, onAccent: giallo).padding(12).background(giallo)
            RoomGuide(room: stanza, hasWatch: false, ink: .white, accent: giallo, onAccent: .black).padding(12).background(Color.black)
        }
        .frame(width: 750)
        let ospite = NSHostingView(rootView: viste)
        ospite.frame = CGRect(origin: .zero, size: ospite.fittingSize)
        let immagine = ospite.bitmapImageRepForCachingDisplay(in: ospite.bounds)!
        ospite.cacheDisplay(in: ospite.bounds, to: immagine)
        try! immagine.representation(using: .png, properties: [:])!.write(to: cartella.appendingPathComponent("\(nome).png"))
        print("\(nome): alta \(Int(ospite.bounds.height)), \(invito)")
    }
}
