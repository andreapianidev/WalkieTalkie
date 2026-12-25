//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - onboarding_schermate.swift
//  Disegna sul Mac, senza simulatore, le pagine dell'onboarding e del paywall
//  dell'iPhone nella lingua dell'argomento -AppleLanguages. Le viste sono quelle
//  dell'app (prova_onboarding.sh le copia qui accanto); qui sotto solo cio' che
//  sul Mac non esiste: radio, acquisti, vibrazione, con dati finti.

import AppKit
import Combine
import SwiftUI

// MARK: Colori del catalogo dell'app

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

// MARK: Radio finta

struct RadioStation: Identifiable {
    let id = 7, name = "Radio Capital", frequency = "95.8", country = "Italia", genre = "Rock & Pop", flagEmoji = "🇮🇹"
    var countryName: String { Locale.current.localizedString(forRegionCode: "IT") ?? country }
}

final class RadioManager: ObservableObject {
    static let shared = RadioManager()
    @Published var isPlaying = false
    @Published var isBuffering = false
    @Published var currentStation: RadioStation?
    let radioStations = Array(repeating: 0, count: 335)
    func playFirstStation() {}
    func playAnotherFreeStation() {}
}

struct RadioScopeScreen: View {
    let radio: RadioManager
    var body: some View {
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(0..<28) { i in
                Rectangle().fill(Color.yellow).frame(height: 20 + 70 * abs(sin(Double(i) * 0.7)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
    }
}

final class HapticManager { static let shared = HapticManager(); func lightTap() {} }
enum Funnel {
    static let onboardingListenTapped = "", onboardingListenPlaying = ""
    static func log(_ n: String, _ p: [String: Any]? = nil) {}
}
struct InviteSheet: View { let source: String; var body: some View { EmptyView() } }
enum Analytics { static func logEvent(_ n: String, parameters: [String: Any]?) {} }

// MARK: Acquisti finti, coi prezzi dal 25/12/2026

struct Product: Identifiable {
    struct SubscriptionPeriod { enum Unit { case day, week, month, year }; let unit: Unit; let value: Int }
    struct SubscriptionOffer { enum PaymentMode { case freeTrial, payUpFront }; let paymentMode = PaymentMode.freeTrial, period = SubscriptionPeriod(unit: .week, value: 1) }
    struct SubscriptionInfo { let introductoryOffer: SubscriptionOffer? = SubscriptionOffer(); var isEligibleForIntroOffer: Bool { get async { true } } }
    let id: String, price: Decimal
    var subscription: SubscriptionInfo? { id == ProductID.yearly.rawValue ? SubscriptionInfo() : nil }
    var priceFormatStyle: Decimal.FormatStyle.Currency { .currency(code: "EUR") }
    var displayPrice: String { price.formatted(priceFormatStyle) }
}

final class IAPManager: ObservableObject {
    static let shared = IAPManager()
    let isProUser = false, hasLifetime = false
    let products = [Product(id: ProductID.lifetimeID, price: 24.99), Product(id: ProductID.yearly.rawValue, price: 19.99),
                    Product(id: ProductID.weekly.rawValue, price: 2.99)]
    func loadMissingProducts() async {}
    func purchase(_ p: Product) async throws -> Bool { false }
    func restorePurchases() async throws {}
}

final class SettingsManager: ObservableObject {
    static let shared = SettingsManager()
    let isDarkModeEnabled = ProcessInfo.processInfo.environment["SCURO"] == "1"
}
final class Rewarded: ObservableObject { let isLoading = false }
final class AppOpen { var suppressNextResume = false }
final class AdManager: ObservableObject {
    static let shared = AdManager()
    let adsRemoved = false, rewarded = Rewarded(), appOpen = AppOpen()
    var isPaywallVisible = false
    func presentRewardedRemoveAds(source: String) {}
}
final class PaywallTriggerManager {
    static let shared = PaywallTriggerManager()
    func paywallDidAppear(trigger: String) {}
    func recordDismissedWithoutPurchase(trigger: String, selectedProductID: String) {}
}
final class ReviewPromptManager { static let shared = ReviewPromptManager(); func paywallClosed() {} }
enum PaywallFlowLog { static func log(_ s: String) {} }
struct YourProView: View { let close: () -> Void; var body: some View { EmptyView() } }

// MARK: Disegno

@main
struct Schermate {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let ambiente = ProcessInfo.processInfo.environment
        let cartella = URL(fileURLWithPath: ambiente["USCITA"]!)
        let nome = ambiente["NOME"]!
        let misura = ambiente["MISURA"]!.split(separator: "x").compactMap { Double($0) }
        let schermo = CGSize(width: misura[0], height: misura[1])
        // La barra delle pagine sopra e i tasti sotto, come in OnboardingView.
        let pagina = CGSize(width: schermo.width, height: schermo.height - 59 - 34 - 28 - 82)

        let ferma = RadioManager(), accesa = RadioManager()
        accesa.currentStation = RadioStation()
        accesa.isPlaying = true
        let rotta = RadioManager()
        rotta.currentStation = RadioStation()
        let viste: [(String, CGSize, AnyView)] = [
            ("1-ascolta", pagina, AnyView(ListenPage(radio: ferma))),
            ("2-suona", pagina, AnyView(ListenPage(radio: accesa))),
            ("3-non-risponde", pagina, AnyView(ListenPage(radio: rotta))),
            ("4-bande", pagina, AnyView(LiveBandsPage(isCurrent: true))),
            ("5-due-talky", pagina, AnyView(TwoTalkyPage(isCurrent: true))),
            ("6-scelta", pagina, AnyView(StartChoicePage(choose: { _ in })))
        ] + ["onboarding", "radio_pro_station", "live_feature_attempt", "second_session"].map {
            ("7-paywall-\($0)", CGSize(width: schermo.width, height: schermo.height - 59 - 34), AnyView(PaywallView(trigger: $0, feature: "scan")))
        }

        var finestre: [(String, CGSize, NSWindow)] = []
        for (titolo, spazio, vista) in viste {
            // L'altezza che la pagina vorrebbe: se supera lo spazio, scorre.
            if !titolo.contains("paywall") {
                let ideale = NSHostingController(rootView: vista.frame(width: spazio.width).fixedSize(horizontal: false, vertical: true))
                    .sizeThatFits(in: CGSize(width: spazio.width, height: 10_000)).height
                print("\(nome) \(titolo): \(Int(ideale)) su \(Int(spazio.height))\(ideale > spazio.height ? "  SCORRE" : "")")
            }
            let finestra = NSWindow(contentRect: CGRect(origin: CGPoint(x: -4000, y: -4000), size: spazio), styleMask: .borderless,
                                    backing: .buffered, defer: false)
            finestra.contentView = NSHostingView(rootView: vista.frame(width: spazio.width, height: spazio.height).background(tinta("BackgroundColor")))
            finestra.orderBack(nil)
            finestre.append((titolo, spazio, finestra))
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
            for (titolo, _, finestra) in finestre {
                guard let vista = finestra.contentView, let immagine = vista.bitmapImageRepForCachingDisplay(in: vista.bounds) else { exit(1) }
                vista.cacheDisplay(in: vista.bounds, to: immagine)
                try? immagine.representation(using: .png, properties: [:])?.write(to: cartella.appendingPathComponent("\(nome)-\(titolo).png"))
            }
            exit(0)
        }
        app.run()
    }
}
