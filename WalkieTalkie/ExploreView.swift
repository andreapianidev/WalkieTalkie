//creato da Andrea Piani - 2024 - https://www.andreapiani.com - ExploreView.swift

import SwiftUI
import MultipeerConnectivity

struct ExploreView: View {
    @ObservedObject var multipeerManager: MultipeerManager
    /// Chi e' da solo non trovera' nessuno: la scheda d'aiuto gli propone la CB.
    var onListenCB: (() -> Void)? = nil
    /// Per chi e' lontano: le stanze private via internet.
    var onRooms: (() -> Void)? = nil
    /// La guida passo passo al collegamento.
    var onGuide: (() -> Void)? = nil
    @ObservedObject private var crossPlatformManager = TalkyCrossPlatformManager.shared
    @State private var searchWave: Bool = false
    @State private var showPaywall: Bool = false

    /// iPhone 8/SE (667 pt) e simili: pannello di ricerca piu' basso, cosi' la
    /// lista dei dispositivi, con i "+" per invitare, resta sopra la tab bar.
    @Environment(\.talkyCompactHeight) private var isCompact
    private var waveSize: CGFloat { isCompact ? 96 : 130 }

    var body: some View {
        FitOrScroll {
        VStack(spacing: 0) {
            // Header
            headerView

            // Banner Pro discreto: cooldown 7gg gestito da ProUpsellBanner.
            // Posizionato sotto l'header per essere visibile senza coprire il pannello di ricerca.
            ProUpsellBanner(placement: .explore) {
                showPaywall = true
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)

            // Alternativa morbida al paywall: guarda un video → 1h senza ads.
            // Si auto-nasconde per i Pro o se il reward è già attivo.
            RewardAdCTAView(source: "explore_banner")
                .padding(.horizontal, 16)
                .padding(.top, 8)

            // Adaptive banner: low-interaction view, safe for a persistent ad.
            AdaptiveBannerView()
                .padding(.horizontal, 16)
                .padding(.top, 6)

            Spacer()

            // Stato della ricerca (niente radar: Multipeer non da' distanze)
            searchPanel

            Spacer()

            // Device List
            deviceListView

            Spacer(minLength: 100)
        }
        }
        .background(Color("BackgroundColor"))
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallView(trigger: "explore_banner")
        }
        .onAppear {
            searchWave = true
        }
    }
    
    private func searchAgain() {
        if !multipeerManager.isBrowsing { multipeerManager.startBrowsing() }
        if !multipeerManager.isAdvertising { multipeerManager.startAdvertising() }
        crossPlatformManager.start()
        multipeerManager.cercaDiNuovo()
    }

    /// Il telefono Apple con un tentativo andato male da mostrare, il piu'
    /// recente in elenco. Gli altri restano sulla loro riga con il motivo.
    private var failedPeer: (peer: MCPeerID, motivo: Tentativi.Motivo)? {
        for device in detectedDevices where !device.isConnected {
            if let peer = device.applePeerID, case .fallito(let motivo)? = multipeerManager.faseCollegamento(peer) {
                return (peer, motivo)
            }
        }
        return nil
    }

    /// Una riga sola che dice a che punto si e': cerco, trovato, mi collego
    /// (tentativo 2 di 3), collegato.
    private var statusLine: String {
        if let connected = multipeerManager.connectedPeers.first {
            return String(format: "pairing_status_connected".localized, connected.displayName)
        }
        for device in detectedDevices {
            guard let peer = device.applePeerID, let fase = multipeerManager.faseCollegamento(peer) else { continue }
            switch fase {
            case .invito(let numero):
                return String(format: "pairing_status_waiting".localized, peer.displayName) + attemptSuffix(numero)
            case .collegamento(let numero):
                return String(format: "pairing_status_connecting".localized, peer.displayName) + attemptSuffix(numero)
            case .accettato:
                return String(format: "pairing_status_connecting".localized, peer.displayName)
            case .nuovoTentativo(let numero, _):
                return String(format: "pairing_status_retrying".localized, peer.displayName) + attemptSuffix(numero)
            case .collegato, .fallito:
                continue
            }
        }
        if !detectedDevices.isEmpty {
            return String(format: "pairing_status_found".localized, detectedDevices.count)
        }
        return multipeerManager.isBrowsing ? "explore.searching".localized : "explore.search_stopped".localized
    }

    /// " (tentativo 2 di 3)" dal secondo giro: al primo non serve dirlo.
    private func attemptSuffix(_ numero: Int) -> String {
        guard numero > 1 else { return "" }
        return " " + String(format: "pairing_attempt".localized, numero, Tentativi.massimo)
    }

    private var headerView: some View {
        HStack {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Color("PrimaryTextColor"))
                .font(.title2)
            
            Spacer()
            
            VStack {
                Text("explore".localized)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundColor(Color("PrimaryTextColor"))
                Text("scan_nearby_devices".localized)
                    .font(.caption)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.7))
            }
            
            Spacer()
            
            Button(action: searchAgain) {
                Image(systemName: "arrow.clockwise")
                    .foregroundColor(Color("PrimaryTextColor"))
                    .font(.title2)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 15)
    }
    
    /// Pannello di ricerca. Prima qui c'era un radar con anelli a 25, 50, 75 e
    /// 100 metri e i dispositivi disegnati in posizioni casuali: Multipeer non
    /// da' ne' distanza ne' intensita' del segnale, quindi era tutto inventato.
    /// Adesso dice solo quello che l'app sa davvero: se sta cercando e quanti
    /// dispositivi ha trovato. L'animazione e' un'onda senza scala ne' posizioni.
    private var searchPanel: some View {
        VStack(spacing: isCompact ? 10 : 14) {
            ZStack {
                ForEach(0..<2) { i in
                    Circle()
                        .stroke(Color.green.opacity(multipeerManager.isBrowsing ? 0.5 : 0.0), lineWidth: 2)
                        .frame(width: waveSize, height: waveSize)
                        .scaleEffect(searchWave ? 1.0 : 0.35)
                        .opacity(searchWave ? 0.0 : 1.0)
                        .animation(
                            multipeerManager.isBrowsing
                                ? .easeOut(duration: 2.2).repeatForever(autoreverses: false).delay(Double(i) * 1.1)
                                : .default,
                            value: searchWave
                        )
                }

                Circle()
                    .fill(Color("SurfaceColor"))
                    .frame(width: 56, height: 56)
                    .overlay(Circle().stroke(Color.black.opacity(0.12), lineWidth: 1))

                Image(systemName: multipeerManager.isBrowsing
                      ? "antenna.radiowaves.left.and.right"
                      : "antenna.radiowaves.left.and.right.slash")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(Color("PrimaryTextColor"))
            }
            .frame(height: waveSize)
            .accessibilityHidden(true)

            Text(statusLine)
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundColor(Color("PrimaryTextColor"))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 24)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, isCompact ? 12 : 18)
        .background(
            RoundedRectangle(cornerRadius: 20)
                .fill(Color.black.opacity(0.05))
                .overlay(
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.black.opacity(0.1), lineWidth: 1)
                )
        )
        .padding(.horizontal, 20)
    }

    private var deviceListView: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Image(systemName: "list.bullet")
                    .foregroundColor(.black)
                Text("detected_devices".localized)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(.black)
                Spacer()
                Text("\(detectedDevices.count)")
                    .font(.caption)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.7))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.black.opacity(0.1))
                    )
            }

            if !detectedDevices.isEmpty {
                Text("tap_plus_to_invite".localized)
                    .font(.caption)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.65))
                    .fixedSize(horizontal: false, vertical: true)
            }
            
            if let onGuide, multipeerManager.connectedPeers.isEmpty {
                Button(action: onGuide) {
                    Label(Tour.text("guide_open"), systemImage: "link")
                        .font(.body.weight(.semibold))
                        .foregroundColor(.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.yellow))
                }
                .buttonStyle(.plain)
            }

            if detectedDevices.isEmpty {
                PairingHelpCard(searchStarted: multipeerManager.ricercaDal, onSearchAgain: searchAgain,
                                onListenCB: onListenCB, onRooms: onRooms)
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(detectedDevices) { device in
                        deviceRow(for: device)
                    }
                }
                if let failed = failedPeer {
                    PairingTroubleCard(peerName: failed.peer.displayName, motivo: failed.motivo,
                                       onRetry: { multipeerManager.riprova(failed.peer) },
                                       onRooms: onRooms)
                        .id("\(failed.peer.hash)-\(failed.motivo.rawValue)")
                }
            }
        }
        .padding()
        .background(
                RoundedRectangle(cornerRadius: 15)
                    .fill(Color("SurfaceColor"))
            )
        .padding(.horizontal, 20)
    }
    
    private func deviceRow(for device: DetectedDevice) -> some View {
        let fase = device.applePeerID.flatMap { multipeerManager.faseCollegamento($0) }
        let inCorso = fase?.inCorso == true

        return HStack {
            Circle()
                .fill(deviceStatusColor(device, fase: fase))
                .frame(width: 12, height: 12)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(device.name)
                    .font(.body)
                    .fontWeight(.medium)
                    .foregroundColor(.black)
                
                Text(deviceStatusText(device, fase: fase))
                    .font(.caption)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)

                Text(device.transportLabel)
                    .font(.caption2)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.45))
            }
            
            Spacer()
            
            if !device.isConnected, let peerID = device.applePeerID {
                Button(action: {
                    multipeerManager.invitePeer(peerID)
                }) {
                    if inCorso {
                        ProgressView()
                            .scaleEffect(0.75)
                    } else if case .fallito = fase {
                        Image(systemName: "arrow.clockwise.circle.fill")
                            .foregroundColor(.orange)
                            .font(.title3)
                    } else {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(.black)
                            .font(.title3)
                    }
                }
                .disabled(inCorso)
                .accessibilityLabel(inCorso ? deviceStatusText(device, fase: fase)
                                    : (fase == nil ? "send_connection_request".localized : "pairing_try_again".localized))
            }
        }
        .padding()
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.black.opacity(0.05))
        )
    }
    
    /// Calcolato a ogni disegno. Prima era uno stato rinfrescato da `onReceive`
    /// sui `@Published`, che avvisano prima di cambiare valore: l'elenco restava
    /// indietro di un giro, e il primo telefono trovato non compariva finche'
    /// non cambiava qualcos'altro.
    private var detectedDevices: [DetectedDevice] {
        var devices: [DetectedDevice] = []
        
        // Add connected peers
        for peer in multipeerManager.connectedPeers {
            let device = DetectedDevice(
                id: "apple-\(peer.hash)",
                applePeerID: peer,
                name: peer.displayName,
                transportLabel: "Apple",
                isConnected: true,
            )
            devices.append(device)
        }
        
        // Add nearby peers
        for peer in multipeerManager.discoveredPeers {
            if !multipeerManager.connectedPeers.contains(peer) {
                let device = DetectedDevice(
                    id: "apple-\(peer.hash)",
                    applePeerID: peer,
                    name: peer.displayName,
                    transportLabel: "Apple",
                    isConnected: false,
                )
                devices.append(device)
            }
        }

        for peer in crossPlatformManager.peers {
            let isConnected = crossPlatformManager.connectedPeerIDs.contains(peer.id)
            let device = DetectedDevice(
                id: "android-\(peer.id)",
                applePeerID: nil,
                name: peer.name,
                transportLabel: "Android / Cross-platform",
                isConnected: isConnected,
            )
            devices.append(device)
        }
        
        return devices
    }

    private func deviceStatusColor(_ device: DetectedDevice, fase: Tentativi.Fase?) -> Color {
        if device.isConnected { return .green }
        switch fase {
        case .some(.fallito): return .red
        case .some(let fase) where fase.inCorso: return .blue
        default: return .orange
        }
    }

    private func deviceStatusText(_ device: DetectedDevice, fase: Tentativi.Fase?) -> String {
        if device.isConnected { return "connected".localized }
        switch fase {
        case .invito(let numero)?:
            return "pairing_row_waiting".localized + attemptSuffix(numero)
        case .collegamento(let numero)?:
            return "pairing_row_connecting".localized + attemptSuffix(numero)
        case .accettato?:
            return "pairing_row_connecting".localized
        case .nuovoTentativo(let numero, _)?:
            return "pairing_row_retrying".localized + attemptSuffix(numero)
        case .fallito?:
            return "pairing_row_failed".localized
        case .collegato?, nil:
            return "available".localized
        }
    }
}

struct DetectedDevice: Identifiable {
    let id: String
    let applePeerID: MCPeerID?
    let name: String
    let transportLabel: String
    let isConnected: Bool
}

#Preview {
    ExploreView(multipeerManager: MultipeerManager())
}
