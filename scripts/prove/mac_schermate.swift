// Le pagine del Mac disegnate fuori schermo da prova_mac.sh: codice vero
// dell'app, ricevitori veri, solo gli acquisti sono finti.
import SwiftUI
import AppKit

struct FakeProduct {
    let id: String, displayPrice: String
}

@MainActor final class FakeIAP: ObservableObject {
    @Published var isProUser = false
    let hasLifetime = false
    let products = [FakeProduct(id: ProductID.lifetimeID, displayPrice: "24,99 €"),
                    FakeProduct(id: ProductID.yearly.rawValue, displayPrice: "19,99 €"),
                    FakeProduct(id: ProductID.weekly.rawValue, displayPrice: "2,99 €"),
                    FakeProduct(id: ProductID.themesPackID, displayPrice: "2,99 €")]
    func loadMissingProducts() async {}
    func purchase(_ p: FakeProduct) async throws -> Bool { false }
    func purchaseThemesPack() async throws -> Bool { false }
    func restorePurchases() async throws {}
}

@main
struct Schermate {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let ambiente = ProcessInfo.processInfo.environment
        let cartella = URL(fileURLWithPath: ambiente["USCITA"]!), nome = ambiente["NOME"]!
        let radio = RadioManager.shared
        radio.setVolume(0)
        LiveRadio.shared.volume = 0

        func apri(_ vista: some View) -> NSWindow {
            let ospite = NSHostingView(rootView: vista
                .environmentObject(WalkieEngine.shared).environmentObject(radio).environmentObject(FakeIAP())
                .environmentObject(IAPManager.shared).environmentObject(SettingsManager.shared).preferredColorScheme(.dark))
            let finestra = NSWindow(contentRect: CGRect(origin: CGPoint(x: -6000, y: -6000), size: ospite.fittingSize),
                                    styleMask: .borderless, backing: .buffered, defer: false)
            finestra.appearance = NSAppearance(named: .darkAqua)
            finestra.contentView = ospite
            finestra.orderBack(nil)
            return finestra
        }
        func scatta(_ titolo: String, _ finestra: NSWindow) {
            guard let vista = finestra.contentView, let immagine = vista.bitmapImageRepForCachingDisplay(in: vista.bounds) else { exit(1) }
            vista.cacheDisplay(in: vista.bounds, to: immagine)
            try? immagine.representation(using: .png, properties: [:])?.write(to: cartella.appendingPathComponent("\(nome)-\(titolo).png"))
            print("\(nome) \(titolo): \(Int(vista.bounds.width))x\(Int(vista.bounds.height))")
        }

        // SOLO=stanza: una stanza vera appena aperta, con i passi e il tasto.
        if ambiente["SOLO"] == "stanza" {
            Task { @MainActor in
                let live = LiveRadio.shared
                live.joinRoom(TalkyRoom.make())
                for _ in 0..<60 where !live.isAloneInRoom { try? await Task.sleep(for: .milliseconds(500)) }
                MumbleManners.rulesAccepted = true
                let stanza = apri(LiveView(paywall: .constant(nil)).frame(width: 880, height: 640).background(Talky.coal))
                try? await Task.sleep(for: .seconds(2))
                scatta("6-stanza", stanza)
                print("da soli nella stanza: \(live.isAloneInRoom)")
                live.leaveRoom()
                exit(0)
            }
            app.run()
        }

        Task { @MainActor in
            let prima = apri(OnboardingView {})
            let famiglia = apri(OnboardingView(onFinish: {}, page: 2))
            let pro = [PaywallFocus.onboarding, .scan, .privateChannel].map { ($0.rawValue, apri(PaywallView(focus: $0))) }
            let walkie = apri(WalkieView(paywall: .constant(nil), listenLive: {}).frame(width: 880, height: 640).background(Talky.coal))
            try? await Task.sleep(for: .seconds(2))
            scatta("1-ascolta", prima)
            scatta("1-famiglia", famiglia)
            scatta("5-walkie", walkie)
            for (quale, finestra) in pro { scatta("4-pro-\(quale)", finestra) }

            // Una persona che parla davvero, dal ricevitore vero.
            let live = LiveRadio.shared
            let inizio = Date()
            live.findVoice()
            try? await Task.sleep(for: .seconds(3))
            scatta("2-cerca", prima)
            for _ in 0..<120 where !((live.hunt == .voice || live.hunt == .weather) && live.state == .online) { try? await Task.sleep(for: .milliseconds(500)) }
            print("trovato: \(live.hunt.map { "\($0)" } ?? "niente") in \(Int(Date().timeIntervalSince(inizio))) s, \(live.tuning.megahertzText) MHz, \(live.sourcePlace), \(live.receiverKm ?? -1) km")
            try? await Task.sleep(for: .seconds(4))
            scatta("3-voce", prima)
            live.stop()

            // La prova delle stazioni Pro: parte, consuma i minuti, si ferma e chiede Pro.
            let prova = DailyAllowance(dayKey: "pro_station_day", usedKey: "pro_station_used")
            prova.spend(prova.secondsLeft - 5)
            if let internazionale = radio.proStations.first(where: { $0.country == "USA" }) {
                radio.playStation(internazionale)
                print("Pro in prova parte: \(radio.currentStation?.id == internazionale.id)")
                for _ in 0..<50 where !radio.blockedByPaywall { try? await Task.sleep(for: .milliseconds(500)) }
                print("a minuti finiti si ferma e apre Talky Pro: \(radio.blockedByPaywall && radio.currentStation == nil)")
                radio.blockedByPaywall = false
                radio.resumeAfterTaste()
                print("chiusa la pagina torna una gratuita: \(radio.currentStation?.isPro == false)")
            }
            radio.stopRadio()
            exit(0)
        }
        app.run()
    }
}
