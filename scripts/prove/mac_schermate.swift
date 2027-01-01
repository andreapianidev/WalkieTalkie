// Le pagine del Mac disegnate fuori schermo da prova_mac.sh: codice vero
// dell'app, ricevitori veri, solo gli acquisti sono finti.
import SwiftUI
import AppKit

struct FakeProduct {
    let id: String, displayPrice: String
}

@MainActor final class FakeIAP: ObservableObject {
    @Published var isProUser = false
    let hasLifetime = false, awaitsApproval = false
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

        // SOLO=negozio: sull'App Store cinese niente stanze ne' POC, altrove tutto come prima.
        if ambiente["SOLO"] == "negozio" {
            Task { @MainActor in
                var rotte = 0
                func dico(_ cosa: String, _ vero: Bool) { print("\(vero ? "OK" : "NO") \(cosa)"); if !vero { rotte += 1 } }
                let suite = "prova.talky.negozio", mie = UserDefaults(suiteName: suite)!
                mie.removePersistentDomain(forName: suite)
                dico("prima della risposta vale la regione", !HomeShop(defaults: mie, region: "CN").roomsOpen && HomeShop(defaults: mie, region: "IT").roomsOpen)
                let altro = HomeShop(defaults: mie, region: "IT")
                altro.take(country: "CHN")
                altro.take(country: nil)
                dico("lo Store cinese chiude, e resta chiuso senza rete", !altro.roomsOpen && !HomeShop(defaults: mie, region: "IT").roomsOpen)
                for paese in ["HKG", "MAC", "TWN", "USA"] {
                    altro.take(country: paese)
                    dico("\(paese) resta aperto", altro.roomsOpen && HomeShop(defaults: mie, region: "CN").roomsOpen)
                }
                mie.removePersistentDomain(forName: suite)

                let live = LiveRadio.shared, stanza = TalkyRoom.make()
                let ferro = HomeShop.shared.$roomsOpen.sink { live.roomsOpen = $0 }
                defer { ferro.cancel() }
                HomeShop.shared.take(country: "USA")
                live.joinRoom(stanza)
                for _ in 0..<40 where !live.inRoom { try? await Task.sleep(for: .milliseconds(500)) }
                dico("fuori dalla Cina nella stanza si entra", live.inRoom && live.band == .poc)
                let pagine = { [("finestra", apri(ContentView().frame(width: 1100, height: 700))), ("ascolto", apri(LiveView(paywall: .constant(nil)).frame(width: 880, height: 640).background(Talky.coal))),
                                ("presentazione", apri(OnboardingView(onFinish: {}, page: 1))),
                                ("pro", apri(PaywallView(focus: .live)))] }
                var viste = pagine()
                try? await Task.sleep(for: .seconds(1))
                for (quale, finestra) in viste { scatta("negozio-USA-\(quale)", finestra) }
                HomeShop.shared.take(country: "CHN")
                try? await Task.sleep(for: .seconds(1))
                dico("passando allo Store cinese si esce dalla stanza", live.room == nil && !live.isOn)
                live.joinRoom(stanza)
                live.createRoom()
                live.start(.poc)
                dico("in Cina non si entra da nessuna parte", live.room == nil && live.band == nil && live.pocChannels.isEmpty)
                let nascoste = ["thanks.pilot51", "thanks.mumble"]
                dico("i ringraziamenti non parlano di POC", !Thanks.shown.contains { nascoste.contains($0.key) })
                let detti = [ProPerk.live.title(stations: 0), PaywallFocus.live.subtitle ?? "", PaywallFocus.background.subtitle ?? ""]
                dico("Talky Pro non promette il POC: \(detti[0])", !detti.contains { $0.contains("POC") || $0.hasSuffix(".norooms") })
                viste = pagine()
                try? await Task.sleep(for: .seconds(1))
                for (quale, finestra) in viste { scatta("negozio-CHN-\(quale)", finestra) }
                dico("la barra del Mac non nomina il POC", !ConsoleSection.live.title.contains("POC"))
                live.start(.hf)
                for _ in 0..<40 where live.state != .online { try? await Task.sleep(for: .milliseconds(500)) }
                dico("le onde corte in Cina si aprono ancora", live.band == .hf && live.state == .online)
                live.stop()
                exit(rotte == 0 ? 0 : 1)
            }
            app.run()
        }

        // SOLO=cb: la ricerca di una voce sulla CB, dai ricevitori veri e a volume zero.
        if ambiente["SOLO"] == "cb" {
            Task { @MainActor in
                let live = LiveRadio.shared
                let cb = apri(LiveView(paywall: .constant(nil)).frame(width: 880, height: 640).background(Talky.coal))
                live.selectCBChannel(19)
                live.findVoice(on: .citizens)
                try? await Task.sleep(for: .seconds(4))
                scatta("7-cb-cerca", cb)
                for _ in 0..<180 where live.hunt == .searching { try? await Task.sleep(for: .milliseconds(500)) }
                try? await Task.sleep(for: .seconds(1))
                scatta("8-cb-esito", cb)
                print("\(nome) esito: \(live.hunt.map { "\($0)" } ?? "interrotta")")
                live.stop()
                exit(live.hunt == .searching ? 1 : 0)
            }
            app.run()
        }

        // SOLO=riascolta: con amico_vicino.py acceso, dal messaggio in rete al tasto.
        if ambiente["SOLO"] == "riascolta" {
            Task { @MainActor in
                let engine = WalkieEngine.shared, voce = LastVoice.shared
                func aspetta(_ secondi: Int, _ fatto: () -> Bool) async { for _ in 0..<secondi * 4 where !fatto() { try? await Task.sleep(for: .milliseconds(250)) } }
                func dico(_ cosa: String, _ ok: Bool) { print(ok ? "OK  " : "NO  ", nome, cosa) }
                let walkie = apri(WalkieView(paywall: .constant(nil), listenLive: {}).frame(width: 880, height: 640).background(Talky.coal))
                engine.start()
                await aspetta(30) { voce.talker == "Marta" }
                dico("messaggio intero, di Marta", voce.talker == "Marta")
                await aspetta(12) { voce.talker == "Luca" && !engine.isReceiving }
                try? await Task.sleep(for: .seconds(1))
                dico("messaggio a pezzi, di Luca, e il tocco breve non lo cancella", voce.talker == "Luca")
                scatta("9-riascolta", walkie)
                voce.toggle()
                dico("si riascolta senza occupare il canale", voce.isPlaying && !engine.isReceiving)
                scatta("9-suona", walkie)
                await aspetta(5) { !voce.isPlaying }
                dico("finisce da solo", !voce.isPlaying)
                engine.stop()
                exit(0)
            }
            app.run()
        }

        // SOLO=lungo: con amico_vicino.py --lungo 120, due minuti in arrivo (LUNGO=secondi) e due minuti mandati.
        if ambiente["SOLO"] == "lungo" {
            Task { @MainActor in
                let engine = WalkieEngine.shared, voce = LastVoice.shared
                func aspetta(_ secondi: Int, _ fatto: () -> Bool) async { for _ in 0..<secondi * 4 where !fatto() { try? await Task.sleep(for: .milliseconds(250)) } }
                engine.start()
                await aspetta(30) { voce.talker == "Marta" }
                await aspetta(20) { voce.talker == "Luca" }
                print(voce.talker == "Luca" ? "OK  " : "NO  ", "arriva il messaggio lungo, collegati \(engine.connectedPeerCount)")
                // Arriva tutto insieme: si deve sentire fino in fondo, non solo ricevere.
                let atteso = Double(ambiente["LUNGO"] ?? "120")!, inizio = Date()
                await aspetta(Int(atteso) + 10) { !engine.isReceiving }
                let suonato = Date().timeIntervalSince(inizio)
                print(suonato > atteso - 2 && suonato < atteso + 5 ? "OK  " : "NO  ", "suonato per \(Int(suonato)) s su \(Int(atteso))")
                engine.sendAudio(floatPCM: Data(count: VoiceMessage.floatBytes))
                try? await Task.sleep(for: .seconds(6))
                engine.stop()
                exit(0)
            }
            app.run()
        }

        // SOLO=messaggi: un amico entra e scrive, gli si risponde, poi lo si silenzia.
        if ambiente["SOLO"] == "ripresa" {
            Task { @MainActor in
                let live = LiveRadio.shared, spento = ambiente["SPENTO"]!
                func aspetta(_ secondi: Int, _ fatto: () -> Bool) async { for _ in 0..<secondi * 4 where !fatto() { try? await Task.sleep(for: .milliseconds(250)) } }
                func dico(_ cosa: String, _ ok: Bool) { print(ok ? "OK  " : "NO  ", nome, cosa) }
                MumbleManners.rulesAccepted = true
                live.joinRoom(TalkyRoom.make())
                await aspetta(20) { live.isAloneInRoom }
                dico("dentro la stanza", live.isAloneInRoom)
                for giro in 1...2 {
                    FileManager.default.createFile(atPath: spento, contents: nil)
                    await aspetta(5) { !live.inRoom }
                    dico("giro \(giro), senza rete si e' fuori", !live.inRoom)
                    try? await Task.sleep(for: .seconds(15))
                    dico("giro \(giro), dopo 15 secondi si riprova ancora", live.state == .connecting)
                    try? FileManager.default.removeItem(atPath: spento)
                    await aspetta(30) { live.isAloneInRoom }
                    dico("giro \(giro), tornata la rete si rientra da soli", live.isAloneInRoom)
                }
                live.leaveRoom()
                exit(0)
            }
            app.run()
        }

        if ambiente["SOLO"] == "messaggi" {
            Task { @MainActor in
                let live = LiveRadio.shared, codice = TalkyRoom.make()
                func aspetta(_ fatto: () -> Bool) async { for _ in 0..<60 where !fatto() { try? await Task.sleep(for: .milliseconds(250)) } }
                func dico(_ cosa: String, _ ok: Bool) { print(ok ? "OK  " : "NO  ", nome, cosa) }
                MumbleManners.rulesAccepted = true
                live.joinRoom(codice)
                await aspetta { live.isAloneInRoom }
                let vuota = await live.writeNote("c'e' nessuno?")
                dico("da soli il messaggio non parte", !vuota && live.roomNotes.isEmpty)
                let amico = MumbleListener(target: codice.target, username: "Marta-\(Int.random(in: 100...999))", room: codice)
                await amico.connect()
                await aspetta { live.audience == 1 }
                for testo in ["Sono in riunione, non posso parlare", "Ci vediamo alle 18 < 19? 👋"] { _ = await amico.write(testo) }
                await aspetta { live.unreadNotes == 2 }
                dico("due da leggere", live.unreadNotes == 2)
                let stanza = apri(LiveView(paywall: .constant(nil)).frame(width: 880, height: 640).background(Talky.coal))
                try? await Task.sleep(for: .seconds(1))
                scatta("7-da-leggere", stanza)
                let risposto = await live.writeNote("  Va bene,\n a dopo & buon lavoro ")
                dico("risposta su una riga", risposto && live.roomNotes.last?.text == "Va bene, a dopo & buon lavoro")
                let finestra = apri(RoomChat(accent: Talky.amber, onAccent: .black).background(Talky.coal))
                try? await Task.sleep(for: .seconds(1))
                dico("aperta la finestra sono letti", live.unreadNotes == 0)
                scatta("8-messaggi", finestra)
                if let suo = live.roomNotes.first(where: { !$0.mine }) { live.muteSender(of: suo) }
                _ = await amico.write("mi leggi ancora?")
                try? await Task.sleep(for: .seconds(1))
                dico("silenziato, i suoi spariscono", live.roomNotes.count == 1 && live.roomNotes[0].mine)
                live.leaveRoom()
                dico("usciti dalla stanza non resta niente", live.roomNotes.isEmpty)
                await amico.disconnect()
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
