//creato da Andrea Piani - 12/07/25 - https://www.andreapiani.com - ContentView.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 12/07/25.
//

import SwiftUI
import MultipeerConnectivity
import AudioToolbox
import AVFoundation
import Combine

struct ContentView: View {
    @StateObject private var multipeerManager = MultipeerManager()
    @StateObject private var audioManager = AudioManager.shared
    @ObservedObject private var lastVoice = LastVoice.shared
    @StateObject private var radioManager = RadioManager.shared
    @StateObject private var notificationManager = NotificationManager.shared
    @StateObject private var hapticManager = HapticManager.shared
    @StateObject private var settingsManager = SettingsManager.shared
    @StateObject private var sleepTimerManager = SleepTimerManager.shared
    @StateObject private var crossPlatformManager = TalkyCrossPlatformManager.shared
    @EnvironmentObject private var adManager: AdManager
    @ObservedObject private var iapManager = IAPManager.shared
    @State private var frequencyChangeCount = 0
    @State private var interstitialDebounceTask: Task<Void, Never>?
    @State private var isTransmitting = false
    private let frequency = "428.283"
    @State private var showingPermissionAlert = false
    @AppStorage("talky_is_radio_mode") private var isRadioMode = false
    @State private var frequencyChangeAnimation = false
    @State private var showBrowser = false
    @State private var showSleepTimer = false
    /// Il paywall a schermo e da dove è stato aperto.
    @State private var paywall: PaywallOpening?
    /// Il walkie ha gia' cominciato a cercare gli altri in questa sessione.
    @State private var walkieOpened = false
    @State private var showInvite = false
    /// La guida al primo collegamento, con la schermata da cui si e' aperta.
    @State private var pairingGuide: PairingGuideOpening?
    /// Una volta per avvio: chi la chiude non se la ritrova a ogni cambio di banda.
    @State private var guideOffered = false
    @State private var showModeSwitchHint = false
    @AppStorage("isOnboardingComplete") private var isOnboardingComplete = false
    
    /// Canale locale fra telefoni vicini, oppure ascolto dal vivo HF o POC.
    /// Le 19 "frequenze" di prima suonavano clip registrate: tolte nella 3.0.
    @State private var walkieBand: WalkieBand = .local
    @ObservedObject private var shop = HomeShop.shared
    @State private var showLiveChannels = false
    @State private var selectedTab: Int = {
        #if DEBUG && targetEnvironment(simulator)
        // `-screenshotTab N`: apre direttamente una scheda, per le prove.
        return UserDefaults.standard.integer(forKey: "screenshotTab")
        #else
        return 0
        #endif
    }()

    /// iPhone SE/8 e simili (≤667pt): il layout a misure fisse sforava lo schermo
    /// e la tab bar risultava tagliata/irraggiungibile (recensioni App Store).
    /// Si misura la finestra, non `UIScreen.main`: sul Duo gli schermi sono due.
    private var isCompactHeight: Bool { windowSize.height > 0 && windowSize.height < 700 }
    @State private var windowSize: CGSize = .zero
    @Environment(\.horizontalSizeClass) private var horizontalSize
    @Environment(\.verticalSizeClass) private var verticalSize

    /// Display interno del Duo e iPad a schermo intero: la radio a due pannelli.
    /// Su iPad in Split View la larghezza torna compact e si torna alla colonna.
    private var isWide: Bool {
        horizontalSize == .regular && verticalSize == .regular && windowSize.width >= 700
    }
    @State private var showingConnectionAlert = false
    @State private var showingErrorAlert = false
    @State private var isPoweredOn = true
    /// Altezza vera della barra in basso, promozione di Etere.AI e testo grande
    /// compresi. Prima lo spazio riservato era fisso (80 o 100 pt) e con la
    /// promozione sopra la barra ne servivano circa 145: l'ultima parte della
    /// schermata finiva coperta ("setting option is cropped", iPhone 15 Pro).
    @State private var tabBarHeight: CGFloat = 0
    @State private var showWhatsNew = false
    /// Il bordo alto del tasto Parla sullo schermo: l'aiuto del primo avvio gli sta sopra, mai davanti.
    @State private var talkButtonTop: CGFloat = 0
    @State private var bandGuide: WalkieBand?
    @State private var whatsNewAppeared = false
    /// Chi arriva dall'onboarding con "Sono da solo" e' gia' sulla CB: il
    /// suggerimento del selettore in alto gli toglierebbe la parola alla radio.
    @State private var skipModeHintThisSession = false

    private var connectedWalkiePeerCount: Int {
        multipeerManager.connectedPeers.count + crossPlatformManager.connectedPeerCount
    }

    private var hasWalkieConnection: Bool {
        connectedWalkiePeerCount > 0
    }

    private var walkieConnectionStatusText: String {
        if connectedWalkiePeerCount == 0 {
            // "Disconnesso" a chi non si e' mai collegato suona come un guasto.
            let status = multipeerManager.connectionStatus
            return status == "status.disconnected".localized ? Tour.text("walkie_alone") : status
        }
        if crossPlatformManager.connectedPeerCount > 0 && multipeerManager.connectedPeers.isEmpty {
            return String(format: "status.connected_crossplatform".localized, crossPlatformManager.connectedPeerCount)
        }
        if crossPlatformManager.connectedPeerCount > 0 {
            return String(format: "status.connected_mixed".localized,
                          connectedWalkiePeerCount,
                          crossPlatformManager.connectedPeerCount)
        }
        return multipeerManager.connectionStatus
    }
    
    var body: some View {
        GeometryReader { geometry in
            ZStack {
                // Contenuto principale
                VStack(spacing: 0) {
                    if selectedTab == 0 {
                        // Main walkie talkie view. Sugli schermi bassi la
                        // colonna scorre se non ci sta (radio + testo grande),
                        // invece di spingere l'header sotto la barra di stato.
                        if isCompactHeight || (Self.scrollsOnlyWhenNeeded && !isWide) {
                            FitOrScroll(scrollDisabled: isTransmitting) {
                                walkieMainColumn
                            }
                        } else {
                            walkieMainColumn
                        }
                    } else if selectedTab == 1 {
                        // Explore view
                        ExploreView(multipeerManager: multipeerManager, onListenCB: listenCBAction, onRooms: roomsAction,
                                    onGuide: { openGuide("explore") })
                    } else if selectedTab == 2 {
                        // Friends/Connections view
                        ConnectionsView(multipeerManager: multipeerManager)
                    } else if selectedTab == 3 {
                        // Settings view
                        SettingsView(audioManager: audioManager)
                    } else {
                        // Placeholder per altri tab
                        VStack {
                            Spacer()
                            Text("coming_soon".localized)
                            .font(.title)
                            .foregroundColor(.black)
                        Text(getTabTitle(selectedTab))
                            .font(.subheadline)
                            .foregroundColor(.black.opacity(0.7))
                            Spacer()
                        }
                    }

                    // Spazio per la tab bar: la sua altezza misurata, oppure
                    // la stima di prima finche' non e' stata misurata.
                    Spacer()
                        .frame(height: tabBarHeight > 0 ? tabBarHeight : (isCompactHeight ? 80 : 100))
                }
                .frame(maxWidth: isWide && selectedTab == 0 ? Self.wideWidth : Self.columnWidth)
                .frame(maxWidth: .infinity)
                .environment(\.talkyCompactHeight, isCompactHeight)

                // Tab bar fissa in basso
                VStack {
                    Spacer()
                    tabBarView
                        .background(GeometryReader { proxy in
                            Color.clear.preference(key: TabBarHeightKey.self, value: proxy.size.height)
                        })
                }
                .onPreferenceChange(TabBarHeightKey.self) { tabBarHeight = $0 }
                .frame(maxWidth: Self.columnWidth)
                .frame(maxWidth: .infinity)

                // First-run coach overlay (non-blocking), one tip at a time.
                if !settingsManager.hasSeenFirstRunCoach && !showModeSwitchHint && selectedTab == 0 && !isRadioMode && walkieBand == .local {
                    FirstRunCoachView(
                        connectedPeersCount: connectedWalkiePeerCount,
                        isTransmitting: isTransmitting,
                        spaceBelow: talkButtonTop > 0 ? geometry.frame(in: .global).maxY - talkButtonTop + 12 : 220,
                        onGoToExplore: {
                            withAnimation { selectedTab = 1 }
                        },
                        onDismiss: dismissFirstRunCoach
                    )
                }

                // Mode switch discovery hint (one-time, after onboarding)
                if showModeSwitchHint {
                    ModeSwitchHintOverlay(
                        isShown: $showModeSwitchHint,
                        onTryRadio: hasWalkieConnection ? nil : { switchMode(toRadio: true) }
                    )
                        .zIndex(100)
                        .transition(.opacity)
                }

                // Rewarded CTA pill: shown for 8s after the user sees an interstitial.
                // Gives users who just experienced an ad a one-tap path to remove them.
                if adManager.showRewardedPill {
                    rewardedPillOverlay
                        .zIndex(90)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .onPreferenceChange(TalkButtonTopKey.self) { talkButtonTop = $0 }
            .onAppear {
                applyOnboardingStartPath()
                maybeShowModeSwitchHint()
                restorePersistedAudioMode()
                windowSize = Self.window(geometry)
                presentWhatsNewWhenFree()
            }
            .onChange(of: geometry.size) { _ in
                windowSize = Self.window(geometry)
            }
        }
        // Sfondo del tema (animato per blackHole e galaxy) dietro tutto lo
        // schermo, barra di stato compresa: messo dentro il GeometryReader
        // si fermava sotto l'ora e in modalita' chiara lasciava una fascia
        // bianca sopra il walkie giallo.
        .background(AnimatedBackgroundView().ignoresSafeArea())
    }

    /// Larghezza massima della colonna. Su iPad il layout del telefono steso su
    /// tutto lo schermo dava display lunghi due metri e testi minuscoli: la
    /// radio resta della sua misura e si centra.
    private static let columnWidth: CGFloat = 720

    /// Da iOS 16.4 uno ScrollView che non ha niente da scorrere sta fermo
    /// (`scrollBounceBehavior(.basedOnSize)`), quindi la colonna del walkie puo'
    /// stare in `FitOrScroll` su ogni altezza: scorre solo se non ci sta (testo
    /// grande, promozione sopra la barra). Prima di 16.4 rimbalzerebbe sempre e
    /// si mangerebbe il trascinamento del PTT, quindi li' resta ai soli schermi bassi.
    private static var scrollsOnlyWhenNeeded: Bool {
        if #available(iOS 16.4, *) { return true }
        return false
    }
    /// Con i due pannelli: abbastanza per due colonne da radio, non di piu'.
    private static let wideWidth: CGFloat = 1180

    private static func window(_ geometry: GeometryProxy) -> CGSize {
        CGSize(width: geometry.size.width + geometry.safeAreaInsets.leading + geometry.safeAreaInsets.trailing,
               height: geometry.size.height + geometry.safeAreaInsets.top + geometry.safeAreaInsets.bottom)
    }

    /// La schermata principale del walkie: header, stato, display, comandi e PTT.
    /// Sugli schermi larghi i comandi e lo schermo stanno affiancati.
    @ViewBuilder
    private var walkieMainColumn: some View {
        if isWide {
            RadioSplit {
                controlHead
            } scope: {
                speakerAreaView
                    .padding(.top, 10)
            }
        } else {
            VStack(spacing: 0) {
                controlHead

                Spacer()

                // Area speaker con griglia punti
                speakerAreaView

                Spacer()
            }
        }
    }

    /// Testa di comando: modo, stato, bande, display della frequenza e tasti.
    private var controlHead: some View {
        VStack(spacing: 0) {
            headerView

            connectionStatusView

            // Banda del walkie: locale, HF, POC
            if !isRadioMode, #available(iOS 16.0, *) {
                BandSelectorRow(selected: walkieBand, enabled: isPoweredOn, onSelect: chooseBand)
                    .padding(.top, isCompactHeight ? 8 : 12)
            }

            frequencyDisplayView

            playbackControlsView
        }
    }

    /// Aligns the background-audio (white noise) state with the persisted mode
    /// after a cold launch. Non auto-plays radio: solo coerenza dello stato audio.
    private func restorePersistedAudioMode() {
        // Niente da ripristinare: l'audio di sottofondo finto non esiste piu'.
        // L'ascolto HF/POC riparte solo quando l'utente sceglie la banda.
    }

    /// L'ultima scelta dell'onboarding: chi ha un amico vicino entra nella guida
    /// al collegamento, chi e' da solo continua a sentire la persona trovata
    /// nella prima pagina, o ne cerca una adesso.
    private func applyOnboardingStartPath() {
        guard let path = OnboardingStartPath.consume() else { return }
        selectedTab = 0
        switch path {
        case .friend:
            if isRadioMode { switchMode(toRadio: false) }
            skipModeHintThisSession = true
            openGuide("onboarding")
        case .solo:
            skipModeHintThisSession = true
            listenToSomeone()
        }
    }

    /// Qualcuno che parla adesso, sulla banda HF. Dove i ricevitori dal vivo
    /// non ci sono (iOS 15) resta la radio.
    private func listenToSomeone() {
        guard #available(iOS 16.0, *) else {
            switchMode(toRadio: true)
            return
        }
        selectedTab = 0
        if isRadioMode { switchMode(toRadio: false) }
        if !isPoweredOn { togglePower() }
        walkieBand = .hf
        let live = LiveRadio.shared
        if live.hunt == nil || !live.isOn { live.findVoice() }
    }

    // MARK: Guida al primo collegamento

    private func openGuide(_ source: String) {
        guideOffered = true
        pairingGuide = PairingGuideOpening(source: source)
    }

    /// Chi non si e' mai collegato a nessuno trova la guida aprendo il walkie,
    /// invece di un tasto rosso che non fa niente.
    private func offerGuide() {
        guard !guideOffered, !hasWalkieConnection, !WhatsNew.isPending,
              !FirstTimeEventTracker.shared.hasFired(Funnel.connectionEstablished),
              paywall == nil, !showBrowser, !showInvite, !showLiveChannels,
              !UserDefaults.standard.bool(forKey: "screenshotMode") else { return }
        openGuide("walkie")
    }

    /// Dalla scheda d'aiuto di Esplora: walkie acceso, banda CB.
    private var listenCBAction: (() -> Void)? {
        guard #available(iOS 16.0, *) else { return nil }
        return {
            selectedTab = 0
            if isRadioMode { switchMode(toRadio: false) }
            if !isPoweredOn { togglePower() }
            selectBand(.cb)
        }
    }

    /// Dalla guida al collegamento, per chi e' lontano: banda POC con l'elenco
    /// aperto, dove ci sono le stanze private via internet.
    private var roomsAction: (() -> Void)? {
        guard #available(iOS 16.0, *), shop.roomsOpen else { return nil }
        return {
            selectedTab = 0
            if isRadioMode { switchMode(toRadio: false) }
            if !isPoweredOn { togglePower() }
            selectBand(.poc)
            showLiveChannels = true
        }
    }

    /// Le novita' della versione, a chi aggiorna, una volta. Mai sopra la
    /// paywall, sotto un annuncio app-open o l'avviso Debug Free/Pro, ne'
    /// durante una trasmissione o una ricezione: si riprova ogni due secondi
    /// per un po', poi si rinuncia fino al prossimo avvio.
    private func presentWhatsNewWhenFree() {
        guard isOnboardingComplete, WhatsNew.isPending else { return }
        Task { @MainActor in
            for _ in 0..<15 {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
                guard WhatsNew.isPending else { return }
                var busy = paywall != nil || pairingGuide != nil || adManager.isPaywallVisible || adManager.appOpen.isPresenting
                    || showBrowser || showSleepTimer
                    || showLiveChannels || bandGuide != nil || isTransmitting || multipeerManager.isReceiving
                if #available(iOS 16.0, *) { busy = busy || LiveRadio.shared.isTalking || LiveRadio.shared.room != nil }
                #if DEBUG
                busy = busy || (!iapManager.debugTierChosen && !UserDefaults.standard.bool(forKey: "screenshotMode"))
                #endif
                if busy { continue }
                showModeSwitchHint = false
                // L'app-open non si infila sopra il foglio.
                adManager.appOpen.suppressNextResume = true
                whatsNewAppeared = false
                showWhatsNew = true
                // Se qualcos'altro occupava lo schermo il foglio non compare, e
                // `showWhatsNew` resterebbe vero per tutta la sessione, tenendo
                // fuori anche le paywall. Si rimette a posto e si riprova.
                try? await Task.sleep(nanoseconds: 1_500_000_000)
                if whatsNewAppeared { return }
                showWhatsNew = false
            }
        }
    }

    /// Il tasto del foglio delle novita': la CB, che cerca da sola chi parla.
    private func tryWhatsNew() {
        guard #available(iOS 16.0, *) else { return }
        selectedTab = 0
        if isRadioMode { switchMode(toRadio: false) }
        if !isPoweredOn { togglePower() }
        selectBand(.cb)
        LiveRadio.shared.findVoice(on: .citizens)
    }

    /// Shows the WT/FM toggle discovery hint once, only after onboarding is done.
    private func maybeShowModeSwitchHint() {
        guard isOnboardingComplete, !skipModeHintThisSession, !WhatsNew.isPending else { return }
        guard !UserDefaults.standard.bool(forKey: "talky_seen_mode_switch_hint") else { return }
        guard !showModeSwitchHint else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            guard !skipModeHintThisSession else { return }
            withAnimation(.easeOut(duration: 0.25)) {
                showModeSwitchHint = true
            }
        }
    }

    private func dismissFirstRunCoach() {
        guard !settingsManager.hasSeenFirstRunCoach else { return }
        settingsManager.hasSeenFirstRunCoach = true
        FirstTimeEventTracker.shared.fireOnce(FirstTimeEventTracker.Events.firstRunCoachDismissed)
    }
    
    private var headerView: some View {
        HStack {
            // Segmented toggle: Walkie / Radio — entrambe le modalità visibili
            // per scoperta immediata della feature radio (anche da App Review).
            HStack(spacing: 0) {
                modeSegment(
                    isActive: !isRadioMode,
                    icon: "antenna.radiowaves.left.and.right",
                    label: "walkie_talkie".localized,
                    targetRadio: false
                )
                modeSegment(
                    isActive: isRadioMode,
                    icon: "radio",
                    label: "radio_fm".localized,
                    targetRadio: true
                )
            }
            .background(
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color.black.opacity(0.08))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(Color.black.opacity(0.12), lineWidth: 0.5)
            )
            
            Spacer(minLength: 8)

            // Fra il selettore e la campanella resta poco spazio: niente
            // doppione di "WalkieTalkie" (lo dice gia' il selettore) e il nome
            // della stazione si rimpicciolisce invece di finire in puntini.
            if isRadioMode, let station = radioManager.currentStation?.name {
                Text(station)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(Color("PrimaryTextColor"))
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .layoutPriority(-1)
                Spacer(minLength: 8)
            }
            
            Button(action: {
                    notificationManager.toggleNotifications()
                }) {
                    Image(systemName: notificationManager.notificationsEnabled ? "bell.fill" : "bell.slash")
                        .foregroundColor(notificationManager.notificationsEnabled ? .blue : .gray)
                        .font(.title2)
                }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
    }

    @ViewBuilder
    private func modeSegment(isActive: Bool, icon: String, label: String, targetRadio: Bool) -> some View {
        Button(action: { switchMode(toRadio: targetRadio) }) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .semibold))
                Text(label)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .foregroundColor(isActive ? Color("PrimaryTextColor") : Color("PrimaryTextColor").opacity(0.55))
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(isActive ? Color.white.opacity(0.85) : Color.clear)
                    .shadow(color: isActive ? Color.black.opacity(0.12) : .clear, radius: 2, x: 0, y: 1)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isActive ? [.isSelected, .isButton] : .isButton)
    }

    private func switchMode(toRadio newRadioMode: Bool) {
        if showModeSwitchHint {
            UserDefaults.standard.set(true, forKey: "talky_seen_mode_switch_hint")
            withAnimation(.easeIn(duration: 0.2)) {
                showModeSwitchHint = false
            }
        }
        guard newRadioMode != isRadioMode else { return }
        withAnimation(.easeInOut(duration: 0.2)) {
            isRadioMode = newRadioMode
        }
        if newRadioMode {
            if isTransmitting { stopTransmitting() }
            stopLiveBand()
            if radioManager.lastStationId == nil {
                radioManager.playFirstStation()
            } else {
                radioManager.playStation(radioManager.resumeStation)
            }
        } else {
            radioManager.stopRadio()
            // Radio ferma: qui l'interstitial puo' davvero passare il gate.
            maybeShowInterstitialOnRadioExit()
        }
        hapticManager.lightTap()
    }

    @ViewBuilder
    private var connectionStatusView: some View {
        if !isRadioMode, walkieBand != .local, #available(iOS 16.0, *) {
            LiveStatusCard(compact: isCompactHeight)
        } else {
            localStatusView
        }
    }

    private var localStatusView: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                if isRadioMode {
                    // Modalità FM - Mostra info stazione radio
                    HStack {
                        Text("station".localized + ": \(radioManager.currentStation?.name ?? "no_station".localized)")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(Color("PrimaryTextColor"))
                        
                        if radioManager.isBuffering {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("buffering".localized)
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                    
                    Text("genre".localized + ": \(radioManager.currentStation?.genre ?? "--")")
                        .font(.caption)
                        .foregroundColor(Color("PrimaryTextColor").opacity(0.8))
                    
                    HStack(spacing: 6) {
                        Text("country".localized + ": \(radioManager.currentStation?.countryName ?? "--")")
                            .font(.caption2)
                            .foregroundColor(Color("PrimaryTextColor").opacity(0.6))

                        // Qualita' sconosciuta: niente chip, invece di un trattino.
                        if let station = radioManager.currentStation, station.quality != .unknown {
                            HStack(spacing: 2) {
                                Image(systemName: "wave.3.right")
                                    .font(.caption2)
                                Text(station.quality.rawValue)
                                    .font(.caption2.monospaced())
                            }
                            .foregroundColor(Color("PrimaryTextColor").opacity(0.6))
                        }
                    }
                } else {
                    // Modalità Walkie-Talkie - Mostra info connessione
                    HStack {
                        Text("device".localized + ": \(multipeerManager.localPeerID.displayName)")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(Color("PrimaryTextColor"))
                        
                        if multipeerManager.isBrowsing {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.8)
                                Text("scanning".localized)
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                    
                    Text(walkieConnectionStatusText)
                        .font(.caption)
                        .foregroundColor(hasWalkieConnection ? .green : Color("PrimaryTextColor").opacity(0.7))
                    
                    // Mostra errore se presente
                    if let error = multipeerManager.lastError {
                        Text("⚠️ \(error.localizedDescription)")
                            .font(.caption2)
                            .foregroundColor(.red)
                            .lineLimit(1)
                    }
                }
            }
            
            Spacer()
            
            Circle()
                .fill(isRadioMode ? (radioManager.isPlaying ? Color.green : Color.orange) : (hasWalkieConnection ? Color.green : Color("PrimaryTextColor").opacity(0.3)))
                .frame(width: 12, height: 12)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, isCompactHeight ? 8 : 12)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color("SurfaceColor"))
        )
        .padding(.horizontal, 20)
        .padding(.top, isCompactHeight ? 6 : 10)
    }
    
    private var frequencyDisplayView: some View {
        VStack(spacing: 8) {
            if !isRadioMode, walkieBand != .local, #available(iOS 16.0, *) {
                LiveDisplayView(compact: isCompactHeight)
            } else {
                localDisplayView
            }
        }
        .padding(.top, isCompactHeight ? 10 : 20)
        // Il display e' uno strumento: frequenze, scala e indicatori si leggono
        // da sinistra a destra anche in arabo, come sulle radio vere.
        .environment(\.layoutDirection, .leftToRight)
    }

    private var localDisplayView: some View {
        VStack(spacing: 8) {
            // Display principale frequenza
            ZStack {
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color.black)
                    .frame(height: isCompactHeight ? 80 : 100)
                
                HStack {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.right")
                            .foregroundColor(.yellow)
                            .font(.caption)
                        Text("channel_1".localized)
                            .foregroundColor(.white)
                            .font(.caption)
                    }
                    
                    Spacer()
                    
                    Text("\(connectedWalkiePeerCount)")
                        .foregroundColor(.white)
                        .font(.caption)
                    
                    Image(systemName: hasWalkieConnection ? "antenna.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash")
                        .foregroundColor(.white)
                        .font(.caption)
                }
                .padding(.horizontal, 15)
                .padding(.top, -25)
                
                // Frequenza principale o info radio
                if isRadioMode {
                    VStack(spacing: 4) {
                        Text(radioManager.currentStation?.displayLabel ?? "---.--")
                            .font(.system(size: 36, weight: .bold, design: .monospaced))
                            .foregroundColor(.yellow)
                        
                        Text(radioManager.currentStation?.countryName ?? "")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.8))
                        
                        if radioManager.isBuffering {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .scaleEffect(0.6)
                                    .tint(.yellow)
                                Text("buffering".localized)
                                    .font(.caption2)
                                    .foregroundColor(.yellow)
                            }
                        }
                    }
                    .padding(.top, 10)
                } else {
                    Text(isPoweredOn ? frequency : "OFF")
                    .font(.system(size: 36, weight: .bold, design: .monospaced))
                    .foregroundColor(isPoweredOn ? .yellow : .red)
                    .padding(.top, 10)
                    .scaleEffect(frequencyChangeAnimation ? 1.1 : 1.0)
                    .animation(.easeInOut(duration: 0.15), value: frequencyChangeAnimation)
                    .opacity(isPoweredOn ? 1.0 : 0.7)
                }
                
                // Indicatori inferiori
                HStack {
                    Text("en".localized)
                    .foregroundColor(.white)
                    .font(.caption)
                    
                    Spacer()
                    
                    HStack(spacing: 8) {
                        ForEach(0..<5) { _ in
                            Circle()
                                .fill(Color.gray.opacity(0.5))
                                .frame(width: 8, height: 8)
                        }
                    }
                }
                .padding(.horizontal, 15)
                .padding(.bottom, 8)
                .padding(.top, 25)
            }
            .padding(.horizontal, 20)
            .simultaneousGesture(
                // Swipe orizzontale: solo in modalità radio, prev/next stazione.
                DragGesture(minimumDistance: 30)
                    .onEnded { value in
                        guard isRadioMode else { return }
                        if value.translation.width < -30 {
                            radioManager.nextStation()
                        } else if value.translation.width > 30 {
                            radioManager.previousStation()
                        }
                    }
            )
        }
    }

    private var playbackControlsView: some View {
        VStack(spacing: isCompactHeight ? 10 : 16) {
            if isRadioMode {
                radioSecondaryControlsRow
            } else if walkieBand != .local, #available(iOS 16.0, *) {
                LiveSecondaryRow(onList: { showLiveChannels = true }, onGuide: { bandGuide = walkieBand })
            }

            mainPlaybackRow
        }
        .padding(.top, isCompactHeight ? 10 : 20)
        // Indietro e avanti non si scambiano di posto in arabo: i comandi di
        // riproduzione restano da sinistra a destra (Human Interface Guidelines).
        .environment(\.layoutDirection, .leftToRight)
    }

    /// Riga superiore (solo radio): Browse, Preferito, Sleep Timer.
    private var radioSecondaryControlsRow: some View {
        HStack(spacing: 24) {
            // Browse stations
            Button(action: {
                HapticManager.shared.lightTap()
                showBrowser = true
            }) {
                ZStack {
                    Circle()
                        .fill(Color.black)
                        .frame(width: 44, height: 44)

                    Image(systemName: "list.bullet")
                        .foregroundColor(.white)
                        .font(.title3)
                }
            }
            .accessibilityLabel("browse_stations".localized)

            Spacer()

            // Favorite toggle per la stazione corrente
            if let station = radioManager.currentStation {
                Button(action: {
                    HapticManager.shared.lightTap()
                    radioManager.toggleFavorite(station)
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 44, height: 44)

                        Image(systemName: radioManager.isFavorite(station) ? "star.fill" : "star")
                            .foregroundColor(radioManager.isFavorite(station) ? .yellow : .white)
                            .font(.title3)
                    }
                }
                .accessibilityLabel("favorites".localized)
            }

            Spacer()

            // Sleep timer
            Button(action: {
                HapticManager.shared.lightTap()
                showSleepTimer = true
            }) {
                HStack(spacing: 4) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 44, height: 44)

                        Image(systemName: sleepTimerManager.isActive ? "moon.zzz.fill" : "moon.zzz")
                            .foregroundColor(sleepTimerManager.isActive ? .yellow : .white)
                            .font(.title3)
                    }

                    if sleepTimerManager.isActive {
                        Text(sleepTimerManager.formattedRemaining)
                            .font(.caption2.monospaced())
                            .foregroundColor(.yellow)
                    }
                }
            }
            .accessibilityLabel("sleep_timer".localized)
            .accessibilityValue(sleepTimerManager.isActive ? sleepTimerManager.formattedRemaining : "")
        }
        .padding(.horizontal, 30)
    }

    /// Riga principale dei controlli (radio o walkie talkie).
    private var mainPlaybackRow: some View {
        HStack(spacing: 20) {
            if isRadioMode {
                // Controlli Radio FM

                // Volume down
                Button(action: {
                    let newVolume = max(0.0, radioManager.volume - 0.1)
                    radioManager.setVolume(newVolume)
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 50, height: 50)

                        Image(systemName: "speaker.minus")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }

                // Previous station (tap: previous, long press: jump -10)
                Button(action: {
                    radioManager.previousStation()
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 50, height: 50)

                        Image(systemName: "backward.fill")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                        radioManager.jumpStations(by: -10)
                        HapticManager.shared.lightTap()
                    }
                )

                // Play/Pause
                Button(action: {
                    if radioManager.isPlaying {
                        radioManager.pauseRadio()
                    } else {
                        radioManager.resumeRadio()
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(radioManager.isPlaying ? Color.red : Color.green)
                            .frame(width: 60, height: 60)

                        Image(systemName: radioManager.isPlaying ? "pause.fill" : "play.fill")
                            .foregroundColor(.white)
                            .font(.title)
                    }
                }

                // Next station (tap: next, long press: jump +10)
                Button(action: {
                    radioManager.nextStation()
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 50, height: 50)

                        Image(systemName: "forward.fill")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }
                .simultaneousGesture(
                    LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                        radioManager.jumpStations(by: 10)
                        HapticManager.shared.lightTap()
                    }
                )

                // Volume up
                Button(action: {
                    let newVolume = min(1.0, radioManager.volume + 0.1)
                    radioManager.setVolume(newVolume)
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 50, height: 50)

                        Image(systemName: "speaker.plus")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }

            } else {
                // Controlli Walkie-Talkie originali
                
                // Home frequency button
                Button(action: {
                    if isPoweredOn {
                        hapticManager.mediumTap()
                        returnToHomeFrequency()
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(walkieBand == .local ? Color.green : Color.black)
                            .frame(width: 50, height: 50)
                        
                        Image(systemName: "house.fill")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }
                .opacity(isPoweredOn ? 1.0 : 0.3)
                .disabled(!isPoweredOn)
                
                // Previous button: canale precedente della banda HF o POC
                Button(action: {
                    if isPoweredOn {
                        hapticManager.mediumTap()
                        previousFrequency()
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 50, height: 50)
                        
                        Image(systemName: "backward.fill")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }
                .opacity(isPoweredOn && walkieBand != .local ? 1.0 : 0.3)
                .disabled(!isPoweredOn || walkieBand == .local)
                
                // forward button
                Button(action: {
                    if isPoweredOn {
                        hapticManager.mediumTap()
                        nextFrequency()
                    }
                }) {
                    ZStack {
                        Circle()
                            .fill(Color.black)
                            .frame(width: 50, height: 50)
                        
                        Image(systemName: "forward.fill")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }
                .opacity(isPoweredOn && walkieBand != .local ? 1.0 : 0.3)
                .disabled(!isPoweredOn || walkieBand == .local)
                
                // Power button
                Button(action: {
                    hapticManager.lightTap()
                    togglePower()
                }) {
                    ZStack {
                        Circle()
                            .fill(isPoweredOn ? Color.green : Color.red)
                            .frame(width: 50, height: 50)

                        Image(systemName: "power")
                            .foregroundColor(.white)
                            .font(.title2)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var speakerAreaView: some View {
        // HF, CB e POC si ascoltano soltanto: niente tasto per parlare, al
        // suo posto lo schermo del ricevitore e le letture.
        if isRadioMode {
            // La radio non trasmette: la forma d'onda della stazione al posto del PTT.
            RadioScopeDeck(radio: radioManager, compact: isCompactHeight)
                .opacity(isPoweredOn ? 1 : 0.4)
                .frame(maxWidth: .infinity)
                .padding(.vertical, isCompactHeight ? 8 : 16)
        } else if walkieBand != .local, #available(iOS 16.0, *) {
            LiveListeningDeck(band: walkieBand, compact: isCompactHeight)
                .opacity(isPoweredOn ? 1 : 0.4)
                .frame(maxWidth: .infinity)
                .padding(.vertical, isCompactHeight ? 8 : 16)
                // Cascata e scala delle frequenze: basse a sinistra, come il display.
                .environment(\.layoutDirection, .leftToRight)
        } else {
            pushToTalkArea
        }
    }

    /// Con un messaggio da riascoltare tre file in meno, o il suo tasto
    /// finirebbe contro la barra in fondo.
    private var speakerDots: Int {
        let rows = isCompactHeight ? 3 : 11
        return 8 * (lastVoice.talker == nil ? rows : max(1, rows - 3))
    }

    /// Il walkie locale: griglia dell'altoparlante e tasto per parlare.
    private var pushToTalkArea: some View {
        VStack(spacing: isCompactHeight ? 10 : 30) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 8), spacing: 6) {
                ForEach(0..<speakerDots, id: \.self) { _ in
                    Circle()
                        .fill(Color.black)
                        .frame(width: 5, height: 5)
                }
            }
            .padding(.horizontal, 40)

            VStack(spacing: isCompactHeight ? 10 : 15) {
                ZStack {
                    // Cerchio esterno
                    Circle()
                        .fill(isTransmitting ? Color.red : Color.black)
                        .frame(width: isCompactHeight ? 106 : 140, height: isCompactHeight ? 106 : 140)

                    // Cerchio interno
                    Circle()
                        .fill(Color.white)
                        .frame(width: isCompactHeight ? 90 : 120, height: isCompactHeight ? 90 : 120)

                    // Testo centrale
                    // Dentro il cerchio bianco, una riga ciascuna: in polacco e
                    // in malese ("PRZYTRZYMAJ", "UNTUK BERCAKAP") il testo
                    // usciva dal bordo.
                    VStack(spacing: 4) {
                        Text(isTransmitting ? "release".localized : "hold".localized)
                            .font(.system(size: 16, weight: .bold))
                            .foregroundColor(.black)
                        Text(isTransmitting ? "to_send".localized : "pressed".localized)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.black)
                        Text(isTransmitting ? "" : "to_talk".localized)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundColor(.black)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: (isCompactHeight ? 90 : 120) * 0.8)

                    // Effetto pulsazione quando trasmette
                    if isTransmitting {
                        Circle()
                            .stroke(Color.red.opacity(0.6), lineWidth: 3)
                            .frame(width: isCompactHeight ? 106 : 140, height: isCompactHeight ? 106 : 140)
                            .scaleEffect(isTransmitting ? 1.1 : 1.0)
                            .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: isTransmitting)
                    }
                }
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: TalkButtonTopKey.self, value: proxy.frame(in: .global).minY)
                })
                .scaleEffect(isTransmitting ? 0.95 : 1.0)
                .animation(.easeInOut(duration: 0.1), value: isTransmitting)
                .opacity(isPoweredOn ? 1.0 : 0.3)
                // Spento non trasmette
                .holdToTalk(enabled: isPoweredOn) {
                    guard !isTransmitting, walkieBand == .local else { return }
                    // Controlla permessi prima di trasmettere
                    if !audioManager.hasAudioPermission {
                        checkMicrophonePermission()
                        return
                    }
                    startTransmitting()
                } onRelease: {
                    if isTransmitting { stopTransmitting() }
                }

                // Status sotto il pulsante
                localSpeakerStatus
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, isCompactHeight ? 8 : 20)
    }

    @ViewBuilder
    private var localSpeakerStatus: some View {
                    if !hasWalkieConnection {
                        aloneActions
                    } else {
                        HStack {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                                .font(.caption)
                            Text("\(connectedWalkiePeerCount) " + "devices_connected".localized)
                                .font(.caption)
                                .foregroundColor(.green)
                        }
                    }
                    
                    if isTransmitting {
                        HStack {
                            Circle()
                                .fill(Color.red)
                                .frame(width: 8, height: 8)
                                .scaleEffect(1.2)
                                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: isTransmitting)
                            Text("transmission_in_progress".localized)
                                .font(.caption2)
                                .fontWeight(.bold)
                                .foregroundColor(.red)
                        }
                    } else if multipeerManager.isReceiving {
                        HStack {
                            Image(systemName: "speaker.wave.2")
                                .foregroundColor(.blue)
                                .scaleEffect(1.2)
                                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: multipeerManager.isReceiving)
                            Text(multipeerManager.currentTalkerName.map { String(format: "live_speaking".localized, $0) }
                                 ?? "reception_in_progress".localized)
                                .font(.caption2)
                                .fontWeight(.bold)
                                .lineLimit(1)
                                .foregroundColor(.blue)
                        }
                    } else if let talker = lastVoice.talker, !audioManager.isSounding {
                        Button { lastVoice.toggle() } label: {
                            LastVoiceLabel(talker: talker, isPlaying: lastVoice.isPlaying)
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(Color("PrimaryTextColor").opacity(0.8))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .overlay(Capsule().stroke(Color("PrimaryTextColor").opacity(0.3), lineWidth: 1))
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)
                        .accessibilityIdentifier("hear_again")
                    } else if hasWalkieConnection {
                        Text("no_transmission".localized)
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
    }

    /// Nessun altro Talky vicino: invece di un avviso, le due cose che si
    /// possono fare adesso.
    private var aloneActions: some View {
        VStack(spacing: 8) {
            Button { openGuide("walkie_alone") } label: {
                Label(Tour.text("guide_open"), systemImage: "link")
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(.black)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.yellow))
                    .overlay(Capsule().stroke(Color.black.opacity(0.25), lineWidth: 1))
            }
            Button { listenToSomeone() } label: {
                Label(Tour.text("voice_someone"), systemImage: "waveform")
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.8))
                    .padding(.vertical, 6)
            }
        }
        .buttonStyle(.plain)
    }

    private var tabBarView: some View {
        VStack(spacing: 0) {
            // Promozione di Etere.AI sopra la tab bar (nascosta sugli
            // schermi compatti: ruba altezza alla tab bar su iPhone SE/8)
            // Nelle schermate per lo Store (`-screenshotMode`, solo Debug) la
            // promozione di un'altra app non c'entra.
            // La promozione di Etere.AI e' pubblicita' a tutti gli effetti: chi e'
            // Pro o ha appena guardato il video per l'ora senza annunci non
            // deve vederla (recensione USA del 5/11/2026).
            if !isCompactHeight, !UserDefaults.standard.bool(forKey: "screenshotMode"),
               !iapManager.isProUser, !adManager.adsRemoved {
                etereBanner
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }

            HStack {
                // Tab buttons
                TabButton(icon: "grid.circle.fill", title: "talk".localized, isSelected: selectedTab == 0) {
                    selectedTab = 0
                }

                TabButton(icon: "magnifyingglass", title: "explore".localized, isSelected: selectedTab == 1) {
                    selectedTab = 1
                }

                TabButton(icon: "antenna.radiowaves.left.and.right", title: "connections".localized, isSelected: selectedTab == 2) {
                    selectedTab = 2
                }

                TabButton(icon: "gearshape.fill", title: "settings_tab".localized, isSelected: selectedTab == 3) {
                    selectedTab = 3
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, isCompactHeight ? 10 : 15)
            .background(
                RoundedRectangle(cornerRadius: 25)
                    .fill(Color.black)
            )
            .padding(.horizontal, 20)
            .padding(.bottom, isCompactHeight ? 12 : 30)
        }
        .onAppear {
            // Un giro dopo: la scelta dell'onboarding si applica in questo stesso istante.
            DispatchQueue.main.async {
                if !walkieCanWait { openWalkie() }
            }
        }
        .onChange(of: isRadioMode) { radio in
            if !radio, !walkieCanWait { openWalkie() }
        }
        .onChange(of: walkieBand) { band in
            if band == .local, !walkieCanWait { openWalkie() }
        }
        .onChange(of: shop.roomsOpen) { open in
            if !open, walkieBand == .poc { stopLiveBand() }
        }
        .fullScreenCover(item: $pairingGuide, onDismiss: {
            if !walkieCanWait { openWalkie() }
            // Una richiesta arrivata mentre la guida si chiudeva aspetta ancora risposta.
            showingConnectionAlert = multipeerManager.receivedInvitation != nil
        }) { opening in
            PairingGuide(multipeer: multipeerManager, audio: audioManager, source: opening.source,
                         startTalking: startTransmitting, stopTalking: stopTransmitting,
                         onSearch: openWalkie,
                         onRooms: roomsAction.map { rooms in { pairingGuide = nil; rooms() } },
                         onClose: closeGuide)
        }
        .sheet(item: $bandGuide) { band in
            if #available(iOS 16.0, *), let live = band.live {
                BandGuide(band: live, ink: Color("PrimaryTextColor"), paper: Color("BackgroundColor"),
                          onStart: { startFromGuide(live) }, onClose: { bandGuide = nil })
                    .background(Color("BackgroundColor").ignoresSafeArea())
            }
        }
        .onChange(of: selectedTab) { tab in
            // Esplora e Connessioni cercano gli altri telefoni.
            if tab == 1 || tab == 2 { openWalkie() }
        }
        .alert("connection_request".localized, isPresented: $showingConnectionAlert) {
            Button("accept".localized) {
                multipeerManager.acceptInvitation()
            }
            Button("decline".localized) {
                multipeerManager.declineInvitation()
            }
        } message: {
            if let invitation = multipeerManager.receivedInvitation {
                Text("\(invitation.0.displayName) " + "wants_to_connect".localized)
            }
        }
        .onReceive(multipeerManager.$receivedInvitation) { invitation in
            // Con la guida aperta la domanda la fa lei: un avviso sotto non si vedrebbe.
            showingConnectionAlert = invitation != nil && pairingGuide == nil
        }
        // PTT dal Watch: lo stesso tasto dello schermo, con gli stessi controlli.
        .onReceive(NotificationCenter.default.publisher(for: WristLink.pttRequest)) { note in
            if note.object as? Bool == true {
                if walkieInHand, !isTransmitting { startTransmitting() }
            } else if isTransmitting {
                stopTransmitting()
            }
        }
        .onReceive(multipeerManager.microphoneLost) { if isTransmitting { stopTransmitting() } }
        // Al limite di un messaggio si manda da solo quello che si e' detto.
        .task(id: isTransmitting) {
            guard isTransmitting else { return }
            try? await Task.sleep(nanoseconds: UInt64(VoiceMessage.longest * 1_000_000_000))
            if !Task.isCancelled, isTransmitting { stopTransmitting() }
        }
        .onAppear { tellWrist() }
        .onChange(of: connectedWalkiePeerCount) { _ in
            tellWrist()
            multipeerManager.syncWalkieLiveActivity()
        }
        .onChange(of: walkieInHand) { _ in tellWrist() }
        .alert("error".localized, isPresented: $showingErrorAlert) {
            Button("ok".localized) {
                multipeerManager.lastError = nil
            }
        } message: {
            if let error = multipeerManager.lastError {
                Text(error.localizedDescription)
            }
        }
        .alert("microphone_permission_required".localized, isPresented: $showingPermissionAlert) {
            Button("settings".localized) {
                if let settingsUrl = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(settingsUrl)
                }
            }
            Button("retry".localized) {
                audioManager.requestAudioPermission()
            }
            Button("cancel".localized, role: .cancel) { }
        } message: {
            Text("microphone_permission_message".localized)
        }
        .onReceive(multipeerManager.$lastError) { error in
            showingErrorAlert = error != nil
        }
        .onReceive(audioManager.$hasAudioPermission) { hasPermission in
            if !hasPermission && AVAudioSession.sharedInstance().recordPermission == .denied {
                showingPermissionAlert = true
            }
        }
        .sheet(isPresented: $showBrowser) {
            StationBrowserSheet()
        }
        .sheet(isPresented: $showInvite) { InviteSheet(source: "walkie_alone") }
        .sheet(isPresented: $showLiveChannels) {
            if #available(iOS 16.0, *) {
                LiveChannelsSheet()
            }
        }
        .sheet(isPresented: $showWhatsNew, onDismiss: { WhatsNew.markSeen() }) {
            WhatsNewSheet(onTry: tryWhatsNew)
                .onAppear { whatsNewAppeared = true }
        }
        .onReceive(radioManager.$isBuffering.combineLatest(radioManager.$isPlaying)) { buffering, playing in
            // `isPlaying` diventa vero appena si sceglie la stazione; senza
            // buffering vuol dire che AVPlayer suona davvero.
            guard playing, !buffering, let station = radioManager.currentStation else { return }
            Funnel.once(Funnel.radioPlay, ["country": station.country])
        }
        .onReceive(multipeerManager.$isReceiving.removeDuplicates()) { receiving in
            // Una voce arrivata da un altro Talky: il walkie ha funzionato.
            if !receiving, hasWalkieConnection {
                notificationManager.requestAfterFirstSuccess("reception")
            }
        }
        .sheet(isPresented: $showSleepTimer) {
            SleepTimerSheet(onUnlockTap: {
                showSleepTimer = false
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    paywall = PaywallOpening(trigger: "sleep_timer")
                }
            })
        }
        .fullScreenCover(item: $paywall, onDismiss: {
            radioManager.blockedByPaywall = false
            radioManager.resumeAfterTaste()
        }) { opening in
            PaywallView(trigger: opening.trigger, feature: opening.feature)
        }
        #if DEBUG
        // `-proof paywall`: i piani con i prezzi veri, per la foto sul telefono.
        .task { if UserDefaults.standard.string(forKey: "proof") == "paywall" { paywall = PaywallOpening(trigger: "proof") } }
        #endif
        .onChange(of: isRadioMode) { radio in
            // La radio partita da un widget mette l'app in modalita' radio
            // senza passare dal selettore: la banda torna quella locale,
            // come quando si cambia modalita' a mano.
            if radio { walkieBand = .local }
        }
        .onReceive(WidgetLinkInbox.shared.$pending) { url in
            guard let url else { return }
            WidgetLinkInbox.shared.pending = nil
            openFromWidget(url)
        }
        .onReceive(radioManager.$blockedByPaywall) { blocked in
            // Se la radio segnala paywall e il browser non è in primo piano, mostralo qui.
            if blocked && !showBrowser {
                paywall = PaywallOpening(trigger: "radio_pro_station")
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: PaywallTriggerManager.presentRequest)) { note in
            // I trigger nascono nei manager, che non conoscono la gerarchia
            // SwiftUI: arrivano qui via NotificationCenter. Se c'è già un
            // paywall o un foglio aperto non si sovrappone niente: il trigger
            // non risulta mostrato, quindi PaywallTriggerManager lo riprova.
            let trigger = note.userInfo?["trigger"] as? String ?? "unknown"
            if let screen = screenOverWalkie {
                PaywallFlowLog.log("paywall \(trigger) non aperto: davanti c'e' \(screen)")
                PaywallTriggerManager.shared.blockedBy = screen
                return
            }
            paywall = PaywallOpening(trigger: trigger, feature: note.userInfo?["feature"] as? String)
        }
        .onReceive(NotificationCenter.default.publisher(for: PaywallTriggerManager.presentFailed)) { _ in
            // `paywall` pieno senza paywall a schermo bloccherebbe ogni
            // apertura successiva, anche quelle chieste dall'utente. Se invece
            // un paywall è davvero visibile non si tocca.
            if paywall != nil && !adManager.isPaywallVisible {
                paywall = nil
            }
        }
    }


    /// La schermata che copre il walkie: sotto, un paywall non comparirebbe. Il nome va in Analytics.
    private var screenOverWalkie: String? {
        if paywall != nil { return "paywall" }
        if bandGuide != nil { return "band_guide" }
        if pairingGuide != nil { return "pairing_guide" }
        if showBrowser { return "station_browser" }
        if showLiveChannels { return "live_channels" }
        if showSleepTimer { return "sleep_timer" }
        if showWhatsNew { return "whats_new" }
        if showInvite { return "invite" }
        if RestaOfferta.shared.proposta != nil { return "retention_offer" }
        if showingConnectionAlert || showingErrorAlert || showingPermissionAlert { return "alert" }
        return nil
    }

    // MARK: - Etere.AI

    private var etereBanner: some View {
        Button(action: {
            EtereStorePage.shared.open()
        }) {
            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.caption)
                    .foregroundColor(.gray)

                Text(verbatim: "Etere.AI")
                    .font(.caption2)
                    .foregroundColor(.gray)

                Text(verbatim: "•")
                    .font(.caption2)
                    .foregroundColor(.gray)

                Text("etere_banner_detail".localized)
                    .font(.caption2)
                    .foregroundColor(.gray)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer()

                Image(systemName: "arrow.up.right.circle.fill")
                    .font(.caption)
                    .foregroundColor(.gray)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color.black.opacity(0.8))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Rewarded CTA Pill

    private var rewardedPillOverlay: some View {
        VStack {
            Spacer()
            Button(action: {
                adManager.presentRewardedRemoveAds(source: "post_interstitial")
            }) {
                HStack(spacing: 10) {
                    Image(systemName: "play.rectangle.fill")
                        .font(.system(size: 16, weight: .semibold))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("watch_ad_remove_ads".localized)
                            .font(.system(size: 14, weight: .semibold))
                        Text("watch_ad_remove_ads_subtitle".localized)
                            .font(.system(size: 12))
                    }
                    Spacer()
                    if adManager.rewarded.isLoading {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "chevron.forward")
                            .font(.caption.bold())
                    }
                }
                .foregroundColor(.white)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 14)
                        .fill(Color.blue.opacity(0.9))
                        .shadow(color: .blue.opacity(0.4), radius: 8, x: 0, y: 4)
                )
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
            }
            .buttonStyle(.plain)
            .disabled(adManager.rewarded.isLoading)
        }
    }

    // MARK: - Helper Functions
    
    private func previousFrequency() {
        stepLiveChannel(-1)
    }

    private func nextFrequency() {
        stepLiveChannel(1)
    }

    /// Avanti o indietro fra i canali veri della banda HF o POC. Niente
    /// interstitial qui: interromperebbe un ascolto in corso.
    private func stepLiveChannel(_ delta: Int) {
        guard walkieBand != .local, #available(iOS 16.0, *) else { return }
        playFrequencyChangeSound()
        LiveRadio.shared.step(delta)
        FirstTimeEventTracker.shared.fireOnce(
            FirstTimeEventTracker.Events.channelChange,
            parameters: ["direction": delta > 0 ? "next" : "prev", "band": walkieBand.rawValue]
        )
        ThemeSoundManager.shared.play(.channelChange)
    }

    /// Una banda scelta a mano: la prima volta si apre la guida che la spiega.
    private func chooseBand(_ band: WalkieBand) {
        selectBand(band)
        guard walkieBand == band, #available(iOS 16.0, *), let live = band.live, BandGuide.isDue(for: live) else { return }
        bandGuide = band
    }

    /// L'ultimo tasto della guida fa quello che la guida ha appena spiegato.
    @available(iOS 16.0, *)
    private func startFromGuide(_ band: LiveRadio.Band) {
        bandGuide = nil
        switch band {
        case .hf: LiveRadio.shared.findVoice()
        case .cb: LiveRadio.shared.findVoice(on: .citizens)
        case .poc: DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showLiveChannels = true }
        }
    }

    /// Cambio di banda dal selettore: il locale torna al walkie fra telefoni,
    /// HF e POC accendono l'ascolto dal vivo.
    private func selectBand(_ band: WalkieBand) {
        guard isPoweredOn, band != walkieBand else { return }
        hapticManager.mediumTap()
        playFrequencyChangeSound()
        showFrequencyChangeIndicator()
        if isTransmitting { stopTransmitting() }
        walkieBand = band
        if #available(iOS 16.0, *) {
            if let live = band.live {
                LiveRadio.shared.start(live)
            } else {
                LiveRadio.shared.stop()
            }
        }
        // Ascolto appena finito: qui l'interstitial non interrompe niente.
        if band == .local { maybeShowInterstitialOnChannelChange() }
        FirebaseManager.shared.trackFrequencyChange(frequency: "band_\(band.rawValue)")
    }

    /// talky://pro apre Talky Pro; talky://live/cb?hz=... e talky://live/hf?id=...
    /// accendono la banda e sintonizzano.
    private func openFromWidget(_ url: URL) {
        // talky://walkie/channel, dal controllo "Walkie sul mio canale": il
        // walkie fra telefoni acceso, sul canale (pubblico o privato) in uso.
        if url.host?.lowercased() == "walkie" {
            selectedTab = 0
            if isRadioMode { switchMode(toRadio: false) }
            if !isPoweredOn { togglePower() }
            selectBand(.local)
            return
        }
        // talky://room/K7P2QX9A, dal link d'invito a una stanza privata.
        if url.host?.lowercased() == "room" {
            guard #available(iOS 16.0, *), shop.roomsOpen, let room = TalkyRoom(code: url.lastPathComponent) else { return }
            // Chi arriva da un invito vuole la stanza, le novita' possono aspettare.
            showWhatsNew = false
            skipModeHintThisSession = true
            showModeSwitchHint = false
            selectedTab = 0
            if isRadioMode { switchMode(toRadio: false) }
            if !isPoweredOn { togglePower() }
            selectBand(.poc)
            LiveRadio.shared.joinRoom(room)
            return
        }
        guard url.host?.lowercased() == "live" else {
            PaywallTriggerManager.shared.requestForLiveFeature()
            return
        }
        guard #available(iOS 16.0, *) else { return }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let band: WalkieBand = url.path.lowercased().hasPrefix("/cb") ? .cb : .hf
        selectedTab = 0
        if isRadioMode { switchMode(toRadio: false) }
        if !isPoweredOn { togglePower() }
        selectBand(band)
        let live = LiveRadio.shared
        if band == .cb, let hz = query.first(where: { $0.name == "hz" })?.value.flatMap(Int.init) {
            live.tuneCB(hz: hz)
        } else if let id = query.first(where: { $0.name == "id" })?.value,
                  let index = HFChannel.all.firstIndex(where: { $0.id == id }) {
            live.selectHF(index)
        }
    }

    private func stopLiveBand() {
        if #available(iOS 16.0, *) { LiveRadio.shared.stop() }
        walkieBand = .local
    }

    private func maybeShowInterstitialOnChannelChange() {
        // Never interrupt a live transmission or reception.
        guard !isTransmitting, !multipeerManager.isReceiving else { return }
        frequencyChangeCount += 1
        // Load just in time: from the first change on, the next one may show
        // the ad. No-op if already loaded, loading, capped or backing off.
        adManager.prepareInterstitialIfDue()
        // Skip the very first change after launch.
        guard frequencyChangeCount > 1 else { return }
        scheduleInterstitialAfterIdle()
    }

    /// Radio counterpart of `maybeShowInterstitialOnChannelChange`, agganciato
    /// all'USCITA dalla modalità radio invece che al cambio stazione.
    ///
    /// Prima stava sui tasti prev/next e sullo swipe del sintonizzatore, e non
    /// poteva funzionare: `nextStation()`/`previousStation()` chiamano
    /// `playStation()`, che mette `isPlaying = true` in modo sincrono
    /// (RadioManager.swift:765), mentre `AdManager.showInterstitialIfAllowed()`
    /// esce subito con `guard !RadioManager.shared.isPlaying`. Il debounce di
    /// 2,5 s non cambiava niente: la radio suonava già. L'unico caso in cui
    /// passava era lo stream fallito — cioè un annuncio a schermo intero
    /// esattamente sopra una stazione che non parte, il peggior momento
    /// possibile.
    ///
    /// Qui invece la radio è appena stata fermata da `stopRadio()`, l'utente ha
    /// finito di ascoltare e sta cambiando attività: nessun audio interrotto,
    /// che è il motivo per cui il gate esiste (recensione 1★ DE
    /// "penetrantester Werbung"). Cadenza e tetto (180 s, 5/giorno) restano
    /// centralizzati in AdManager.
    private func maybeShowInterstitialOnRadioExit() {
        // Salta la prima uscita: non si accoglie una sessione nuova con un ad.
        // Il contatore sta in AdManager, che lo usa anche per non caricare
        // l'interstitial durante la prima sessione radio.
        guard adManager.registerRadioExit() else { return }
        // Di norma e' gia' carico da `playStation`; se e' scaduto durante un
        // ascolto lungo o era andato a vuoto, si riprova adesso.
        adManager.prepareInterstitialIfDue()
        scheduleInterstitialAfterIdle()
    }

    private func scheduleInterstitialAfterIdle() {
        interstitialDebounceTask?.cancel()
        interstitialDebounceTask = Task { @MainActor in
            let delay = UInt64(AdConfig.FrequencyCap.interstitialIdleDelay * 1_000_000_000)
            try? await Task.sleep(nanoseconds: delay)
            guard !Task.isCancelled else { return }
            guard !isTransmitting, !multipeerManager.isReceiving else { return }
            adManager.showInterstitialIfAllowed()
            interstitialDebounceTask = nil
        }
    }
    
    private func playFrequencyChangeSound() {
        // Suono di "click" del selettore di frequenza
        #if !targetEnvironment(simulator)
        AudioServicesPlaySystemSound(1104) // Suono di "click" del sistema
        #endif
    }
    
    private func showFrequencyChangeIndicator() {
        // Breve animazione per indicare il cambio frequenza
        frequencyChangeAnimation = true
        
        // Reset dell'animazione dopo un breve delay
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            frequencyChangeAnimation = false
        }
    }
    
    private func returnToHomeFrequency() {
        // Torna al canale locale, quello della comunicazione fra telefoni
        selectBand(.local)
    }

    private func togglePower() {
        isPoweredOn.toggle()
        
        if !isPoweredOn {
            // Spegni tutto quando il walkie-talkie viene spento
            if isTransmitting {
                stopTransmitting()
            }
            
            audioManager.taci()

            multipeerManager.disconnect()
            
            // Ferma l'audio se in modalità radio
            if isRadioMode {
                radioManager.stopRadio()
            }
            
            // Ferma l'ascolto HF/POC
            if #available(iOS 16.0, *) { LiveRadio.shared.stop() }
        } else {
            // Riaccendi le funzionalità quando viene riacceso
            if walkieOpened {
                multipeerManager.startBrowsing()
                multipeerManager.startAdvertising()
            }

            // Riprende l'ascolto della banda HF/POC su cui era rimasto
            if #available(iOS 16.0, *), let live = walkieBand.live {
                LiveRadio.shared.start(live)
            }
        }
    }
    
    private func checkMicrophonePermission() {
        guard !audioManager.hasAudioPermission else { return }
        // Mai chiesto: lo chiede iOS. L'avviso di Talky e' per chi l'ha negato;
        // prima usciva anche al primo avvio, sopra la domanda di iOS, a chi
        // non aveva ancora potuto rispondere (onReceive riceve subito il false
        // iniziale di hasAudioPermission).
        if AVAudioSession.sharedInstance().recordPermission == .undetermined {
            audioManager.requestAudioPermission()
        } else {
            showingPermissionAlert = true
        }
    }
    
    // MARK: - Private Methods

    /// Chi ha scelto "Sono da solo" ascolta: microfono e Rete locale si chiedono
    /// quando apre il walkie, non prima di averne bisogno. Con la guida aperta la
    /// ricerca parte al passo in cui serve.
    private var walkieCanWait: Bool {
        pairingGuide != nil
            || (isRadioMode || walkieBand != .local) && AVAudioSession.sharedInstance().recordPermission == .undetermined
    }

    private func closeGuide() {
        pairingGuide = nil
        settingsManager.hasSeenFirstRunCoach = true
    }

    private func openWalkie() {
        guard !walkieOpened else { return }
        walkieOpened = true
        checkMicrophonePermission()
        setupMultipeerConnection()
        // Prima le due domande di iOS (microfono e Rete locale), poi la guida.
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { offerGuide() }
        #if DEBUG
        if #available(iOS 16.0, *) { DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { openBandUnderTest() } }
        #endif
    }

    #if DEBUG
    /// `-provaBanda cb` cerca subito una voce sulla CB; con `-provaPagina 2` apre
    /// invece la guida a quella pagina. Per `scripts/prove/bande_iphone.sh`: toccare
    /// lo schermo da fuori vuole ogni volta il codice dell'iPhone, questo no.
    @available(iOS 16.0, *)
    private func openBandUnderTest() {
        guard let band = UserDefaults.standard.string(forKey: "provaBanda").flatMap(WalkieBand.init), let live = band.live else { return }
        showWhatsNew = false
        selectBand(band)
        if UserDefaults.standard.integer(forKey: "provaPagina") > 0 { bandGuide = band } else { startFromGuide(live) }
    }
    #endif

    private func setupMultipeerConnection() {
        // La domanda sulla Rete locale la fa iOS alla prima ricerca vera; chiusa
        // quella, `riprendiDopoPrimoPiano` fa ripartire la ricerca da capo.
        multipeerManager.startAdvertising()
        multipeerManager.startBrowsing()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
            // Da qui e non solo da Esplora: il permesso Rete locale (concesso o
            // negato) entra nel percorso anche di chi Esplora non la apre mai.
            LocalNetworkGuard.shared.check()
            #if DEBUG && targetEnvironment(simulator)
            // `-screenshotPairing YES`: telefoni finti in Esplora (vedi
            // MultipeerManager.mostraPerProva), quando la ricerca e' gia'
            // partita: nel simulatore succede circa 3 s dopo l'avvio.
            if UserDefaults.standard.bool(forKey: "screenshotPairing") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 5) {
                    multipeerManager.mostraPerProva()
                }
            }
            #endif
        }
    }
    
    /// Il tasto PTT e' davvero a schermo: dal Watch valgono le stesse condizioni.
    private var walkieInHand: Bool { isPoweredOn && !isRadioMode && walkieBand == .local }

    private func tellWrist() {
        WristLink.shared.walkie(peers: walkieInHand ? connectedWalkiePeerCount : 0, channel: multipeerManager.channelLabel)
    }

    private func startTransmitting() {
        FirstTimeEventTracker.shared.fireOnce(FirstTimeEventTracker.Events.pttPress)

        guard hasWalkieConnection else {
            multipeerManager.lastError = WalkieTalkieError.noConnectedPeers
            hapticManager.error()
            return
        }

        // Verifica permessi audio prima di iniziare la trasmissione
        guard audioManager.hasAudioPermission else {
            audioManager.requestAudioPermission()
            hapticManager.warning()
            return
        }

        hapticManager.transmissionStarted()
        isTransmitting = true
        // Avoid showing the app-open ad if the user backgrounds the app
        // while still pressing the PTT button.
        adManager.appOpen.suppressNextResume = true
        multipeerManager.startTransmitting()
        ThemeSoundManager.shared.play(.transmitStart)
    }
    
    private func stopTransmitting() {
        let reachedSomeone = isTransmitting && hasWalkieConnection
        hapticManager.transmissionEnded()
        isTransmitting = false
        multipeerManager.stopTransmitting()
        // Dopo il rilascio del PTT e non durante: il prompt di sistema a dito
        // premuto interromperebbe la trasmissione.
        if reachedSomeone {
            notificationManager.requestAfterFirstSuccess("transmission")
        }
    }
    
    private func getTabTitle(_ index: Int) -> String {
        switch index {
        case 0: return "talk".localized
        case 1: return "explore".localized
        case 2: return "connections".localized
        case 3: return "settings_tab".localized
        default: return "unknown".localized
        }
    }
}

struct PairingGuideOpening: Identifiable {
    let source: String
    var id: String { source }
}

private struct TalkButtonTopKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

private struct TabBarHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

struct TabButton: View {
    let icon: String
    let title: String
    let isSelected: Bool
    let action: () -> Void
    
    var body: some View {
        Button(action: {
            if !isSelected {
                HapticManager.shared.selectionChanged()
            }
            action()
        }) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(isSelected ? .yellow : .white)
                
                // Su una riga sola: sul display esterno del Duo la barra e'
                // piu' stretta e "Impostazioni" andava a capo a meta' parola.
                Text(title)
                    .font(.caption)
                    .foregroundColor(isSelected ? .yellow : .white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    ContentView()
        .environmentObject(AdManager.shared)
}
