// Le pagine del Mac disegnate fuori schermo da prova_mac.sh: codice vero
// dell'app, radio vera a volume zero, solo gli acquisti sono finti.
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

        Task { @MainActor in
            let prima = apri(OnboardingView {})
            let pro = [PaywallFocus.onboarding, .scan, .privateChannel].map { ($0.rawValue, apri(PaywallView(focus: $0))) }
            let walkie = apri(WalkieView(paywall: .constant(nil), openRadio: {}).frame(width: 880, height: 640).background(Talky.coal))
            try? await Task.sleep(for: .seconds(2))
            scatta("1-ascolta", prima)
            scatta("5-walkie", walkie)
            for (quale, finestra) in pro { scatta("4-pro-\(quale)", finestra) }

            radio.playFirstStation()
            for _ in 0..<40 where !(radio.isPlaying && !radio.isBuffering) { try? await Task.sleep(for: .milliseconds(500)) }
            try? await Task.sleep(for: .seconds(4))
            scatta("2-suona", prima)
            let scelta = radio.currentStation?.name ?? "nessuna"
            print("suona: \(scelta), \(radio.isPlaying && !radio.isBuffering)")
            radio.playAnotherFreeStation()
            try? await Task.sleep(for: .seconds(6))
            print("un'altra: \(radio.currentStation?.name ?? "nessuna"), diversa \(radio.currentStation?.name != scelta), gratuita \(radio.currentStation?.isPro == false)")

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
