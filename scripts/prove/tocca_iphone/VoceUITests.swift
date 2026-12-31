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
        // PREMI: oltre 11 secondi la voce verso Android e Mac parte a pezzi, e deve arrivare tutta.
        let secondi = ProcessInfo.processInfo.environment["PREMI"].flatMap(TimeInterval.init) ?? 5
        for giro in 1...2 {
            print("PREMO \(giro)")
            tasto.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: secondi)
            print("LASCIO \(giro)")
            sleep(2)
        }
        scrivi("dopo")
    }

    /// voce_da_iphone.sh apre un'altra app a dito premuto: il tocco si annulla e il messaggio deve chiudersi li'.
    func testAnnullato() {
        app.launchArguments = ["-screenshotMode", "YES", "-talky_is_radio_mode", "NO"]
        if ProcessInfo.processInfo.environment["GIA_APERTA"] == nil { app.launch() } else { app.activate() }
        let tasti = (ProcessInfo.processInfo.environment["TASTI"] ?? "HOLD").split(separator: "|").map(String.init)
        let tasto = app.staticTexts.matching(NSPredicate(format: "label IN %@", tasti)).firstMatch
        XCTAssertTrue(tasto.waitForExistence(timeout: 8))
        sleep(UInt32(ProcessInfo.processInfo.environment["ATTESA"] ?? "") ?? 12)
        scrivi("collegato")
        print("PREMO")
        tasto.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 14)
        print("LASCIO")
        app.activate()
        XCTAssertTrue(tasto.waitForExistence(timeout: 5), "il tasto e' rimasto giu'")
        scrivi("dopo")
    }

    /// Due iPhone veri fra loro, con testAccetta sull'altro: questo cerca, tocca il + accanto al primo telefono e ascolta.
    func testCollega() {
        apri()
        // I suggerimenti del primo avvio coprono i tasti, come a chi installa adesso.
        let capito = app.buttons["Capito"].firstMatch
        if capito.waitForExistence(timeout: 5) { capito.tap(); sleep(1) }
        app.buttons.matching(identifier: "Esplora").allElementsBoundByIndex.last?.tap()
        let piu = app.buttons["Invia richiesta di connessione"].firstMatch
        XCTAssertTrue(piu.waitForExistence(timeout: 40), "l'altro iPhone non si vede")
        scrivi("trovato")
        piu.tap()
        app.buttons["Parla"].firstMatch.tap()
        let unito = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1 '")).firstMatch
        XCTAssertTrue(unito.waitForExistence(timeout: 45), "il collegamento non riesce")
        scrivi("collegato")
        sleep(UInt32(ProcessInfo.processInfo.environment["ATTESA"] ?? "") ?? 60)
        scrivi("dopo")
    }

    /// L'altro iPhone: accetta e parla per PREMI secondi.
    func testAccetta() {
        apri()
        let accetta = app.alerts.buttons["Accetta"]
        let unito = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH '1 '")).firstMatch
        let fine = Date() + 70
        while Date() < fine, !unito.exists {
            if accetta.exists { scrivi("invito"); accetta.tap() }
            usleep(300_000)
        }
        XCTAssertTrue(unito.exists, "nessun collegamento")
        sleep(3)
        let secondi = ProcessInfo.processInfo.environment["PREMI"].flatMap(TimeInterval.init) ?? 45
        print("PREMO")
        app.staticTexts["TIENI"].firstMatch.press(forDuration: secondi)
        print("LASCIO")
        sleep(5)
        scrivi("dopo")
    }

    private func apri() {
        app.launchArguments = ["-screenshotMode", "YES", "-talky_is_radio_mode", "NO", "-isOnboardingComplete", "YES", "-hasSeenFirstRunCoach", "NO", "-talky_whats_new_seen", "4.7.1",
                               "-AppleLanguages", "(it)"]
        // GIA_APERTA: Talky e' partita da devicectl con la console attaccata, un altro avvio la staccherebbe.
        if ProcessInfo.processInfo.environment["GIA_APERTA"] == nil { app.launch() } else { app.activate() }
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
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

    /// Banda CB: la guida sfogliata tutta, poi l'ultimo tasto cerca una voce vera.
    /// L'esito dipende da chi sta parlando: la prova vuole una risposta chiara, non per forza una voce.
    func testVoceCB() {
        app.launchArguments = ["-screenshotMode", "YES", "-talky_is_radio_mode", "NO",
                               "-AppleLanguages", "(it)", "-AppleLocale", "it_IT"]
        app.launch()
        let cb = app.buttons.matching(NSPredicate(format: "label == 'CB' OR label BEGINSWITH 'CB,' OR label BEGINSWITH 'CB '")).firstMatch
        guard cb.waitForExistence(timeout: 12) else { scrivi("manca"); return XCTFail("non c'e' la banda CB") }
        // Dopo un aggiornamento davanti c'e' il foglio delle novita'.
        let novita = app.buttons["Capito"]
        if novita.waitForExistence(timeout: 6) { scrivi("novita"); novita.tap(); sleep(1) }
        cb.tap()
        sleep(2)
        scrivi("cb")
        // La prima volta la guida si apre da se'.
        if !app.buttons["Avanti"].exists { app.buttons["Come funziona"].tap() }
        for pagina in 1...4 {
            sleep(3)
            scrivi("guida-\(pagina)")
            if pagina < 4 { app.buttons["Avanti"].tap() }
        }
        app.buttons.matching(identifier: "Senti chi parla adesso").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        XCTAssertTrue(app.staticTexts["Cerco qualcuno che parla…"].waitForExistence(timeout: 5))
        sleep(4)
        scrivi("cerca")
        let esito = app.staticTexts.matching(NSPredicate(format: "label IN %@",
            ["È una persona vera, dal vivo", "Sulla CB adesso non parla nessuno"])).firstMatch
        XCTAssertTrue(esito.waitForExistence(timeout: 90), "dopo 90 secondi la ricerca non ha detto com'e' andata")
        scrivi("esito")
        sleep(8)
        scrivi("dopo")
        app.terminate()
    }

    /// La pagina Pro da chi e' gratis: prezzi veri,
    /// poi al nuovo avvio non deve riaprirsi da sola.
    func testPaginaPro() throws {
        let chiudi = app.buttons["Chiudi"].firstMatch
        func avvia() {
            app.launchArguments = ["-AppleLanguages", "(it)", "-isOnboardingComplete", "YES", "-talky_is_radio_mode", "NO"]
            app.launch()
            let gratis = app.alerts.buttons["Free"]
            if gratis.waitForExistence(timeout: 15) { gratis.tap() }
        }
        avvia()
        if chiudi.waitForExistence(timeout: 15) { scrivi("aperta-da-sola"); chiudi.tap(); sleep(2) }
        scrivi("casa")
        app.buttons.matching(identifier: "Impostazioni").allElementsBoundByIndex.last?.tap()
        let sblocca = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Sblocca Talky Pro")).firstMatch
        XCTAssertTrue(sblocca.waitForExistence(timeout: 8), "manca la riga di Pro")
        sblocca.tap()
        XCTAssertTrue(chiudi.waitForExistence(timeout: 8), "la pagina Pro non si apre")
        sleep(6)
        scrivi("pagina")
        chiudi.tap()
        sleep(1)
        app.terminate()
        avvia()
        let riaperta = chiudi.waitForExistence(timeout: 25)
        scrivi("secondo-avvio")
        // Finche' il consenso alla pubblicita' e' aperto l'invito aspetta: il silenzio non prova niente.
        let consenso = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'richiede il consenso'")).firstMatch.exists
        app.terminate()
        XCTAssertFalse(riaperta, "la pagina Pro si e' riaperta da sola")
        try XCTSkipIf(consenso, "consenso aperto: le 48 ore non sono provate")
    }

    private func scrivi(_ nome: String) {
        let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        foto.name = nome
        foto.lifetime = .keepAlways
        add(foto)
        print("SCHERMO \(nome): " + app.staticTexts.allElementsBoundByIndex.prefix(40).map(\.label).joined(separator: " | "))
    }
}
