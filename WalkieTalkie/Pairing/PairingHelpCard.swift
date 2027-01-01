//creato da Andrea Piani - 09/11/26 - https://www.andreapiani.com - PairingHelpCard.swift
//  WalkieTalkie

import Combine
import SwiftUI

/// Quello che si vede in Esplora quando non c'e' nessuno: e' il punto esatto in
/// cui chi ha appena installato si blocca e cancella l'app ("non trova l'altro
/// iPhone", quasi tutte le recensioni negative).
///
/// Tre stati, nell'ordine in cui contano:
/// - permesso Rete locale negato: senza quello non si trovera' mai nessuno,
///   quindi lo si dice in rosso con il tasto per le Impostazioni;
/// - appena aperto: si sta cercando, e intanto si puo' invitare chi e' accanto;
/// - dopo `helpDelay` secondi senza nessuno: la lista dei controlli da fare,
///   e per chi e' da solo l'ascolto dal vivo della CB, cosi' l'app gli da'
///   qualcosa da sentire invece di una ricerca che non trovera' nessuno.
struct PairingHelpCard: View {
    @ObservedObject private var network = LocalNetworkGuard.shared
    let searchStarted: Date
    let onSearchAgain: () -> Void
    /// Porta alla banda CB. Nil dove l'ascolto dal vivo non c'e' (iOS 15).
    var onListenCB: (() -> Void)? = nil
    /// Porta alle stanze private via internet. Nil dove non ci sono (iOS 15).
    var onRooms: (() -> Void)? = nil

    @State private var now = Date()
    @State private var showInvite = false
    /// La ricerca per cui la scheda d'aiuto e' gia' stata contata: una volta
    /// per ricerca, non a ogni battito del timer.
    @State private var loggedSearch: Date?

    static let helpDelay: TimeInterval = 20

    private var showChecklist: Bool { now.timeIntervalSince(searchStarted) >= Self.helpDelay }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if network.isDenied {
                deniedBlock
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("no_devices_detected".localized)
                        .font(.body.weight(.semibold))
                        .foregroundColor(Color("PrimaryTextColor"))
                }
                if showChecklist {
                    Text("pairing_help_title".localized)
                        .font(.headline)
                        .foregroundColor(Color("PrimaryTextColor"))
                    PairingChecklist(onRooms: onRooms)
                    HStack(spacing: 10) {
                        smallButton("pairing_search_again".localized, icon: "arrow.clockwise", action: onSearchAgain)
                        smallButton("pairing_open_settings".localized, icon: "gearshape", action: { LocalNetworkGuard.openAppSettings() })
                    }
                    if let onListenCB {
                        Button {
                            Funnel.log(Funnel.pairingListenCB)
                            onListenCB()
                        } label: {
                            Label("pairing_listen_cb".localized, systemImage: "radio")
                                .font(.subheadline.weight(.semibold))
                                .foregroundColor(.yellow)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color.black))
                        }
                    }
                } else {
                    Text("ensure_devices_open".localized)
                        .font(.caption)
                        .foregroundColor(Color("PrimaryTextColor").opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                showInvite = true
            } label: {
                Label("invite_button".localized, systemImage: "qrcode")
                    .font(.body.weight(.semibold))
                    .foregroundColor(Color("BackgroundColor"))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color("PrimaryTextColor")))
            }
            Text("invite_hint".localized)
                .font(.caption)
                .foregroundColor(Color("PrimaryTextColor").opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 6)
        .onAppear {
            network.check()
            logHelpIfShown()
        }
        .onReceive(Timer.publish(every: 2, on: .main, in: .common).autoconnect()) {
            now = $0
            logHelpIfShown()
        }
        .onChange(of: network.isDenied) { _ in logHelpIfShown() }
        .sheet(isPresented: $showInvite) { InviteSheet(source: "explore") }
    }

    private func logHelpIfShown() {
        guard network.isDenied || showChecklist, loggedSearch != searchStarted else { return }
        loggedSearch = searchStarted
        Funnel.log(Funnel.pairingHelpShown, ["state": network.isDenied ? "denied" : "checklist"])
    }

    private var deniedBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("pairing_denied_title".localized, systemImage: "exclamationmark.octagon.fill")
                .font(.headline)
                .foregroundColor(.red)
            Text("pairing_denied_body".localized)
                .font(.body)
                .foregroundColor(Color("PrimaryTextColor"))
                .fixedSize(horizontal: false, vertical: true)
            Button(action: { LocalNetworkGuard.openAppSettings() }) {
                Label("pairing_open_settings".localized, systemImage: "gearshape.fill")
                    .font(.body.weight(.semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.red))
            }
        }
    }

    private func smallButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(Color("PrimaryTextColor"))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: 10).stroke(Color("PrimaryTextColor").opacity(0.4)))
        }
    }
}

/// I controlli da fare quando due telefoni non si trovano o non si collegano,
/// nell'ordine delle cause piu' frequenti nelle recensioni, con la distanza
/// vera e la strada per chi e' lontano.
struct PairingChecklist: View {
    var onRooms: (() -> Void)? = nil

    private static let steps = [
        "pairing_help_step_open",
        "pairing_help_step_foreground",
        "pairing_help_step_radios",
        "pairing_help_step_permission",
        "pairing_help_step_channel",
        "pairing_help_step_close",
        "pairing_help_step_version",
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { index, key in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.caption.bold())
                        .foregroundColor(Color("BackgroundColor"))
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Color("PrimaryTextColor")))
                    Text(key.localized)
                        .font(.subheadline)
                        .foregroundColor(Color("PrimaryTextColor"))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Label {
                Text(HomeShop.shared.key("pairing_range_note").localized)
                    .font(.footnote)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.75))
            }
            if let onRooms {
                Button(action: onRooms) {
                    Label("pairing_open_rooms".localized, systemImage: "globe")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(Color("PrimaryTextColor"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 10).stroke(Color("PrimaryTextColor").opacity(0.4)))
                }
            }
        }
    }
}
