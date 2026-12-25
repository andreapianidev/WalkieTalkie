// Prova sul Mac del modo in cui MultipeerManager ferma e riavvia la ricerca.
// MultipeerConnectivity e Bonjour sono gli stessi di iOS, e qui gira senza
// simulatore. Lanciata da scripts/prove/prova_tentativi.sh.
//
//   swiftc scripts/prove/mc_riavvio.swift -o /tmp/mc_riavvio
//   /tmp/mc_riavvio riavvii      # 25 ricerche da capo con un browser nuovo ogni volta
//   /tmp/mc_riavvio invito       # invito dal browser che ha trovato il peer, gia' sostituito
//   /tmp/mc_riavvio stessoBrowser  # il difetto della 4.3 (167): di solito si chiude
//                                  # con _BrowserCancel -> CFRunLoopSourceInvalidate
//   /tmp/mc_riavvio smontato     # gestore distrutto a ricerca accesa, come MultipeerManager.deinit
//   /tmp/mc_riavvio smontatoVecchio  # il difetto 4.3-4.3.4: si chiude in objc_storeWeak
//   /tmp/mc_riavvio trattenuto   # ricerche fermate e tenute 5 s, come MultipeerManager.congeda
//   /tmp/mc_riavvio rilasciato   # il difetto fino alla 4.3.4: buttate subito, si chiude
//                                # con _MonitorCancel -> objc_loadWeak
//
// Esce con 0 se va, con altro codice (o un crash) se no.

import Foundation
import MultipeerConnectivity

let modo = CommandLine.arguments.dropFirst().first ?? "riavvii"
let servizio = "talky-prova"

final class Ascolto: NSObject, MCNearbyServiceBrowserDelegate, MCNearbyServiceAdvertiserDelegate {
    var trovato: ((MCNearbyServiceBrowser, MCPeerID) -> Void)?
    func browser(_ b: MCNearbyServiceBrowser, foundPeer p: MCPeerID, withDiscoveryInfo i: [String: String]?) {
        trovato?(b, p)
    }
    func browser(_ b: MCNearbyServiceBrowser, lostPeer p: MCPeerID) {}
    func advertiser(_ a: MCNearbyServiceAdvertiser, didReceiveInvitationFromPeer p: MCPeerID,
                    withContext c: Data?, invitationHandler h: @escaping (Bool, MCSession?) -> Void) {
        print("ok: invito arrivato da \(p.displayName)")
        h(false, nil)
        exit(0)
    }
}

let ascolto = Ascolto()
let io = MCPeerID(displayName: "io-\(getpid())")

func nuovoBrowser() -> MCNearbyServiceBrowser {
    let b = MCNearbyServiceBrowser(peer: io, serviceType: servizio)
    b.delegate = ascolto
    return b
}

// Fuori dallo switch: le variabili di un `case` sparirebbero prima che il run
// loop parta, e con loro annuncio e browser.
let altro = MCPeerID(displayName: "altro-\(getpid())")
var annuncio: MCNearbyServiceAdvertiser?
var sessione: MCSession?
var primo: MCNearbyServiceBrowser?
var secondo: MCNearbyServiceBrowser?

/// Tiene il browser come MultipeerManager e lo lascia nel deinit.
final class Gestore: NSObject, MCNearbyServiceBrowserDelegate {
    var browser: MCNearbyServiceBrowser
    let vecchio: Bool
    init(vecchio: Bool) {
        self.vecchio = vecchio
        browser = MCNearbyServiceBrowser(peer: io, serviceType: servizio)
        super.init()
        browser.delegate = self
        browser.startBrowsingForPeers()
    }
    deinit {
        browser.stopBrowsingForPeers()
        browser.delegate = nil
        if vecchio {
            browser = MCNearbyServiceBrowser(peer: io, serviceType: servizio)
            browser.delegate = self
        }
    }
    func browser(_ b: MCNearbyServiceBrowser, foundPeer p: MCPeerID, withDiscoveryInfo i: [String: String]?) {}
    func browser(_ b: MCNearbyServiceBrowser, lostPeer p: MCPeerID) {}
}
var gestore: Gestore?

func esci(_ codice: Int32, _ riga: String, dopo secondi: Double) {
    DispatchQueue.main.asyncAfter(deadline: .now() + secondi) { print(riga); exit(codice) }
}

switch modo {
case "riavvii", "stessoBrowser":
    // Come riavviaRicerca: si ferma, 0,4 s dopo si riparte.
    var browser = nuovoBrowser()
    browser.startBrowsingForPeers()
    var giri = 0
    func daCapo() {
        browser.stopBrowsingForPeers()
        if modo == "riavvii" {
            browser.delegate = nil
            browser = nuovoBrowser()
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            browser.startBrowsingForPeers()
            giri += 1
            if giri < 25 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { daCapo() }
            } else {
                esci(0, "ok: \(giri) ricerche da capo senza chiusure", dopo: 3)
            }
        }
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { daCapo() }

case "invito":
    annuncio = MCNearbyServiceAdvertiser(peer: altro, discoveryInfo: nil, serviceType: servizio)
    annuncio?.delegate = ascolto
    annuncio?.startAdvertisingPeer()
    sessione = MCSession(peer: io)
    primo = nuovoBrowser()
    ascolto.trovato = { b, p in
        guard let primo, let sessione, b === primo, p.displayName == altro.displayName else { return }
        ascolto.trovato = nil
        // Ricerca da capo subito dopo averlo trovato: il primo si ferma e ne
        // parte un altro, poi si invita dal primo, come fa invitePeer con `trovatoDa`.
        primo.stopBrowsingForPeers()
        primo.delegate = nil
        secondo = nuovoBrowser()
        secondo?.startBrowsingForPeers()
        primo.invitePeer(p, to: sessione, withContext: nil, timeout: 10)
        esci(1, "ERRORE: l'invito dal browser che l'aveva trovato non e' arrivato", dopo: 12)
    }
    primo?.startBrowsingForPeers()
    esci(2, "ERRORE: nessun peer trovato in 30 s (Rete locale o Bonjour spenti?)", dopo: 30)

case "smontato", "smontatoVecchio":
    var giri = 0
    func smonta() {
        gestore = Gestore(vecchio: modo == "smontatoVecchio")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            gestore = nil
            giri += 1
            if giri < 10 { smonta() } else { esci(0, "ok: \(giri) gestori distrutti a ricerca accesa", dopo: 2) }
        }
    }
    smonta()

case "trattenuto", "rilasciato":
    // Annunci che vanno e vengono, cosi' Bonjour ha sempre avvisi in coda.
    var annunci: [MCNearbyServiceAdvertiser] = []
    func annuncia() -> MCNearbyServiceAdvertiser {
        let a = MCNearbyServiceAdvertiser(peer: MCPeerID(displayName: "a-\(Int.random(in: 0 ..< 99_999))"),
                                          discoveryInfo: ["uid": "\(Int.random(in: 0 ..< 99_999))"], serviceType: servizio)
        a.startAdvertisingPeer()
        return a
    }
    for _ in 0 ..< 6 { annunci.append(annuncia()) }
    Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { _ in
        let i = Int.random(in: 0 ..< annunci.count)
        annunci[i].stopAdvertisingPeer()
        annunci[i] = annuncia()
    }
    var trovati = 0
    ascolto.trovato = { _, _ in trovati += 1 }
    func cerca() {
        let b = nuovoBrowser()
        b.startBrowsingForPeers()
        DispatchQueue.main.asyncAfter(deadline: .now() + .random(in: 0.25 ... 1.3)) {
            b.stopBrowsingForPeers()
            b.delegate = nil
            if modo == "trattenuto" {
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) { withExtendedLifetime(b) {} }
            }
            DispatchQueue.main.async { cerca() }
        }
    }
    for _ in 0 ..< 15 { cerca() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 40) {
        print(trovati > 100 ? "ok: \(trovati) peer trovati, nessuna chiusura" : "ERRORE: solo \(trovati) peer trovati, prova non valida")
        exit(trovati > 100 ? 0 : 1)
    }

default:
    print("modo sconosciuto: \(modo)")
    exit(64)
}

RunLoop.main.run()
