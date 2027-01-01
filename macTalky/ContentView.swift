//creato da Andrea Piani - 01/08/26 - https://www.andreapiani.com - ContentView.swift
//  macTalky
//
//  Root: sidebar console + area operativa (Walkie / Radio) sopra lo sfondo
//  aurora Metal. Sidebar custom, niente NavigationSplitView di default —
//  la console deve sembrare un pezzo di hardware, non un file browser.

import SwiftUI
import AppKit

enum ConsoleSection: String, CaseIterable, Identifiable {
    case walkie
    case radio
    case live

    var id: String { rawValue }

    var title: String {
        switch self {
        case .walkie: return "Walkie"
        case .radio: return MacString.radio.text
        case .live: return HomeShop.shared.roomsOpen ? "Live HF · CB · POC" : "Live HF · CB"
        }
    }

    var icon: String {
        switch self {
        case .walkie: return "dot.radiowaves.left.and.right"
        case .radio: return "antenna.radiowaves.left.and.right"
        case .live: return "waveform"
        }
    }
}

struct ContentView: View {
    @ObservedObject private var shop = HomeShop.shared
    @EnvironmentObject private var engine: WalkieEngine
    @EnvironmentObject private var radio: RadioManager
    @EnvironmentObject private var iap: IAPManager
    @EnvironmentObject private var settings: SettingsManager

    @State private var section: ConsoleSection
    @State private var paywall: PaywallFocus?
    @State private var showOnboarding = false
    /// L'offerta a chi ha spento il rinnovo (Shared/Tour/Resta.swift).
    @StateObject private var resta = RestaOfferta.shared

    init() {
        // Launch argument `-mac_start_section radio` (via NSArgumentDomain):
        // usato da automazioni/screenshot per aprire su una sezione precisa.
        let raw = UserDefaults.standard.string(forKey: "mac_start_section") ?? ""
        _section = State(initialValue: ConsoleSection(rawValue: raw) ?? .walkie)
    }

    private var backdrop: ConsoleBackdrop {
        ConsoleBackdrop(rawValue: settings.backdropRaw) ?? .carbon
    }

    /// Gli sfondi Pro si sbloccano con Talky Pro O con il Themes Pack.
    private var hasThemeEntitlement: Bool {
        iap.isProUser || iap.hasThemesPack
    }

    var body: some View {
        console
            .onOpenURL(perform: openFromWidget)
            // I talky:// dei widget e dei controlli li prende la console gia'
            // aperta: senza, una WindowGroup puo' aprire una finestra nuova a
            // ogni URL. I lucchetti dei widget li aggiorna IAPManager.isProUser.
            .handlesExternalEvents(preferring: ["*"], allowing: ["*"])
    }

    /// talky://pro apre Talky Pro; talky://live/cb?hz=... e talky://live/hf?id=...
    /// arrivano dai widget e accendono la banda gia' sintonizzata;
    /// talky://walkie e talky://radio aprono la sezione.
    private func openFromWidget(_ url: URL) {
        guard url.scheme == "talky" else { return }
        switch url.host?.lowercased() {
        case "walkie":
            section = .walkie
            return
        case "radio":
            section = .radio
            return
        default:
            break
        }
        // talky://room/K7P2QX9A, dal link d'invito a una stanza privata.
        if url.host?.lowercased() == "room" {
            guard HomeShop.shared.roomsOpen, let room = TalkyRoom(code: url.lastPathComponent) else { return }
            section = .live
            LiveRadio.shared.joinRoom(room)
            return
        }
        guard url.host?.lowercased() == "live" else {
            paywall = iap.isProUser ? nil : .everything
            return
        }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let live = LiveRadio.shared
        section = .live
        if url.path.lowercased().hasPrefix("/cb") {
            if live.band != .cb { live.start(.cb) }
            if let hz = query.first(where: { $0.name == "hz" })?.value.flatMap(Int.init) { _ = live.tuneCB(hz: hz) }
        } else {
            if live.band != .hf { live.start(.hf) }
            if let id = query.first(where: { $0.name == "id" })?.value,
               let index = HFChannel.all.firstIndex(where: { $0.id == id }) { live.selectHF(index) }
        }
    }

    private var console: some View {
        ZStack {
            TacticalBackground(
                backdrop: backdrop,
                transmitting: engine.isTransmitting,
                receiving: engine.isReceiving
            )

            HStack(spacing: 0) {
                sidebar
                    .frame(width: 216)

                Divider()
                    .overlay(Talky.stroke)

                Group {
                    switch section {
                    case .walkie:
                        WalkieView(paywall: $paywall) {
                            section = .live
                            LiveRadio.shared.findVoice()
                        }
                    case .radio:
                        RadioView(paywall: $paywall)
                    case .live:
                        LiveView(paywall: $paywall)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .sheet(item: $paywall, onDismiss: {
            ReviewPrompt.shared.paywallClosed()
            radio.resumeAfterTaste()
        }) { focus in
            PaywallView(focus: focus)
                .onAppear { ReviewPrompt.shared.paywallOnScreen = true }
        }
        .sheet(isPresented: $showOnboarding, onDismiss: {
            // Chi sta ascoltando qualcuno se lo ritrova davanti, con la pagina
            // di Talky Pro aperta sopra.
            if LiveRadio.shared.isOn { section = .live }
            if !iap.isProUser { paywall = .onboarding }
        }) {
            OnboardingView {
                settings.hasSeenOnboarding = true
                if settings.autoStartNetwork { engine.start() }
            }
            .environmentObject(engine)
            .interactiveDismissDisabled()
        }
        .sheet(isPresented: Binding(get: { resta.proposta != nil },
                                    set: { if !$0 { resta.chiudi() } })) {
            RestaScheda(offerta: resta)
                .preferredColorScheme(.dark)
                .tint(Talky.amber)
        }
        .onAppear {
            if !settings.hasSeenOnboarding {
                showOnboarding = true
            }
        }
        .task {
            // Dopo il bootstrap StoreKit e l'eventuale onboarding gia' aperto.
            try? await Task.sleep(for: .seconds(5))
            await proponiResta()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task {
                // Una scadenza o un rimborso non arrivano da soli: si rilegge al rientro, come su iPhone.
                await iap.updateEntitlements()
                await proponiResta()
            }
        }
        .onChange(of: radio.blockedByPaywall, initial: true) { _, blocked in
            if blocked {
                paywall = .stations
                radio.blockedByPaywall = false
            }
        }
    }

    /// Mai al primo avvio (onboarding ancora da vedere quando l'app e'
    /// partita), mai sopra paywall, onboarding o un'altra finestra modale.
    private func proponiResta() async {
        await resta.controlla(perSempre: iap.hasLifetime, primaSessione: AppBootstrap.shared.primaSessione) {
            paywall != nil || showOnboarding || NSApp.keyWindow?.attachedSheet != nil || NSApp.modalWindow != nil
        }
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Brand
            VStack(alignment: .leading, spacing: 2) {
                Text("macTALKY")
                    .font(.vfd(19, weight: .heavy))
                    .spaziata(3)
                    .foregroundStyle(Talky.amber)
                    .shadow(color: Talky.amberDeep.opacity(0.6), radius: 8)
                Text(MacString.fieldConsole.text)
                    .font(.vfd(8, weight: .semibold))
                    .spaziata(2.4)
                    .foregroundStyle(Talky.dim)
            }
            .padding(.top, 48)
            .padding(.horizontal, 20)
            .padding(.bottom, 28)

            PanelLabel(MacString.modules.text)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)

            VStack(spacing: 4) {
                ForEach(ConsoleSection.allCases) { item in
                    sidebarRow(item)
                }
            }
            .padding(.horizontal, 12)

            Spacer()

            // Selettore sfondo tattico
            VStack(alignment: .leading, spacing: 8) {
                PanelLabel(MacString.backdrop.text)
                HStack(spacing: 8) {
                    ForEach(ConsoleBackdrop.allCases) { item in
                        backdropSwatch(item)
                    }
                }
                Text(backdrop.title.uppercased(with: MacString.locale))
                    .font(.vfd(8, weight: .semibold))
                    .spaziata(1.6)
                    .foregroundStyle(Talky.dim.opacity(0.8))
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 14)

            // Network status
            ConsolePanel(padding: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        StatusLamp(color: Talky.signal, on: engine.isNetworkActive)
                        Text(engine.isNetworkActive ? MacString.linkActive.text : MacString.linkDown.text)
                            .font(.vfd(10, weight: .bold))
                            .spaziata(1.2)
                            .foregroundStyle(engine.isNetworkActive ? Talky.signal : Talky.dim)
                        Spacer()
                    }
                    Text(MacString.count(engine.connectedPeerCount, one: .peerOne, many: .peerMany) + " · " + engine.status)
                        .font(.vfd(9))
                        .foregroundStyle(Talky.dim)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 10)

            // Pro upsell / badge + Impostazioni
            HStack(spacing: 8) {
                if iap.isProUser {
                    // Apre la pagina del Pro: cosa e' sbloccato e dove si trova.
                    Button { paywall = .everything } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "checkmark.seal.fill")
                                .foregroundStyle(Talky.amber)
                            Text("TALKY PRO")
                                .font(.vfd(10, weight: .bold))
                                .spaziata(1.5)
                                .foregroundStyle(Talky.amber)
                        }
                    }
                    .buttonStyle(.plain)
                    .help(Tour.text("tour.yourpro.open"))
                } else {
                    Button {
                        NSApp.keyWindow?.makeFirstResponder(nil)
                        withAnimation { showUpsell() }
                    } label: {
                        Text(MacString.unlockPro.text)
                    }
                    .buttonStyle(ChipButtonStyle(filled: true))
                }

                SettingsLink {
                    Image(systemName: "gearshape.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Talky.dim)
                        .padding(7)
                        .background(Talky.panelRaised.opacity(0.8), in: Circle())
                        .overlay(Circle().strokeBorder(Talky.stroke, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .help(MacString.settingsHelp.text)
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 18)
        }
        .background(Talky.panel.opacity(0.55))
        .background(.ultraThinMaterial)
    }

    private func showUpsell() {
        paywall = .everything
    }

    private func backdropSwatch(_ item: ConsoleBackdrop) -> some View {
        let selected = backdrop == item
        let locked = item.isPro && !hasThemeEntitlement

        return Button {
            if locked {
                paywall = .everything
            } else {
                withAnimation(.easeOut(duration: 0.25)) {
                    settings.backdropRaw = item.rawValue
                }
            }
        } label: {
            ZStack {
                Circle()
                    .fill(item.swatch.opacity(locked ? 0.35 : 0.9))
                    .frame(width: 18, height: 18)
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(Talky.coal)
                }
            }
            .overlay(
                Circle().strokeBorder(
                    selected ? Talky.text : Talky.stroke,
                    lineWidth: selected ? 2 : 1
                )
            )
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(item.isPro ? "\(item.title) (Pro)" : item.title)
    }

    private func sidebarRow(_ item: ConsoleSection) -> some View {
        let selected = section == item
        let lampOn = item == .walkie ? engine.connectedPeerCount > 0 : radio.isPlaying

        return Button {
            withAnimation(.easeOut(duration: 0.15)) { section = item }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: item.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .frame(width: 18)
                Text(item.title.uppercased(with: MacString.locale))
                    .font(.vfd(12, weight: .bold))
                    .spaziata(1.6)
                Spacer()
                StatusLamp(color: item == .walkie ? Talky.signal : Talky.amber, on: lampOn)
            }
            .foregroundStyle(selected ? Talky.text : Talky.dim)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Talky.panelRaised.opacity(0.9) : .clear)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Talky.stroke : .clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 9))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ContentView()
        .environmentObject(WalkieEngine.shared)
        .environmentObject(RadioManager.shared)
        .environmentObject(IAPManager.shared)
        .environmentObject(SettingsManager.shared)
}
