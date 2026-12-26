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

    /// Il tasto vero, tre passaggi in una stanza aperta sull'iPhone accoppiato.
    /// Da solo non dice niente: le misure le legge prova_stanza_watch.sh.
    func testStanza() throws {
        guard let stanza = ProcessInfo.processInfo.environment["STANZA"] else { throw XCTSkip("serve prova_stanza_watch.sh") }
        let app = XCUIApplication()
        app.launchArguments = ["-wristPage", "1", "-wristTone", "1", "-wristPipe", "1", "-AppleLanguages", "(en)"]
        app.launch()
        XCTAssertTrue(app.staticTexts[stanza].waitForExistence(timeout: 150), "la stanza non arriva al Watch")
        sleep(6)
        for giro in 1 ... 3 {
            app.descendants(matching: .any)["ptt"].firstMatch.press(forDuration: 3)
            sleep(3)
            let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            foto.name = "ascolto-\(giro)"
            foto.lifetime = .keepAlways
            add(foto)
            sleep(5)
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
