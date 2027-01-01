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

/// Quattro pagine: si sente una persona che sta parlando adesso, si vede come
/// si parlano due telefoni, come quello in mezzo fa da ponte, e si sceglie da
/// dove cominciare.
///
/// Fino alla 4.3 erano otto pagine di testo e il primo suono arrivava, forse,
/// dopo l'ultima: meta' di chi installava se ne andava senza aver sentito niente.
struct OnboardingView: View {
    @State private var currentPage = OnboardingView.startPage
    @State private var showingPermissions = false
    @State private var paywall: PaywallOpening?
    @State private var lastTrackedPage = -1
    @Binding var isOnboardingComplete: Bool
    /// Vero dal primo "Ascolta adesso": da li' il tasto pieno e' "Continua".
    @State private var hasListened = false

    @ObservedObject private var shop = HomeShop.shared
    private let choicePage = 4

    /// Solo Debug sul simulatore: `-screenshotOnboardingPage N` apre la pagina
    /// N, per controllare ogni pagina in ogni lingua senza sfogliarle a mano.
    private static var startPage: Int {
        #if DEBUG && targetEnvironment(simulator)
        return UserDefaults.standard.integer(forKey: "screenshotOnboardingPage")
        #else
        return firstPage
        #endif
    }

    /// I ricevitori dal vivo vogliono iOS 16: prima si comincia dai due telefoni.
    private static var firstPage: Int {
        if #available(iOS 16.0, *) { return 0 }
        return 1
    }

    /// Le stanze private vogliono iOS 16, come l'ascolto dal vivo.
    private var pages: [Int] {
        if #available(iOS 16.0, *) { return shop.roomsOpen ? [0, 1, 2, 3, choicePage] : [0, 1, 2, choicePage] }
        return [1, 2, choicePage]
    }

    private func turnPage(_ step: Int) {
        guard let here = pages.firstIndex(of: currentPage), pages.indices.contains(here + step) else { return }
        withAnimation { currentPage = pages[here + step] }
    }

    var body: some View {
        ZStack {
            Color("BackgroundColor")
                .ignoresSafeArea()

            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    ForEach(pages, id: \.self) { index in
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
                    if #available(iOS 16.0, *) {
                        ScrollableOnboardingPage { voicePage }.tag(0)
                    }
                    ScrollableOnboardingPage { TwoTalkyPage(isCurrent: currentPage == 1) }.tag(1)
                    ScrollableOnboardingPage { BridgePage(isCurrent: currentPage == 2) }.tag(2)
                    if #available(iOS 16.0, *), shop.roomsOpen {
                        ScrollableOnboardingPage { FamilyPage(isCurrent: currentPage == 3) }.tag(3)
                    }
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
        .onChange(of: shop.roomsOpen) { open in if !open, currentPage == 3 { currentPage = choicePage } }
        .sheet(isPresented: $showingPermissions) {
            PermissionsView { finish(.friend) }
                .interactiveDismissDisabled()
        }
        .fullScreenCover(item: $paywall, onDismiss: { finish(.solo) }) { opening in
            PaywallView(trigger: opening.trigger)
        }
    }

    @available(iOS 16.0, *)
    private var voicePage: some View {
        VoicePage(ink: Color("PrimaryTextColor"), paper: Color("BackgroundColor"),
                  words: PanoramaWords(overNoise: "live_pan_over_noise".localized,
                                       noiseOnly: "live_pan_noise_only".localized,
                                       waiting: Tour.text("voice_waiting")),
                  titleFont: .title.bold(), bodyFont: .body,
                  onTap: {
                      HapticManager.shared.lightTap()
                      hasListened = true
                      Funnel.log(Funnel.onboardingListenTapped)
                  },
                  onHeard: { seconds, kind in
                      Funnel.log(Funnel.onboardingListenPlaying, ["seconds": seconds, "kind": kind])
                  })
    }

    private var footer: some View {
        HStack {
            if currentPage > Self.firstPage {
                quietButton(OnboardingStrings.backButton) {
                    turnPage(-1)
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
            if currentPage == 0 && !hasListened {
                quietButton(OnboardingStrings.continueButton) {
                    turnPage(1)
                }
            } else {
                Button {
                    turnPage(1)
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
        .animation(.easeInOut(duration: 0.25), value: hasListened)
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
            // Il walkie si riprende l'audio: la voce smette prima del
            // microfono. `playAndRecord` la fermerebbe comunque, ma a meta'.
            if #available(iOS 16.0, *) { LiveRadio.shared.stop() }
            showingPermissions = true
        case .solo:
            // Chi e' da solo non usa il microfono: nessun permesso da chiedere
            // adesso, e la voce continua sotto la pagina di Talky Pro.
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
        UserDefaults.standard.set(false, forKey: "talky_is_radio_mode")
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
        Analytics.logEvent("onboarding_page_view", parameters: ["page_index": index, "pages": pages.count])
    }
}

// MARK: - Il ponte

/// La cosa che un walkie normale non fa: il telefono in mezzo passa la voce a
/// chi e' troppo lontano, anche fra un iPhone, un Android e un Mac.
private struct BridgePage: View {
    let isCurrent: Bool

    var body: some View {
        VStack(spacing: 24) {
            BridgeStage(ink: Color("PrimaryTextColor"), isRunning: isCurrent)
                .frame(height: 150)
                .padding(.horizontal, 28)

            VStack(spacing: 12) {
                Text(Tour.text("bridge_title"))
                    .font(.title.bold())
                Text(Tour.text("bridge_body"))
                    .font(.body)
                    .opacity(0.8)
            }
            .foregroundColor(Color("PrimaryTextColor"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 12) {
                PageNote(symbol: "point.3.connected.trianglepath.dotted", text: Tour.text("bridge_auto")).arrives(0, when: isCurrent)
                // Mac e Android parlano solo via TALKY1 su Bonjour/TCP: serve la
                // stessa rete Wi-Fi, a differenza del link Apple-to-Apple.
                PageNote(symbol: "wifi", text: OnboardingStrings.p2SameWiFi).arrives(1, when: isCurrent)
            }
            .padding(.horizontal, 28)
        }
        .padding(.vertical)
    }
}

/// Le stanze private, anche dal polso: quello che cercava chi usava
/// l'app Walkie-Talkie dell'Apple Watch con la famiglia.
private struct FamilyPage: View {
    let isCurrent: Bool

    var body: some View {
        VStack(spacing: 24) {
            FamilyStage(ink: Color("PrimaryTextColor"), isRunning: isCurrent)
                .frame(height: 130)
                .padding(.horizontal, 28)

            VStack(spacing: 12) {
                Text(Tour.text("family_title"))
                    .font(.title.bold())
                Text(Tour.text("family_body"))
                    .font(.body)
                    .opacity(0.8)
            }
            .foregroundColor(Color("PrimaryTextColor"))
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24)

            VStack(alignment: .leading, spacing: 12) {
                PageNote(symbol: "applewatch", text: Tour.text("family_watch")).arrives(0, when: isCurrent)
                PageNote(symbol: "star", text: Tour.text("family_free")).arrives(1, when: isCurrent)
            }
            .padding(.horizontal, 28)
        }
        .padding(.vertical)
    }
}

private struct PageNote: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundColor(Color("PrimaryTextColor").opacity(0.85))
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
/// adesso, chi e' da solo sa che per lui c'e' l'ascolto dal vivo.
private struct TwoTalkyPage: View {
    let isCurrent: Bool
    @State private var showInvite = false

    var body: some View {
        VStack(spacing: 24) {
            PhonesTalking(isRunning: isCurrent)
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
                PageNote(symbol: "hand.tap", text: OnboardingStrings.p3Body).arrives(0, when: isCurrent)
                PageNote(symbol: "wave.3.right", text: OnboardingStrings.twoTalkyRange).arrives(1, when: isCurrent)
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
}

/// Due telefoni che si passano la voce, una volta per uno.
struct PhonesTalking: View {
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
                pathButton(.friend, icon: "person.2.wave.2",
                           title: OnboardingStrings.startFriend,
                           detail: OnboardingStrings.startFriendDetail)
                pathButton(.solo, icon: "waveform",
                           title: OnboardingStrings.startSolo,
                           detail: OnboardingStrings.startSoloDetail)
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
