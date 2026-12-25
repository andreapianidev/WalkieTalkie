//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - guida_schermate.swift
//  Disegna sul Mac ogni stato della guida al primo collegamento, nella lingua
//  dell'argomento -AppleLanguages. La vista e' quella dell'app
//  (prova_guida_schermate.sh la copia qui accanto): di finto ci sono solo i
//  telefoni, i permessi e i controlli delle radio.

import AppKit
import Combine
import CoreImage.CIFilterBuiltins
import MultipeerConnectivity
import SwiftUI

func tinta(_ nome: String) -> Color {
    let scuro = ProcessInfo.processInfo.environment["SCURO"] == "1"
    switch nome {
    case "PrimaryTextColor": return scuro ? .white : .black
    case "BackgroundColor": return scuro ? Color(white: 0.2) : Color(red: 1, green: 0.84, blue: 0)
    default: return scuro ? Color(white: 0.4) : .white
    }
}

extension String {
    var localized: String { Bundle.main.localizedString(forKey: self, value: nil, table: nil) }
}
extension Image {
    init(uiImage: NSImage) { self.init(nsImage: uiImage) }
}

// MARK: Lo stato da disegnare

/// Valori di partenza degli @State privati della guida.
enum Inizio {
    static var pronto = false, parlato = false, sentito = false, cercaDa = 0.0
}

final class MultipeerManager: ObservableObject {
    @Published var receivedInvitation: (MCPeerID, Int)?
    @Published var connectedPeers: [MCPeerID] = []
    @Published var discoveredPeers: [MCPeerID] = []
    @Published var isReceiving = false
    var currentTalkerName: String?
    var fase: Tentativi.Fase?
    let liveActivityChannelDisplayNamePublic = "Public"
    func faseCollegamento(_ p: MCPeerID) -> Tentativi.Fase? { fase }
    func riprova(_ p: MCPeerID) {}
    func invitePeer(_ p: MCPeerID) {}
    func cercaDiNuovo() {}
    func acceptInvitation() {}
    func declineInvitation() {}
}
final class AudioManager: ObservableObject { var hasAudioPermission = true }
final class TalkyCrossPlatformManager: ObservableObject {
    static let shared = TalkyCrossPlatformManager()
    let connectedPeerCount = 0
    func start() {}
}
final class LocalNetworkGuard: ObservableObject {
    static var shared = LocalNetworkGuard()
    var isDenied = false
    func check() {}
    static func openAppSettings() {}
}
final class RadioChecks: ObservableObject {
    static var wifi = true, bluetooth: Bool? = true, suono: Float = 0.6
    let wifiOn = RadioChecks.wifi, bluetoothOn = RadioChecks.bluetooth, volume = RadioChecks.suono
    var canAskBluetooth: Bool { bluetoothOn == nil }
    func start() {}
    func stop() {}
    func checkBluetooth() {}
}

final class HapticManager { static let shared = HapticManager(); func lightTap() {}; func success() {} }
enum Funnel {
    static let guideOpened = "", guideStep = "", guideObstacle = "", guideClosed = "", inviteShared = "", pairingHelpShown = ""
    static func log(_ n: String, _ p: [String: Any]? = nil) {}
}
struct ShareSheet: View { let items: [Any]; let done: (Bool) -> Void; var body: some View { EmptyView() } }
struct PairingChecklist: View { var onRooms: (() -> Void)?; var body: some View { EmptyView() } }
struct InviteSheet: View {
    var source = ""
    var body: some View { EmptyView() }
    static let storeURL = URL(string: "https://apps.apple.com/app/id6748584483")!
    static let qrImage: NSImage? = {
        let filtro = CIFilter.qrCodeGenerator()
        filtro.message = Data(storeURL.absoluteString.utf8)
        guard let uscita = filtro.outputImage else { return nil }
        let rep = NSCIImageRep(ciImage: uscita), immagine = NSImage(size: rep.size)
        immagine.addRepresentation(rep)
        return immagine
    }()
}

// MARK: Disegno

@main
struct Schermate {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let ambiente = ProcessInfo.processInfo.environment
        let cartella = URL(fileURLWithPath: ambiente["USCITA"]!), nome = ambiente["NOME"]!
        let misura = ambiente["MISURA"]!.split(separator: "x").compactMap { Double($0) }
        let spazio = CGSize(width: misura[0], height: misura[1] - 59 - 34)
        let anna = MCPeerID(displayName: "iPhone di Anna")

        var finestre: [(String, NSWindow)] = []
        func scena(_ titolo: String, _ prepara: (MultipeerManager, AudioManager) -> Void) {
            (Inizio.pronto, Inizio.parlato, Inizio.sentito, Inizio.cercaDa) = (true, false, false, 0)
            (RadioChecks.wifi, RadioChecks.bluetooth, RadioChecks.suono) = (true, true, 0.6)
            LocalNetworkGuard.shared = LocalNetworkGuard()
            let telefoni = MultipeerManager(), audio = AudioManager()
            prepara(telefoni, audio)
            let guida = PairingGuide(multipeer: telefoni, audio: audio, source: "", startTalking: {}, stopTalking: {},
                                     onSearch: {}, onRooms: {}, onClose: {})
            let finestra = NSWindow(contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: spazio), styleMask: .borderless,
                                    backing: .buffered, defer: false)
            finestra.contentView = NSHostingView(rootView: guida.frame(width: spazio.width, height: spazio.height))
            finestra.orderBack(nil)
            finestre.append((titolo, finestra))
        }
        scena("01-installa") { _, _ in Inizio.pronto = false }
        scena("02-cerca") { _, _ in }
        scena("03-rete-locale") { _, _ in LocalNetworkGuard.shared.isDenied = true }
        scena("04-wifi") { _, _ in RadioChecks.wifi = false }
        scena("05-bluetooth") { _, _ in RadioChecks.bluetooth = false }
        scena("06-altro-telefono") { _, _ in Inizio.cercaDa = 30; RadioChecks.bluetooth = nil }
        scena("07-trovato") { t, _ in t.discoveredPeers = [anna] }
        scena("08-fallito") { t, _ in t.discoveredPeers = [anna]; t.fase = .fallito(.scaduto) }
        scena("09-attesa") { t, _ in t.discoveredPeers = [anna]; t.fase = .invito(numero: 1) }
        scena("10-invito") { t, _ in t.receivedInvitation = (anna, 0) }
        scena("11-voce") { t, _ in t.connectedPeers = [anna]; RadioChecks.suono = 0.1 }
        scena("12-fatto") { t, _ in t.connectedPeers = [anna]; Inizio.parlato = true; Inizio.sentito = true }

        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            for (titolo, finestra) in finestre {
                guard let vista = finestra.contentView, let immagine = vista.bitmapImageRepForCachingDisplay(in: vista.bounds) else { exit(1) }
                vista.cacheDisplay(in: vista.bounds, to: immagine)
                try? immagine.representation(using: .png, properties: [:])?.write(to: cartella.appendingPathComponent("\(nome)-\(titolo).png"))
            }
            print("\(nome): \(finestre.count) schermate")
            exit(0)
        }
        app.run()
    }
}
