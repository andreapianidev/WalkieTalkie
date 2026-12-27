import XCTest

/// Schermate dello Store fatte da Xcode Cloud (workflow "Schermate"), mai dal
/// simulatore del Mac. Le quattro scene della scheda iPhone e iPad: CB dal
/// vivo, HF dal vivo, World Radio, walkie locale. Ogni foto finisce allegata
/// all'xcresult col nome `<iphone|ipad>-<lingua scheda>-<n>-<scena>`; si
/// estraggono con `xcrun xcresulttool export attachments`.
///
/// Le lingue sono quelle della variabile SCHERMATE_LINGUE (per esempio
/// "ms id pl"); senza, quelle del giro in corso: per la 4.3.2 russo e arabo,
/// le due lingue nuove della scheda (ms, id e pl caricate per la 4.3.1).
/// Si fanno solo le lingue che mancano, mai quelle gia' caricate; per le scene
/// vale lo stesso, con `scene`.
final class StoreShotsUITests: XCTestCase {
    /// Lingua della scheda -> lingua e regione dell'app.
    private static let lingue: [String: (lingua: String, regione: String)] = [
        "ms": ("ms", "ms_MY"),
        "id": ("id", "id_ID"), "pl": ("pl", "pl_PL"), "en-US": ("en", "en_US"),
        "ru": ("ru", "ru_RU"), "ar-SA": ("ar", "ar_SA"),
    ]

    /// Le scene del giro in corso, fra cb, hf, radio e walkie.
    private static let scene: Set = ["cb", "hf"]

    /// BBC Radio 2, la stessa stazione delle schermate in inglese.
    private static let stazione = "23"

    override func setUp() {
        continueAfterFailure = true
    }

    func testSchermate() {
        let scelte = ProcessInfo.processInfo.environment["SCHERMATE_LINGUE"]?
            .split(separator: " ").map(String.init) ?? ["ru", "ar-SA"]
        let formato = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        for scheda in scelte {
            guard let l = Self.lingue[scheda] else { continue }
            scatta(formato, scheda, 1, "cb", l, ["-talky_is_radio_mode", "NO", "-screenshotOpen", "talky://live/cb"], attesa: 180)
            scatta(formato, scheda, 2, "hf", l, ["-talky_is_radio_mode", "NO", "-screenshotOpen", "talky://live/hf"], attesa: 180)
            scatta(formato, scheda, 3, "radio", l, ["-talky_is_radio_mode", "YES", "-screenshotStation", Self.stazione], attesa: 15)
            scatta(formato, scheda, 4, "walkie", l, ["-talky_is_radio_mode", "NO"], attesa: 6)
        }
    }

    /// La domanda a chi rifiuta l'offerta: dal "No, grazie" ai motivi, fino
    /// all'avviso senza posta (il simulatore non ha un account). Le foto si
    /// guardano, non vanno nella scheda.
    func testMotivoDisdetta() {
        let app = XCUIApplication()
        app.launchArguments = ["-screenshotMode", "YES", "-isOnboardingComplete", "YES",
                               "-talky_seen_mode_switch_hint", "YES", "-hasSeenFirstRunCoach", "<true/>",
                               "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-screenshotResta", "promo"]
        app.launch()
        let no = app.buttons["No, thanks"]
        XCTAssertTrue(no.waitForExistence(timeout: 30))
        concedi()
        no.tap()
        XCTAssertTrue(app.staticTexts["Why are you leaving?"].waitForExistence(timeout: 5))
        let invia = app.buttons["Send"]
        XCTAssertFalse(invia.isEnabled, "senza una scelta non si invia")
        app.buttons["Another reason"].tap()
        XCTAssertFalse(invia.isEnabled, "un altro motivo va raccontato")
        app.buttons["I use it too little"].tap()
        XCTAssertTrue(invia.isEnabled)
        foto("prova-motivo-en")
        if !invia.isHittable { app.swipeUp() }
        invia.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10), "senza posta si copia il messaggio")
        foto("prova-motivo-senza-posta")
        app.alerts.firstMatch.buttons.element(boundBy: 0).tap()
        app.terminate()

        for (lingua, regione) in [("de", "de_DE"), ("ar", "ar_SA"), ("th", "th_TH")] {
            app.launchArguments = ["-screenshotMode", "YES", "-isOnboardingComplete", "YES",
                                   "-talky_seen_mode_switch_hint", "YES", "-hasSeenFirstRunCoach", "<true/>",
                                   "-AppleLanguages", "(\(lingua))", "-AppleLocale", regione, "-screenshotResta", "motivo"]
            app.launch()
            sleep(5)
            foto("prova-motivo-\(lingua)")
            app.terminate()
        }
    }

    /// I messaggi scritti della stanza: arriva quello dell'amico, si apre la
    /// finestra e gli si risponde. Si lancia con prova_messaggi_iphone.sh.
    func testMessaggi() throws {
        guard let stanza = ProcessInfo.processInfo.environment["STANZA"] else { throw XCTSkip("serve prova_messaggi_iphone.sh") }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-screenshotMode", "YES", "-isOnboardingComplete", "YES",
                               "-talky_seen_mode_switch_hint", "YES", "-hasSeenFirstRunCoach", "<true/>",
                               "-mumble_rules_accepted", "YES", "-AppleLanguages", "(it)", "-AppleLocale", "it_IT",
                               "-screenshotOpen", "talky://room/\(stanza)"]
        // Sul telefono di Andrea i consensi li da' solo lui: qui non si tocca nessun avviso.
        app.launch()
        #if targetEnvironment(simulator)
        concedi()
        #endif
        let tasto = app.buttons["Messaggi"]
        XCTAssertTrue(tasto.waitForExistence(timeout: 60), "l'amico non e' nella stanza")
        let arrivato = app.staticTexts["3 < 5 & ciao 👋"]
        let daLeggere = NSPredicate(format: "value == %@", "13")
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: daLeggere, object: tasto)], timeout: 60), .completed)
        foto("messaggi-1-da-leggere")
        tasto.tap()
        XCTAssertTrue(arrivato.waitForExistence(timeout: 10), "il messaggio non si legge")
        let campo = app.textFields["Scrivi un messaggio"]
        XCTAssertTrue(campo.waitForExistence(timeout: 5))
        campo.tap()
        campo.typeText("ti sento bene")
        XCTAssertLessThanOrEqual(arrivato.frame.maxY, campo.frame.minY, "la tastiera copre l'ultimo messaggio")
        XCTAssertTrue(arrivato.isHittable, "l'ultimo messaggio non si vede")
        foto("messaggi-2-scritto")
        app.buttons["Invia"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["ti sento bene"].waitForExistence(timeout: 10), "la risposta non e' partita")
        foto("messaggi-3-risposto")
        app.buttons["Chiudi"].firstMatch.tap()
        XCTAssertTrue(tasto.waitForExistence(timeout: 5))
        foto("messaggi-4-chiusi")
    }

    private func foto(_ nome: String) {
        let f = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        f.name = "\(UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")-\(nome)"
        f.lifetime = .keepAlways
        add(f)
    }

    /// Gli avvisi di sistema del primo avvio, se ci sono, si accettano.
    private func concedi() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<4 {
            let avviso = springboard.alerts.firstMatch
            guard avviso.waitForExistence(timeout: 2) else { return }
            avviso.buttons.allElementsBoundByIndex.first { !$0.label.contains("Don") }?.tap()
        }
    }

    private func scatta(_ formato: String, _ scheda: String, _ n: Int, _ scena: String,
                        _ l: (lingua: String, regione: String), _ extra: [String], attesa: TimeInterval) {
        guard Self.scene.contains(scena) else { return }
        let app = XCUIApplication()
        app.launchArguments = ["-screenshotMode", "YES", "-isOnboardingComplete", "YES",
                               "-talky_seen_mode_switch_hint", "YES", "-hasSeenFirstRunCoach", "<true/>",
                               "-AppleLanguages", "(\(l.lingua))", "-AppleLocale", l.regione] + extra
        app.launch()
        // Microfono, rete locale, notifiche: gli avvisi di sistema coprirebbero
        // la scena. Si accettano mentre la scena si carica. Il suggerimento del
        // primo avvio lo legge `as? Bool`: serve <true/>, "YES" arriva come testo.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let fine = Date().addingTimeInterval(attesa)
        while Date() < fine {
            accettaSeCe(springboard)
            sleep(2)
            // CB e HF: appena c'e' la cascata, il tempo di riempirla e si scatta.
            // I ricevitori sono di volontari, qualcuno non risponde.
            if scena == "cb" || scena == "hf", cascata() {
                // L'avviso delle notifiche puo' arrivare proprio adesso.
                for _ in 0 ..< 12 {
                    sleep(2)
                    accettaSeCe(springboard)
                }
                sleep(1)
                break
            }
        }
        if scena == "cb" || scena == "hf" { XCTAssertTrue(cascata(), "\(scheda) \(scena): nessun ricevitore con lo spettro") }
        let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        foto.name = "\(formato)-\(scheda)-\(n)-\(scena)"
        foto.lifetime = .keepAlways
        add(foto)
        app.terminate()
    }

    private func accettaSeCe(_ springboard: XCUIApplication) {
        let avviso = springboard.alerts.firstMatch
        if avviso.exists {
            // Il tasto che concede, nella lingua del simulatore: col tasto
            // sbagliato il microfono resta negato e Talky copre la scena CB
            // col suo avviso (successo in malese, primo giro del 20/12).
            let tasti = avviso.buttons.allElementsBoundByIndex
            let no = ["Don", "Jangan", "Nie ", "Tidak", "Не ", "عدم", "لا "]
            let si = tasti.first { t in !no.contains { t.label.contains($0) } }
            (si ?? tasti.last)?.tap()
        }
    }

    /// La cascata dello spettro si riconosce dal colore, uguale in ogni lingua:
    /// il marrone scuro del rumore, che nel resto della schermata non c'e'.
    private func cascata() -> Bool {
        guard let foto = XCUIScreen.main.screenshot().image.cgImage else { return false }
        let w = 100, h = 200
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let c = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.interpolationQuality = .none
        c.draw(foto, in: CGRect(x: 0, y: 0, width: w, height: h))
        let marroni = stride(from: 0, to: px.count, by: 4).filter {
            let (r, g, b) = (Int(px[$0]), Int(px[$0 + 1]), Int(px[$0 + 2]))
            return (50 ... 190).contains(r) && g > r / 5 && g < r * 7 / 10 && b < r / 3
        }.count
        return marroni > w * h / 50
    }
}
