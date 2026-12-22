import XCTest

/// Schermate del Watch per lo Store, fatte da Xcode Cloud (workflow
/// "Schermate"): radio che suona, walkie, bande, elenco delle stazioni, con i
/// dati di ShotMode. Allegate come `watch-<lingua scheda>-0<n>`; le lingue si
/// scelgono come in StoreShotsUITests.
final class WatchShotsUITests: XCTestCase {
    private static let lingue: [String: (lingua: String, regione: String)] = [
        "ru": ("ru", "ru_RU"), "ar-SA": ("ar", "ar_SA"), "en-US": ("en", "en_US"),
    ]

    func testSchermate() {
        let scelte = ProcessInfo.processInfo.environment["SCHERMATE_LINGUE"]?
            .split(separator: " ").map(String.init) ?? ["ru", "ar-SA"]
        for scheda in scelte {
            guard let l = Self.lingue[scheda] else { continue }
            scatta(scheda, 1, l, ["-wristPage", "0", "-wristPlay", "19"], attesa: 12)
            scatta(scheda, 2, l, ["-wristPage", "1"], attesa: 4)
            scatta(scheda, 3, l, ["-wristPage", "2"], attesa: 12)
            scatta(scheda, 4, l, ["-wristPage", "0"], attesa: 4)
        }
    }

    private func scatta(_ scheda: String, _ n: Int, _ l: (lingua: String, regione: String), _ scena: [String], attesa: UInt32) {
        let app = XCUIApplication()
        app.launchArguments = ["-wristShots", "1", "-AppleLanguages", "(\(l.lingua))", "-AppleLocale", l.regione] + scena
        app.launch()
        sleep(attesa)
        let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        foto.name = "watch-\(scheda)-0\(n)"
        foto.lifetime = .keepAlways
        add(foto)
        app.terminate()
    }
}
