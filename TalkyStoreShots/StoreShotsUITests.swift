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
/// Si fanno solo le lingue che mancano, mai quelle gia' caricate.
final class StoreShotsUITests: XCTestCase {
    /// Lingua della scheda -> lingua e regione dell'app.
    private static let lingue: [String: (lingua: String, regione: String)] = [
        "ms": ("ms", "ms_MY"),
        "id": ("id", "id_ID"), "pl": ("pl", "pl_PL"), "en-US": ("en", "en_US"),
        "ru": ("ru", "ru_RU"), "ar-SA": ("ar", "ar_SA"),
    ]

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
            scatta(formato, scheda, 1, "cb", l, ["-talky_is_radio_mode", "NO", "-screenshotOpen", "talky://live/cb"], attesa: 75)
            scatta(formato, scheda, 2, "hf", l, ["-talky_is_radio_mode", "NO", "-screenshotOpen", "talky://live/hf"], attesa: 60)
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
            sleep(2)
        }
        let foto = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        foto.name = "\(formato)-\(scheda)-\(n)-\(scena)"
        foto.lifetime = .keepAlways
        add(foto)
        app.terminate()
    }
}
