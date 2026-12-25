//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - PairingGuide.swift
//  WalkieTalkie

import AVFoundation
import Combine
import MultipeerConnectivity
import SwiftUI

/// Il primo collegamento, accompagnato fino alla fine: finisce quando i due
/// telefoni si sono sentiti, non quando compare "collegato".
///
/// Fra il 20/11 e il 20/12/2026 il 48% dei nuovi utenti premeva il PTT, il 21%
/// trovava un telefono e il 12% si collegava: chi non ci riusciva doveva capire
/// da solo cosa mancava. Qui i controlli li fa l'app e si vede un problema alla
/// volta, con il tasto che lo risolve.
struct PairingGuide: View {
    @ObservedObject var multipeer: MultipeerManager
    @ObservedObject var audio: AudioManager
    let source: String
    let startTalking: () -> Void
    let stopTalking: () -> Void
    /// Accende la ricerca: e' qui che iOS chiede microfono e Rete locale, dopo
    /// che si e' detto a cosa servono.
    let onSearch: () -> Void
    /// Le stanze via internet, per chi e' lontano. Nil su iOS 15.
    var onRooms: (() -> Void)?
    let onClose: () -> Void

    @ObservedObject private var others = TalkyCrossPlatformManager.shared
    @ObservedObject private var network = LocalNetworkGuard.shared
    @StateObject private var radios = RadioChecks()
    @State private var otherIsReady = false
    @State private var searchingSince = Date()
    @State private var now = Date()
    @State private var isTalking = false
    @State private var talkingSince: Date?
    @State private var hasSpoken = false
    @State private var hasHeard = false
    @State private var showShare = false
    @State private var lastLogged = ""

    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    if let guest = multipeer.receivedInvitation?.0 {
                        invitation(from: guest)
                    } else {
                        switch step {
                        case .install: installStep
                        case .search: searchStep
                        case .join: joinStep
                        case .voice: voiceStep
                        }
                    }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
            }
        }
        .background(Color("BackgroundColor").ignoresSafeArea())
        .foregroundColor(Color("PrimaryTextColor"))
        .animation(.easeInOut(duration: 0.3), value: step)
        .onAppear {
            radios.start()
            Funnel.log(Funnel.guideOpened, ["source": source])
            log(step)
        }
        .onDisappear {
            radios.stop()
            release()
        }
        .onReceive(tick) { now = $0 }
        .onChange(of: step) { new in
            if new == .search { searchingSince = Date() }
            if new != .voice { release() }
            if new == .voice { HapticManager.shared.success() }
            log(new)
        }
        .onChange(of: obstacle) { problem in
            guard let problem, step == .search else { return }
            Funnel.log(Funnel.guideObstacle, ["reason": problem.rawValue])
        }
        .onReceive(multipeer.$isReceiving.removeDuplicates()) { if $0 { hasHeard = true } }
        .sheet(isPresented: $showShare) {
            ShareSheet(items: [String(format: "invite_message".localized, InviteSheet.storeURL.absoluteString)]) { sent in
                if sent { Funnel.log(Funnel.inviteShared, ["channel": "link", "source": "guide"]) }
            }
        }
    }

    // MARK: Dove siamo

    private var isConnected: Bool { !multipeer.connectedPeers.isEmpty || others.connectedPeerCount > 0 }

    private var joining: (peer: MCPeerID, phase: Tentativi.Fase)? {
        for peer in multipeer.discoveredPeers {
            if let phase = multipeer.faseCollegamento(peer), phase.inCorso { return (peer, phase) }
        }
        return nil
    }

    private var failed: (peer: MCPeerID, reason: Tentativi.Motivo)? {
        for peer in multipeer.discoveredPeers {
            if case .fallito(let reason)? = multipeer.faseCollegamento(peer) { return (peer, reason) }
        }
        return nil
    }

    private var step: PairingStep {
        PairingStep.current(otherIsReady: otherIsReady, connected: isConnected, joining: joining != nil,
                            seesSomeone: !multipeer.discoveredPeers.isEmpty)
    }

    private var obstacle: PairingObstacle? {
        PairingObstacle.first(networkDenied: network.isDenied, wifiOn: radios.wifiOn, bluetoothOn: radios.bluetoothOn,
                              searching: now.timeIntervalSince(searchingSince))
    }

    private var friendName: String {
        multipeer.currentTalkerName ?? multipeer.connectedPeers.first?.displayName ?? "Talky"
    }

    private func log(_ step: PairingStep) {
        let name = "\(step)"
        guard name != lastLogged else { return }
        lastLogged = name
        Funnel.log(Funnel.guideStep, ["step": name])
    }

    private func close() {
        Funnel.log(Funnel.guideClosed, ["step": "\(step)", "spoken": hasSpoken ? 1 : 0, "heard": hasHeard ? 1 : 0])
        onClose()
    }

    // MARK: Pezzi comuni

    private var header: some View {
        HStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(PairingStep.allCases, id: \.self) { item in
                    Capsule()
                        .fill(Color("PrimaryTextColor").opacity(item.rawValue <= step.rawValue ? 1 : 0.2))
                        .frame(height: 6)
                }
            }
            .frame(maxWidth: 200)
            .accessibilityElement()
            .accessibilityLabel(String(format: Tour.text("guide_step"), step.rawValue + 1, PairingStep.allCases.count))
            Spacer()
            Button(Tour.text("guide_later"), action: close)
                .font(.subheadline)
                .opacity(0.75)
        }
        .padding(.horizontal, 24)
        .padding(.top, 18)
        .padding(.bottom, 6)
    }

    private func heading(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 10) {
            Text(title)
                .font(.title.bold())
            Text(detail)
                .font(.body)
                .opacity(0.8)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func mainButton(_ title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            HapticManager.shared.lightTap()
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.headline)
            .foregroundColor(Color("BackgroundColor"))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .padding(.horizontal, 12)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color("PrimaryTextColor")))
        }
        .buttonStyle(.plain)
    }

    private func quietButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 14).stroke(Color("PrimaryTextColor").opacity(0.4)))
        }
        .buttonStyle(.plain)
    }

    private func card<Content: View>(_ tint: Color, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12, content: content)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 16).fill(Color("SurfaceColor")))
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(tint, lineWidth: 1.5))
    }

    // MARK: 1, Talky sull'altro telefono

    private var installStep: some View {
        Group {
            heading("invite_title".localized, Tour.text("guide_install_body"))
            if let qr = InviteSheet.qrImage {
                Image(uiImage: qr)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 190, height: 190)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                    .accessibilityLabel("invite_qr_caption".localized)
            }
            mainButton(Tour.text("guide_install_ready")) {
                otherIsReady = true
                searchingSince = Date()
                onSearch()
                network.check()
            }
            quietButton("invite_share".localized, icon: "square.and.arrow.up") { showShare = true }
        }
    }

    // MARK: 2, si cercano

    private var searchStep: some View {
        Group {
            if multipeer.discoveredPeers.isEmpty {
                // Con un problema da risolvere la soluzione sale in cima.
                if obstacle == nil {
                    ZStack {
                        BroadcastRings(color: Color("PrimaryTextColor"))
                        Image(systemName: "iphone.radiowaves.left.and.right")
                            .font(.system(size: 54, weight: .medium))
                    }
                    .frame(width: 220, height: 200)
                }
                heading(Tour.text("guide_search_title"), Tour.text("guide_search_body"))
                if let obstacle { obstacleCard(obstacle) }
                readyRows
                if let onRooms, obstacle == .otherPhone {
                    quietButton("pairing_open_rooms".localized, icon: "globe", action: onRooms)
                }
            } else {
                if failed == nil { heading(Tour.text("guide_found_title"), Tour.text("guide_found_body")) }
                if let failed {
                    PairingTroubleCard(peerName: failed.peer.displayName, motivo: failed.reason,
                                       onRetry: { multipeer.riprova(failed.peer) }, onRooms: onRooms)
                        .id("\(failed.peer.hash)-\(failed.reason.rawValue)")
                }
                ForEach(multipeer.discoveredPeers.filter { $0 != failed?.peer }, id: \.self) { peer in
                    mainButton(String(format: Tour.text("guide_connect"), peer.displayName), icon: "link") {
                        multipeer.invitePeer(peer)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func obstacleCard(_ problem: PairingObstacle) -> some View {
        switch problem {
        case .localNetwork:
            card(.red) {
                obstacleText("pairing_denied_title".localized, "pairing_denied_body".localized, .red)
                quietButton("pairing_open_settings".localized, icon: "gearshape.fill") { LocalNetworkGuard.openAppSettings() }
            }
        case .wifiOff:
            card(.orange) { obstacleText(Tour.text("guide_wifi_off_title"), Tour.text("guide_wifi_off_body"), .orange) }
        case .bluetoothOff:
            card(.orange) { obstacleText(Tour.text("guide_bluetooth_off_title"), Tour.text("guide_bluetooth_off_body"), .orange) }
        case .otherPhone:
            card(.orange) {
                obstacleText(Tour.text("guide_other_title"), nil, .orange)
                ForEach(["pairing_help_step_foreground", "pairing_help_step_radios", "pairing_help_step_permission",
                         "pairing_help_step_channel"], id: \.self) { key in
                    Label {
                        Text(key.localized).font(.subheadline).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Image(systemName: "chevron.forward").font(.caption.bold())
                    }
                }
                quietButton("pairing_search_again".localized, icon: "arrow.clockwise") {
                    searchingSince = Date()
                    others.start()
                    multipeer.cercaDiNuovo()
                }
            }
        }
    }

    @ViewBuilder
    private func obstacleText(_ title: String, _ detail: String?, _ tint: Color) -> some View {
        Label {
            Text(title)
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(tint)
        }
        .font(.headline)
        .fixedSize(horizontal: false, vertical: true)
        if let detail {
            Text(detail)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Quello che su questo telefono e' gia' a posto: chi guarda sa che manca
    /// solo l'altro.
    private var readyRows: some View {
        VStack(alignment: .leading, spacing: 10) {
            if radios.wifiOn { ready("Wi-Fi") }
            if radios.bluetoothOn == true {
                ready("Bluetooth")
            } else if radios.canAskBluetooth, obstacle == .otherPhone {
                quietButton(Tour.text("guide_bluetooth_check"), icon: "dot.radiowaves.left.and.right") { radios.checkBluetooth() }
            }
            ready(String(format: Tour.text("guide_channel"), multipeer.liveActivityChannelDisplayNamePublic))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func ready(_ text: String) -> some View {
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: "checkmark.circle.fill")
        }
    }

    // MARK: 3, la risposta

    private func invitation(from guest: MCPeerID) -> some View {
        Group {
            PhonesTalking(isRunning: true)
                .frame(height: 130)
            heading("connection_request".localized, "\(guest.displayName) " + "wants_to_connect".localized)
            mainButton("accept".localized, icon: "checkmark") { multipeer.acceptInvitation() }
            quietButton("decline".localized, icon: "xmark") { multipeer.declineInvitation() }
        }
    }

    private var joinStep: some View {
        Group {
            PhonesTalking(isRunning: true)
                .frame(height: 130)
            if let joining {
                switch joining.phase {
                case .invito:
                    heading(Tour.text("guide_accept_title"),
                            String(format: "pairing_status_waiting".localized, joining.peer.displayName))
                case .nuovoTentativo:
                    heading(Tour.text("guide_accept_title"),
                            String(format: "pairing_status_retrying".localized, joining.peer.displayName))
                default:
                    heading(String(format: "pairing_status_connecting".localized, joining.peer.displayName),
                            Tour.text("guide_stay_close"))
                }
            }
            ProgressView()
        }
    }

    // MARK: 4, la prova della voce

    private var voiceStep: some View {
        Group {
            heading(hasSpoken && hasHeard ? Tour.text("guide_done_title") : Tour.text("guide_voice_title"),
                    hasSpoken && hasHeard ? Tour.text("guide_done_body") : Tour.text("guide_voice_body"))

            if !audio.hasAudioPermission {
                card(.red) {
                    obstacleText("microphone_permission_required".localized, "microphone_permission_message".localized, .red)
                    quietButton("pairing_open_settings".localized, icon: "gearshape.fill") { LocalNetworkGuard.openAppSettings() }
                }
            }
            if radios.volume < 0.2 {
                card(.orange) { obstacleText(Tour.text("guide_volume_title"), Tour.text("guide_volume_body"), .orange) }
            }

            talkButton

            VStack(alignment: .leading, spacing: 12) {
                test(hasSpoken, Tour.text("guide_spoken"))
                test(hasHeard, hasHeard ? String(format: Tour.text("guide_heard"), friendName) : Tour.text("guide_hear"))
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if hasSpoken && hasHeard {
                mainButton(Tour.text("guide_finish"), action: close)
            }
        }
    }

    private var talkButton: some View {
        ZStack {
            if isTalking || multipeer.isReceiving {
                BroadcastRings(color: isTalking ? .red : .green)
            }
            Circle()
                .fill(isTalking ? Color.red : Color("PrimaryTextColor"))
                .frame(width: 148, height: 148)
            VStack(spacing: 6) {
                Image(systemName: multipeer.isReceiving ? "speaker.wave.2.fill" : "mic.fill")
                    .font(.system(size: 40))
                Text(Tour.text("guide_hold"))
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.6)
            }
            .foregroundColor(isTalking ? .white : Color("BackgroundColor"))
            .frame(width: 122)
        }
        .frame(width: 240, height: 210)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { _ in press() }
            .onEnded { _ in release() })
        .accessibilityElement()
        .accessibilityLabel(Tour.text("guide_hold"))
        .accessibilityAddTraits(.isButton)
        // Con VoiceOver non si tiene premuto: un tocco parla, il secondo smette.
        .accessibilityAction { isTalking ? release() : press() }
    }

    private func press() {
        guard !isTalking, isConnected else { return }
        isTalking = true
        talkingSince = Date()
        startTalking()
    }

    private func release() {
        guard isTalking else { return }
        isTalking = false
        stopTalking()
        // Un tocco non e' una frase: l'altro non sentirebbe niente.
        if audio.hasAudioPermission, isConnected, let talkingSince, Date().timeIntervalSince(talkingSince) >= 0.7 {
            hasSpoken = true
        }
    }

    private func test(_ passed: Bool, _ text: String) -> some View {
        Label {
            Text(text)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: passed ? "checkmark.circle.fill" : "circle")
                .foregroundColor(Color("PrimaryTextColor").opacity(passed ? 1 : 0.4))
        }
    }
}
