import XCTest

/// Tiene premuto il tasto Parla vero di Talky sull'iPhone, come farebbe un dito.
/// Riapre l'app con `-screenshotMode`: senza, la build Debug si ferma sulla scelta
/// Free o Pro, sul consenso o su una pubblicita', e il dito preme quelle.
/// TASTI: la prima riga del pulsante nelle lingue dell'app, separate da "|".
final class VoceUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "com.Andrea-Piani.WalkieTalkie")

    override func setUp() { continueAfterFailure = false }

    func testParla() {
        // GIA_APERTA: l'ha aperta devicectl con --console, che ne stampa il registro.
        if ProcessInfo.processInfo.environment["GIA_APERTA"] == nil {
            app.launchArguments = ["-screenshotMode", "YES", "-talky_is_radio_mode", "NO"]
            app.launch()
        } else {
            app.activate()
        }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        let tasti = (ProcessInfo.processInfo.environment["TASTI"] ?? "HOLD").split(separator: "|").map(String.init)
        let tasto = app.staticTexts.matching(NSPredicate(format: "label IN %@", tasti)).firstMatch
        guard tasto.waitForExistence(timeout: 8) else {
            scrivi("manca")
            return XCTFail("il tasto Parla non e' sullo schermo")
        }
        // Il ponte ci mette qualche secondo a farsi trovare; poi parla prima l'Android.
        sleep(UInt32(ProcessInfo.processInfo.environment["ATTESA"] ?? "") ?? 12)
        scrivi("collegato")
        XCTAssertFalse(app.alerts.firstMatch.exists, "una finestra copre il tasto")
        for giro in 1...2 {
            print("PREMO \(giro)")
            tasto.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 5)
            print("LASCIO \(giro)")
            sleep(2)
        }
        scrivi("dopo")
    }

    /// Con amico_vicino.py acceso: arriva una voce, il tasto dice di chi e', si riascolta e si ferma da solo.
    func testRiascolta() {
        app.launchArguments = ["-screenshotMode", "YES", "-talky_is_radio_mode", "NO"]
        app.launch()
        let tasto = app.buttons["hear_again"]
        let diLuca = NSPredicate(format: "label ENDSWITH 'Luca'")
        let arrivato = expectation(for: diLuca, evaluatedWith: tasto)
        guard XCTWaiter.wait(for: [arrivato], timeout: 45) == .completed else {
            scrivi("manca")
            return XCTFail("il messaggio di Luca non si puo' riascoltare")
        }
        sleep(1)
        scrivi("pronto")
        tasto.tap()
        scrivi("suona")
        sleep(3)
        scrivi("finito")
        XCTAssertTrue(tasto.isHittable)
        app.terminate()
    }

    /// Chi ha il telefono in inglese, regione Messico, senza Pro: trova le radio di casa sua, le gratuite in cima.
    /// Guarda soltanto l'elenco, non fa partire niente.
    func testRadioDiCasa() {
        app.launchArguments = ["-screenshotMode", "YES", "-talky_is_radio_mode", "YES",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_MX"]
        app.launch()
        let cerca = app.buttons["Browse Stations"]
        guard cerca.waitForExistence(timeout: 12) else { scrivi("manca"); return XCTFail("non si apre l'elenco") }
        cerca.tap()
        let casa = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Nearby' AND label CONTAINS 'Mexico'")).firstMatch
        XCTAssertTrue(casa.waitForExistence(timeout: 8))
        casa.tap()
        sleep(2)
        scrivi("casa")
        XCTAssertTrue(app.staticTexts["La Mejor Monterrey"].exists)
        app.terminate()
    }

    private func scrivi(_ nome: String) {
        let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        foto.name = nome
        foto.lifetime = .keepAlways
        add(foto)
        print("SCHERMO \(nome): " + app.staticTexts.allElementsBoundByIndex.prefix(40).map(\.label).joined(separator: " | "))
    }
}
