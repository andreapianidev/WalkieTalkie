//
//  OnboardingView.swift
//  WalkieTalkie
//
//  Created by Assistant on 12/07/25.
//

import SwiftUI
import AVFoundation
import Combine
import FirebaseAnalytics

/// Quattro pagine: si ascolta una radio vera, si vedono le bande dal vivo, si
/// capisce che il walkie vuole due Talky, si sceglie da dove cominciare.
///
/// Fino alla 4.3 erano otto pagine di testo e il primo suono arrivava, forse,
/// dopo l'ultima: meta' di chi installava se ne andava senza aver sentito niente.
struct OnboardingView: View {
    @State private var currentPage = OnboardingView.startPage
    @State private var showingPermissions = false
    @State private var paywall: PaywallOpening?
    @State private var lastTrackedPage = -1
    @Binding var isOnboardingComplete: Bool
    @ObservedObject private var radio = RadioManager.shared

    private let choicePage = 3

    /// Solo Debug sul simulatore: `-screenshotOnboardingPage N` apre la pagina
    /// N, per controllare ogni pagina in ogni lingua senza sfogliarle a mano.
    private static var startPage: Int {
        #if DEBUG && targetEnvironment(simulator)
        return UserDefaults.standard.integer(forKey: "screenshotOnboardingPage")
        #else
        return 0
        #endif
    }

    var body: some View {
        ZStack {
            Color("BackgroundColor")
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ForEach(0...choicePage, id: \.self) { index in
                        Capsule()
                            .fill(Color("PrimaryTextColor").opacity(index <= currentPage ? 1 : 0.25))
                            .frame(width: index == currentPage ? 24 : 8, height: 8)
                            .animation(.easeInOut(duration: 0.2), value: currentPage)
                    }
                }
                .padding(.top, 20)
                .accessibilityHidden(true)

                // Ogni pagina scorre invece di essere tagliata: la UI troncata
                // sugli schermi corti e' gia' costata recensioni da una stella.
                TabView(selection: $currentPage) {
                    ScrollableOnboardingPage { ListenPage(radio: radio) }.tag(0)
                    ScrollableOnboardingPage { LiveBandsPage(isCurrent: currentPage == 1) }.tag(1)
                    ScrollableOnboardingPage { TwoTalkyPage(isCurrent: currentPage == 2) }.tag(2)
                    ScrollableOnboardingPage { StartChoicePage(choose: choose) }.tag(choicePage)
                }
                .tabViewStyle(PageTabViewStyle(indexDisplayMode: .never))
                .animation(.easeInOut, value: currentPage)

                if currentPage < choicePage {
                    footer
                }
            }
            .frame(maxWidth: 620)
        }
        .onAppear { trackPageView(currentPage) }
        .onChange(of: currentPage) { trackPageView($0) }
        .sheet(isPresented: $showingPermissions) {
            PermissionsView { finish(.friend) }
                .interactiveDismissDisabled()
        }
        .fullScreenCover(item: $paywall, onDismiss: { finish(.solo) }) { opening in
            PaywallView(trigger: opening.trigger)
        }
    }

    private var footer: some View {
        HStack {
            if currentPage > 0 {
                quietButton(OnboardingStrings.backButton) {
                    withAnimation { currentPage -= 1 }
                }
            } else {
                quietButton(OnboardingStrings.skipButton) {
                    Analytics.logEvent("onboarding_skip", parameters: ["page_index": currentPage])
                    withAnimation { currentPage = choicePage }
                }
            }

            Spacer()

            // Finche' non suona niente il tasto grande e' "Ascolta adesso":
            // due inviti pieni sulla stessa pagina se la contenderebbero.
            if currentPage == 0 && radio.currentStation == nil {
                quietButton(OnboardingStrings.continueButton) {
                    withAnimation { currentPage += 1 }
                }
            } else {
                Button {
                    withAnimation { currentPage += 1 }
                } label: {
                    Text(OnboardingStrings.continueButton)
                        .fontWeight(.semibold)
                        .foregroundColor(Color("BackgroundColor"))
                        .padding(.horizontal, 32)
                        .padding(.vertical, 14)
                        .background(Capsule().fill(Color("PrimaryTextColor")))
                }
                .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
        }
        .frame(minHeight: 50)
        .animation(.easeInOut(duration: 0.25), value: radio.currentStation?.id)
        .padding(.horizontal, 24)
        .padding(.top, 8)
        .padding(.bottom, 24)
    }

    private func quietButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .foregroundColor(Color("PrimaryTextColor").opacity(0.7))
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
        }
    }

    // MARK: Le due strade

    private func choose(_ path: OnboardingStartPath) {
        switch path {
        case .friend:
            // Il walkie si riprende l'audio: la radio smette prima del
            // microfono. `playAndRecord` la fermerebbe comunque, ma a meta'.
            radio.stopRadio()
            showingPermissions = true
        case .solo:
            // Chi e' da solo non usa il microfono: nessun permesso da chiedere
            // adesso, e la radio continua sotto la pagina di Talky Pro.
            if IAPManager.shared.isProUser || IAPManager.shared.hasLifetime {
                finish(.solo)
            } else {
                PaywallTriggerManager.shared.onboardingPaywallShown()
                paywall = PaywallOpening(trigger: PaywallFocus.onboardingTrigger)
            }
        }
    }

    private func finish(_ path: OnboardingStartPath) {
        UserDefaults.standard.set(path.rawValue, forKey: OnboardingStartPath.key)
        // Scritta prima che nasca ContentView: con la radio accesa il microfono
        // e la Rete locale aspettano che si apra il walkie.
        UserDefaults.standard.set(path == .solo, forKey: "talky_is_radio_mode")
        // Chi installa adesso ha appena visto tutto: le novita' della versione
        // sono per chi aggiorna.
        WhatsNew.markSeen()
        // La fine dell'onboarding la registra gia' WalkieTalkieApp
        // (first_onboarding_complete); qui solo la strada scelta.
        Funnel.log(Funnel.onboardingPath, ["path": path.rawValue])
        isOnboardingComplete = true
    }

    private func trackPageView(_ index: Int) {
        guard index != lastTrackedPage else { return }
        lastTrackedPage = index
        // `pages` distingue questi numeri da quelli dell'onboarding a otto pagine.
        Analytics.logEvent("onboarding_page_view", parameters: ["page_index": index, "pages": choicePage + 1])
    }
}

// MARK: - Ascolto vero

/// Un tasto solo: al tocco parte una radio del Paese di chi ha il telefono in
/// mano. L'audio non parte da solo, chi apre Talky in ufficio non lo perdona.
private struct ListenPage: View {
    @ObservedObject var radio: RadioManager
    @State private var tappedAt: Date?
    @State private var hasPlayed = false

    private var isOnAir: Bool { radio.isPlaying && !radio.isBuffering && radio.currentStation != nil }
    private var hasFailed: Bool { radio.currentStation != nil && !radio.isPlaying && !radio.isBuffering }

    var body: some View {
        VStack(spacing: 26) {
            if let station = radio.currentStation {
                receiver(station)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
            } else {
                listenButton
                    .transition(.scale(scale: 1.1).combined(with: .opacity))
            }

            VStack(spacing: 12) {
                Text(title)
                    .font(.largeTitle.bold())
                    .minimumScaleFactor(0.7)
                Text(detail)
                    .font(.title3)
                    .opacity(0.75)
            }
            .foregroundColor(Color("PrimaryTextColor"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)
        }
        .padding(.vertical)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: radio.currentStation == nil)
        .onReceive(radio.$isBuffering.combineLatest(radio.$isPlaying)) { buffering, playing in
            guard playing, !buffering, !hasPlayed, let tappedAt, let station = radio.currentStation else { return }
            hasPlayed = true
            Funnel.log(Funnel.onboardingListenPlaying, [
                "country": station.country,
                "seconds": Int(Date().timeIntervalSince(tappedAt).rounded())
            ])
        }
    }

    private var title: String {
        if hasFailed { return OnboardingStrings.listenFailedTitle }
        return radio.currentStation == nil ? OnboardingStrings.listenTitle : OnboardingStrings.listenLiveTitle
    }

    private var detail: String {
        if hasFailed { return OnboardingStrings.listenFailedBody }
        return radio.currentStation == nil ? OnboardingStrings.listenBody : OnboardingStrings.listenLiveBody
    }

    private var listenButton: some View {
        Button {
            HapticManager.shared.lightTap()
            tappedAt = Date()
            Funnel.log(Funnel.onboardingListenTapped)
            radio.playFirstStation()
        } label: {
            ZStack {
                BroadcastRings()
                    .frame(width: 270, height: 270)
                Circle()
                    .fill(Color("PrimaryTextColor"))
                    .frame(width: 148, height: 148)
                VStack(spacing: 6) {
                    Image(systemName: "play.fill")
                        .font(.system(size: 40))
                    Text(OnboardingStrings.listenButton)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                .foregroundColor(Color("BackgroundColor"))
                .frame(width: 124)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(OnboardingStrings.listenButton)
    }

    private func receiver(_ station: RadioStation) -> some View {
        VStack(spacing: 14) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Text(station.flagEmoji)
                        .font(.system(size: 34))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(station.name)
                            .font(.headline)
                            .foregroundColor(.white)
                        Text("\(station.countryName) · \(station.genre)")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.65))
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    if radio.isBuffering { ProgressView().tint(.yellow) }
                }
                TuningScale(position: Self.dialPosition(of: station), settled: isOnAir)
                    .frame(height: 38)
                RadioScopeScreen(radio: radio)
                    .frame(height: 130)
            }
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.black))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Color.white.opacity(0.15), lineWidth: 1))

            Button {
                HapticManager.shared.lightTap()
                radio.playAnotherFreeStation()
            } label: {
                Label(OnboardingStrings.listenAnother, systemImage: "forward.fill")
                    .font(.body.weight(.semibold))
                    .foregroundColor(Color("PrimaryTextColor"))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().stroke(Color("PrimaryTextColor").opacity(0.5), lineWidth: 1.5))
            }
        }
        .padding(.horizontal, 24)
    }

    /// Dove si ferma l'ago: la frequenza FM della stazione, o un punto fisso
    /// ricavato dal numero per quelle che esistono solo in rete.
    private static func dialPosition(of station: RadioStation) -> CGFloat {
        if let mhz = Double(station.frequency), (87.5...108).contains(mhz) {
            return CGFloat((mhz - 87.5) / 20.5)
        }
        return 0.1 + CGFloat(station.id * 37 % 80) / 100
    }
}

/// Le onde che partono dal tasto finche' non lo si tocca.
private struct BroadcastRings: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let phase = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate / 3.2
                let inner = 74.0, outer = Double(min(size.width, size.height)) / 2 - 2
                for ring in 0..<3 {
                    let t = (phase + Double(ring) / 3).truncatingRemainder(dividingBy: 1)
                    let radius = inner + (outer - inner) * t
                    let circle = Path(ellipseIn: CGRect(x: size.width / 2 - radius, y: size.height / 2 - radius,
                                                        width: radius * 2, height: radius * 2))
                    context.stroke(circle, with: .color(Color("PrimaryTextColor").opacity(0.55 * (1 - t))), lineWidth: 2.5)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// La scala di una radio: l'ago corre alla stazione e, finche' lo stream non
/// arriva, oscilla come quando si cerca il punto giusto con la manopola.
private struct TuningScale: View {
    let position: CGFloat
    let settled: Bool
    @State private var needle: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Canvas { context, size in
                    for tick in 0...40 {
                        let x = 1 + CGFloat(tick) / 40 * (size.width - 2)
                        let height = size.height * (tick % 5 == 0 ? 0.6 : 0.32)
                        context.fill(Path(CGRect(x: x - 0.5, y: size.height - height, width: 1, height: height)),
                                     with: .color(.white.opacity(tick % 5 == 0 ? 0.6 : 0.3)))
                    }
                }
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(settled ? Color.yellow : Color.orange)
                    .frame(width: 3)
                    .offset(x: needle * (proxy.size.width - 3))
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
        .onAppear { move() }
        .onChange(of: position) { _ in move() }
        .onChange(of: settled) { _ in move() }
    }

    private func move() {
        if reduceMotion {
            needle = position
        } else if settled {
            withAnimation(.spring(response: 0.7, dampingFraction: 0.55)) { needle = position }
        } else {
            needle = max(0, position - 0.07)
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                needle = min(1, position + 0.07)
            }
        }
    }
}

// MARK: - Bande dal vivo

/// La radio vera: tre bande che si ascoltano da ricevitori e server pubblici.
private struct LiveBandsPage: View {
    let isCurrent: Bool

    var body: some View {
        VStack(spacing: 24) {
            SpectrumSketch(isRunning: isCurrent)
                .frame(height: 150)
                .padding(.horizontal, 24)

            VStack(spacing: 12) {
                Text(OnboardingStrings.liveTitle)
                    .font(.title.bold())
                Text(OnboardingStrings.liveSubtitle)
                    .font(.body)
                    .opacity(0.75)
            }
            .foregroundColor(Color("PrimaryTextColor"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 14) {
                bandRow("HF", OnboardingStrings.liveHF).arrives(0, when: isCurrent)
                bandRow("CB", OnboardingStrings.liveCB).arrives(1, when: isCurrent)
                bandRow("POC", OnboardingStrings.livePOC).arrives(2, when: isCurrent)
            }
            .padding(.horizontal, 28)

            Text(String(format: OnboardingStrings.liveNote, FreeListening.secondsPerDay / 60))
                .font(.footnote)
                .foregroundColor(Color("PrimaryTextColor").opacity(0.65))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
        }
        .padding(.vertical)
    }

    private func bandRow(_ band: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text(band)
                .font(.system(size: 13, weight: .heavy, design: .monospaced))
                .foregroundColor(.yellow)
                .frame(width: 46, height: 26)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.black))
            Text(text)
                .font(.subheadline)
                .foregroundColor(Color("PrimaryTextColor"))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private extension View {
    /// Le righe entrano una dopo l'altra quando la pagina arriva a schermo.
    func arrives(_ order: Int, when shown: Bool) -> some View {
        modifier(Arrival(order: order, shown: shown))
    }
}

private struct Arrival: ViewModifier {
    let order: Int
    let shown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(shown || reduceMotion ? 1 : 0)
            .offset(y: shown || reduceMotion ? 0 : 18)
            .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8).delay(0.15 + Double(order) * 0.14),
                       value: shown)
    }
}

/// Uno schizzo dello schermo HF/CB: la traccia dello spettro sopra e la
/// cascata sotto, con due portanti. E' un disegno e non un segnale vero:
/// l'onboarding non si collega a nessun ricevitore.
private struct SpectrumSketch: View {
    let isRunning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12, paused: reduceMotion || !isRunning)) { timeline in
            // Una riga di cascata ogni dodicesimo di secondo, come sul display vero.
            sketch(scroll: reduceMotion ? 0 : Int(timeline.date.timeIntervalSinceReferenceDate * 12) % 100_000)
        }
        .background(Color.black)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityHidden(true)
    }

    private func sketch(scroll: Int) -> some View {
        Canvas { ctx, size in
            let w = size.width, h = size.height, split = h * 0.38
            let carriers: [(CGFloat, CGFloat)] = [(0.32, 0.31), (0.61, 0.17)]
            func level(_ x: CGFloat, _ row: Int) -> CGFloat {
                let noise = (sin(x * 61 + CGFloat(row) * 1.7) + sin(x * 23 + CGFloat(row) * 0.9)) * 0.08
                // Le due voci vanno e vengono, ognuna col suo ritmo.
                var peaks: CGFloat = 0
                for (center, pace) in carriers {
                    let voice: CGFloat = 0.6 + 0.4 * sin(CGFloat(row) * pace)
                    peaks += max(0, 1 - abs(x - center) * 40) * voice
                }
                return min(1, 0.2 + noise + peaks * 0.7)
            }
            let rows = 22
            let rowH = (h - split) / CGFloat(rows)
            for row in 0..<rows {
                var x: CGFloat = 0
                while x < w {
                    let v = level(x / w, scroll - row)
                    ctx.fill(Path(CGRect(x: x, y: split + CGFloat(row) * rowH, width: 3, height: rowH + 0.5)),
                             with: .color(Color(red: 1, green: 0.78, blue: 0).opacity(Double(v) * 0.9)))
                    x += 3
                }
            }
            var line = Path()
            var x: CGFloat = 0
            while x <= w {
                let y = split - 4 - level(x / w, scroll) * (split - 8)
                if x == 0 { line.move(to: CGPoint(x: x, y: y)) } else { line.addLine(to: CGPoint(x: x, y: y)) }
                x += 2
            }
            ctx.stroke(line, with: .color(.yellow), lineWidth: 1.5)
        }
    }
}

// MARK: - Contenitore scrollabile

/// Centra la pagina quando ci sta e la lascia scorrere quando non ci sta.
/// `minHeight` legato all'altezza disponibile evita che le pagine corte si
/// incollino in alto, che e' l'effetto collaterale tipico di uno ScrollView.
private struct ScrollableOnboardingPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                // Altezza ideale prima del minHeight: senza, la pagina riceveva
                // l'altezza dello schermo e i testi lunghi (cinese, thai,
                // italiano, turco sul 17e) venivano troncati con "..." invece
                // di andare a capo e far scorrere la pagina.
                content
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: proxy.size.height)
            }
        }
    }
}

// MARK: - Due Talky

/// Il walkie parla solo con un altro dispositivo che ha Talky, e solo vicino.
/// Con l'invito a portata di mano: chi e' con un amico gliela fa installare
/// adesso, chi e' da solo sa che per lui ci sono la radio e l'ascolto dal vivo.
private struct TwoTalkyPage: View {
    let isCurrent: Bool
    @State private var showInvite = false

    var body: some View {
        VStack(spacing: 24) {
            TwoPhones(isRunning: isCurrent)
                .frame(height: 130)
                .padding(.horizontal, 36)

            VStack(spacing: 12) {
                Text(OnboardingStrings.twoTalkyTitle)
                    .font(.title.bold())
                Text(OnboardingStrings.twoTalkyBody)
                    .font(.body)
                    .opacity(0.8)
            }
            .foregroundColor(Color("PrimaryTextColor"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 10) {
                note("hand.tap", OnboardingStrings.p3Body).arrives(0, when: isCurrent)
                note("wave.3.right", OnboardingStrings.twoTalkyRange).arrives(1, when: isCurrent)
                // Mac e Android parlano solo via TALKY1 su Bonjour/TCP: serve la
                // stessa rete Wi-Fi, a differenza del link Apple-to-Apple.
                note("wifi", OnboardingStrings.p2SameWiFi).arrives(2, when: isCurrent)
            }
            .padding(.horizontal, 28)

            Button {
                showInvite = true
            } label: {
                Label("invite_button".localized, systemImage: "qrcode")
                    .font(.body.weight(.semibold))
                    .foregroundColor(Color("PrimaryTextColor"))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(Capsule().stroke(Color("PrimaryTextColor").opacity(0.5), lineWidth: 1.5))
            }
        }
        .padding(.vertical)
        .sheet(isPresented: $showInvite) { InviteSheet(source: "onboarding") }
    }

    private func note(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: symbol)
                .font(.footnote)
                .frame(width: 18)
            Text(text)
                .font(.footnote)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundColor(Color("PrimaryTextColor").opacity(0.75))
    }
}

/// Due telefoni che si passano la voce, una volta per uno.
private struct TwoPhones: View {
    let isRunning: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let turn = 1.8

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !isRunning)) { timeline in
            let time = reduceMotion ? turn / 2 : timeline.date.timeIntervalSinceReferenceDate
            let fromLeft = Int(time / turn).isMultiple(of: 2)
            let progress = time.truncatingRemainder(dividingBy: turn) / turn
            HStack(spacing: 8) {
                phone(talking: fromLeft)
                Canvas { context, size in
                    for wave in 0..<4 {
                        let t = progress * 1.5 - Double(wave) * 0.12
                        guard (0...1).contains(t) else { continue }
                        let x = (fromLeft ? t : 1 - t) * size.width
                        let height = size.height * (0.25 + 0.12 * Double(3 - wave))
                        var arc = Path()
                        let bulge: CGFloat = fromLeft ? 10 : -10
                        arc.move(to: CGPoint(x: x - bulge / 2, y: size.height / 2 - height / 2))
                        arc.addQuadCurve(to: CGPoint(x: x - bulge / 2, y: size.height / 2 + height / 2),
                                         control: CGPoint(x: x + bulge, y: size.height / 2))
                        context.stroke(arc, with: .color(Color("PrimaryTextColor").opacity(sin(t * .pi))),
                                       style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    }
                }
                phone(talking: !fromLeft)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func phone(talking: Bool) -> some View {
        RoundedRectangle(cornerRadius: 14, style: .continuous)
            .fill(Color.black)
            .frame(width: 66, height: 126)
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.25), lineWidth: 1.5))
            .overlay {
                Image(systemName: talking ? "mic.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundColor(talking ? .black : .yellow)
                    .frame(width: 46, height: 46)
                    .background(Circle().fill(talking ? Color.yellow : Color.white.opacity(0.12)))
            }
    }
}

// MARK: - Da dove si comincia

/// Prima di qualunque permesso: a chi e' da solo il microfono non serve, e
/// glielo si chiede solo se un giorno apre il walkie.
private struct StartChoicePage: View {
    let choose: (OnboardingStartPath) -> Void

    var body: some View {
        VStack(spacing: 22) {
            Text(OnboardingStrings.startTitle)
                .font(.title.bold())
                .foregroundColor(Color("PrimaryTextColor"))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            VStack(spacing: 14) {
                pathButton(.solo, icon: "radio",
                           title: OnboardingStrings.startSolo,
                           detail: OnboardingStrings.startSoloDetail)
                pathButton(.friend, icon: "person.2.wave.2",
                           title: OnboardingStrings.startFriend,
                           detail: OnboardingStrings.startFriendDetail)
            }
            .padding(.horizontal, 20)
        }
        .padding(.vertical)
    }

    private func pathButton(_ path: OnboardingStartPath, icon: String, title: String, detail: String) -> some View {
        Button { choose(path) } label: {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: icon)
                    .font(.title2)
                    .frame(width: 34)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                    Text(detail)
                        .font(.subheadline)
                        .opacity(0.75)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward")
                    .font(.subheadline.weight(.semibold))
                    .padding(.top, 4)
            }
            .foregroundColor(Color("PrimaryTextColor"))
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color("SurfaceColor")))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color("PrimaryTextColor").opacity(0.15), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Permesso del microfono

/// Dove porta l'ultima scelta dell'onboarding. ContentView la legge una volta
/// alla prima comparsa e la cancella.
enum OnboardingStartPath: String {
    case friend, solo

    static let key = "talky_onboarding_start_path"

    static func consume() -> OnboardingStartPath? {
        let defaults = UserDefaults.standard
        guard let raw = defaults.string(forKey: key) else { return nil }
        defaults.removeObject(forKey: key)
        return OnboardingStartPath(rawValue: raw)
    }
}

/// Solo per chi ha un amico vicino. Un'altra scheda non si apre da qui: dopo la
/// risposta di iOS, qualunque sia, si va al walkie.
struct PermissionsView: View {
    let onAnswered: () -> Void

    @State private var isRequestingPermissions = false
    @State private var microphonePermissionGranted = AVAudioSession.sharedInstance().recordPermission == .granted

    var body: some View {
        ZStack {
            Color("BackgroundColor")
                .ignoresSafeArea()
            permissionStep
        }
    }

    private var permissionStep: some View {
        VStack(spacing: 28) {
            Image(systemName: "lock.shield")
                .font(.system(size: 72, weight: .light))
                .foregroundColor(Color("PrimaryTextColor"))
                .padding(.top, 20)

            VStack(spacing: 12) {
                Text(OnboardingStrings.micTitle)
                    .font(.title.bold())
                    .foregroundColor(Color("PrimaryTextColor"))
                    .multilineTextAlignment(.center)

                Text(OnboardingStrings.permissionsDescription)
                    .font(.body)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.75))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
            }

            // Le notifiche non si chiedono qui: le chiede NotificationManager
            // dopo il primo uso riuscito, quando si capisce a cosa servono.
            PermissionRow(
                icon: "mic.fill",
                title: OnboardingStrings.microphonePermission,
                subtitle: OnboardingStrings.microphonePermissionWhy,
                isGranted: microphonePermissionGranted
            )
            .padding(.horizontal, 20)

            Spacer()

            // Linea guida 5.1.1(iv): il bottone che precede il prompt di
            // sistema non deve spingere verso il si', quindi "Continua" e
            // mai "Consenti" (rifiuto iOS 2.44, 9 ago 2026, stesso
            // rilievo gia' preso su macOS il 6 agosto). Il testo
            // esplicativo sopra invece e' consentito e va tenuto.
            VStack(spacing: 12) {
                Button(action: requestPermissions) {
                    HStack {
                        if isRequestingPermissions {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: Color("BackgroundColor")))
                                .scaleEffect(0.8)
                        } else {
                            Text(OnboardingStrings.continueButton)
                                .fontWeight(.semibold)
                        }
                    }
                    .foregroundColor(Color("BackgroundColor"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Color("PrimaryTextColor"))
                    .cornerRadius(25)
                }
                .disabled(isRequestingPermissions)

                // Niente "Salta" qui: la 5.1.1(iv) vuole che dopo il
                // messaggio esplicativo si arrivi SEMPRE al prompt di
                // sistema, e questo bottone permetteva di rimandarlo.
                // Nessuno resta bloccato: requestPermissions() va avanti
                // comunque, anche se l'utente rifiuta o se il permesso era
                // gia' stato deciso e il prompt non riappare.
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
    }

    private func requestPermissions() {
        isRequestingPermissions = true

        AVAudioSession.sharedInstance().requestRecordPermission { granted in
            DispatchQueue.main.async {
                microphonePermissionGranted = granted
                isRequestingPermissions = false
                Analytics.logEvent(
                    granted ? "permission_mic_granted" : "permission_mic_denied",
                    parameters: nil
                )
                onAnswered()
            }
        }
    }
}

private struct PermissionRow: View {
    let icon: String
    let title: String
    let subtitle: String
    let isGranted: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(Color("PrimaryTextColor"))
                .frame(width: 28)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundColor(Color("PrimaryTextColor"))

                Text(subtitle)
                    .font(.footnote)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Image(systemName: isGranted ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundColor(isGranted ? .green : Color("PrimaryTextColor").opacity(0.3))
                .padding(.top, 2)
        }
        .padding(14)
        .background(Color("SurfaceColor"))
        .cornerRadius(12)
    }
}

#Preview {
    OnboardingView(isOnboardingComplete: .constant(false))
}
