//creato da Andrea Piani - 15/12/26 - https://www.andreapiani.com - PairingTroubleCard.swift
//  WalkieTalkie

import SwiftUI

/// Quello che si vede in Esplora quando un telefono trovato non si e' collegato
/// nemmeno dopo i giri automatici: il motivo detto in parole semplici, cosa
/// fare, e i tasti per riprovare, invitare l'altro telefono o, se e' lontano,
/// passare alle stanze via internet. Prima restava una rotellina che girava
/// per sempre ("iPhone gefunden, lässt sich nicht koppeln. Bleibt hängen").
struct PairingTroubleCard: View {
    let peerName: String
    let motivo: Tentativi.Motivo
    let onRetry: () -> Void
    var onRooms: (() -> Void)? = nil

    @State private var showInvite = false
    @State private var showChecklist = false

    private var title: String {
        switch motivo {
        case .rifiutato: return String(format: "pairing_fail_declined_title".localized, peerName)
        case .scaduto: return String(format: "pairing_fail_timeout_title".localized, peerName)
        case .negoziazione, .bloccato: return String(format: "pairing_fail_handshake_title".localized, peerName)
        case .perso: return String(format: "pairing_fail_lost_title".localized, peerName)
        case .permesso: return "pairing_denied_title".localized
        }
    }

    private var bodyText: String {
        switch motivo {
        case .rifiutato: return "pairing_fail_declined_body".localized
        case .scaduto: return "pairing_fail_timeout_body".localized
        case .negoziazione, .bloccato: return "pairing_fail_handshake_body".localized
        case .perso: return "pairing_fail_lost_body".localized
        case .permesso: return "pairing_denied_body".localized
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label {
                Text(title).foregroundColor(Color("PrimaryTextColor"))
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            }
            .font(.headline)
            .fixedSize(horizontal: false, vertical: true)
            Text(bodyText)
                .font(.subheadline)
                .foregroundColor(Color("PrimaryTextColor"))
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if motivo == .permesso {
                    filledButton("pairing_open_settings".localized, icon: "gearshape.fill") {
                        LocalNetworkGuard.openAppSettings()
                    }
                } else {
                    filledButton("pairing_try_again".localized, icon: "arrow.clockwise", action: onRetry)
                }
                Button {
                    showInvite = true
                } label: {
                    Label("invite_button_short".localized, systemImage: "qrcode")
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .foregroundColor(Color("PrimaryTextColor"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(RoundedRectangle(cornerRadius: 10).stroke(Color("PrimaryTextColor").opacity(0.4)))
                }
            }

            DisclosureGroup(isExpanded: $showChecklist) {
                PairingChecklist(onRooms: onRooms)
                    .padding(.top, 8)
            } label: {
                Text("pairing_help_title".localized)
                    .font(.subheadline.weight(.semibold))
                    .foregroundColor(Color("PrimaryTextColor"))
            }
            .tint(Color("PrimaryTextColor"))
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color("SurfaceColor")))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange, lineWidth: 1.5))
        .onAppear {
            Funnel.log(Funnel.pairingHelpShown, ["state": "failed_\(motivo.rawValue)"])
        }
        .sheet(isPresented: $showInvite) { InviteSheet(source: "pairing_failed") }
    }

    private func filledButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(Color("BackgroundColor"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color("PrimaryTextColor")))
        }
    }
}
