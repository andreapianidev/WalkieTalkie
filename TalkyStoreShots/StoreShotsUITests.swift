import XCTest

/// Schermate dello Store fatte da Xcode Cloud (workflow "Schermate"), mai dal
/// simulatore del Mac. Le quattro scene della scheda iPhone e iPad: CB dal
/// vivo, HF dal vivo, World Radio, walkie locale. Ogni foto finisce allegata
/// all'xcresult col nome `<iphone|ipad>-<lingua scheda>-<n>-<scena>`; si
/// estraggono con `xcrun xcresulttool export attachments`.
///
/// Le lingue sono quelle della variabile SCHERMATE_LINGUE (per esempio
/// "ms id pl"); senza, quelle che nella 4.3.1 non avevano schermate iPhone e
/// iPad. Si fanno solo le lingue che mancano, mai quelle gia' caricate.
final class StoreShotsUITests: XCTestCase {
    /// Lingua della scheda -> lingua e regione dell'app.
    private static let lingue: [String: (lingua: String, regione: String)] = [
        "ms": ("ms", "ms_MY"),
        "id": ("id", "id_ID"), "pl": ("pl", "pl_PL"), "en-US": ("en", "en_US"),
    ]

    /// BBC Radio 2, la stessa stazione delle schermate in inglese.
    private static let stazione = "23"

    override func setUp() {
        continueAfterFailure = true
    }

    func testSchermate() {
        let scelte = ProcessInfo.processInfo.environment["SCHERMATE_LINGUE"]?
            .split(separator: " ").map(String.init) ?? ["ms", "id", "pl"]
        let formato = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        for scheda in scelte {
            guard let l = Self.lingue[scheda] else { continue }
            scatta(formato, scheda, 1, "cb", l, ["-talky_is_radio_mode", "NO", "-screenshotOpen", "talky://live/cb"], attesa: 40)
            scatta(formato, scheda, 2, "hf", l, ["-talky_is_radio_mode", "NO", "-screenshotOpen", "talky://live/hf"], attesa: 40)
            scatta(formato, scheda, 3, "radio", l, ["-talky_is_radio_mode", "YES", "-screenshotStation", Self.stazione], attesa: 15)
            scatta(formato, scheda, 4, "walkie", l, ["-talky_is_radio_mode", "NO"], attesa: 6)
        }
    }

    private func scatta(_ formato: String, _ scheda: String, _ n: Int, _ scena: String,
                        _ l: (lingua: String, regione: String), _ extra: [String], attesa: TimeInterval) {
        let app = XCUIApplication()
        app.launchArguments = ["-screenshotMode", "YES", "-isOnboardingComplete", "YES",
                               "-talky_seen_mode_switch_hint", "YES", "-hasSeenFirstRunCoach", "YES",
                               "-AppleLanguages", "(\(l.lingua))", "-AppleLocale", l.regione] + extra
        app.launch()
        // Microfono, rete locale, notifiche: gli avvisi di sistema coprirebbero
        // la scena. Si accettano mentre la scena si carica.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let fine = Date().addingTimeInterval(attesa)
        while Date() < fine {
            let avviso = springboard.alerts.firstMatch
            if avviso.exists, let tasto = avviso.buttons.allElementsBoundByIndex.last {
                tasto.tap()
            }
            sleep(2)
        }
        let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        foto.name = "\(formato)-\(scheda)-\(n)-\(scena)"
        foto.lifetime = .keepAlways
        add(foto)
        app.terminate()
    }
}
