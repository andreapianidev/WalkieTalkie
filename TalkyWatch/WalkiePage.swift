//creato da Andrea Piani - 12/11/26 - https://www.andreapiani.com - WalkiePage.swift
//  TalkyWatch
//
//  Il PTT sul polso. Con una stanza privata aperta sull'iPhone si parla e si
//  sente dal Watch. Senza stanza il tasto fa trasmettere l'iPhone con il suo
//  microfono, sullo stesso canale e agli stessi dispositivi del walkie: utile
//  con il telefono sul cruscotto o nello zaino.

import SwiftUI
import WatchKit

struct WalkiePage: View {
    let isFront: Bool
    @EnvironmentObject private var phone: PhoneLink
    @Environment(\.scenePhase) private var scenePhase
    @GestureState private var held = false
    @State private var pressed = false
    /// La risposta a una pressione gia' lasciata non deve toccare quella dopo.
    @State private var count = 0
    /// Il passaggio in corso e' in una stanza: il rilascio va dove e' andata la pressione.
    @State private var pressedInRoom = false
    /// Perche' l'ultima pressione non e' passata.
    @State private var problem: String?

    private var inRoom: Bool { !phone.room.isEmpty }

    var body: some View {
        VStack(spacing: 8) {
            Label(title, systemImage: "lock.fill")
                .labelStyle(RoomLabel(locked: inRoom))
                .font(.system(.caption, design: .monospaced).weight(.heavy))
                .foregroundStyle(TalkyDial.amber)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Circle()
                .fill(pressed ? TalkyDial.amber : Color.white.opacity(0.12))
                .overlay(Circle().stroke(TalkyDial.amber, lineWidth: 3))
                .overlay {
                    VStack(spacing: 2) {
                        Image(systemName: !pressed && !phone.talker.isEmpty ? "speaker.wave.2.fill" : "mic.fill").font(.title2)
                        Text(pressed ? "wr_talking".wrist : "PTT")
                            .font(.system(.caption2, design: .monospaced).weight(.bold))
                    }
                    .foregroundStyle(pressed ? .black : .white)
                }
                .frame(maxWidth: 110, maxHeight: 110)
                .contentShape(Circle())
                // GestureState torna falso anche quando il gesto viene annullato
                // (cambio pagina, polso abbassato): il tasto non resta premuto.
                .highPriorityGesture(DragGesture(minimumDistance: 0).updating($held) { _, state, _ in state = true })
                .onChange(of: held) { _, down in down ? press() : release() }
                .accessibilityLabel("wr_hold".wrist)
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("ptt")

            Text(status)
                .font(.footnote)
                .multilineTextAlignment(.center)
                .foregroundStyle(problem != nil && problem != "wr_press_again" ? TalkyDial.color(.closed) : .secondary)
                .lineLimit(4)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 4)
        .onChange(of: isFront && scenePhase == .active, initial: true) { _, open in
            if !open { release() }
            phone.listen(open)
        }
        .onReceive(phone.turnLost) {
            guard pressed, pressedInRoom else { return }
            phone.releaseRoom()
            fail("wr_room_wait")
        }
    }

    private var title: String {
        if inRoom { return phone.room }
        return phone.channel.isEmpty ? "WALKIE" : phone.channel.uppercased()
    }

    private var status: String {
        if let problem { return problem.wrist }
        if inRoom {
            if pressed { return "wr_hold_on".wrist }
            if !phone.talker.isEmpty { return phone.talker }
            return phone.roomPeers == 0 ? "wr_room_empty".wrist : String(format: "wr_peers".wrist, phone.roomPeers)
        }
        if phone.peers == 0, phone.roomsOpen { return "wr_room_how".wrist }
        if pressed { return "wr_phone_mic".wrist }
        return String(format: "wr_peers".wrist, phone.peers)
    }

    private func press() {
        guard !pressed else { return }
        pressed = true
        pressedInRoom = inRoom
        problem = nil
        count += 1
        let mine = count
        tap(.start)
        Task {
            guard pressed, count == mine else { return }
            if pressedInRoom {
                let result = await phone.pressRoom()
                guard count == mine else { return }
                switch result {
                case .onAir: break
                case .askedMic:
                    pressed = false
                    problem = "wr_press_again"
                case .connecting: fail("wr_room_wait")
                case .openPhone: fail("wr_open_phone")
                case .micDenied: fail("wr_mic_denied")
                case .phoneAway: fail("wr_phone_bring")
                }
                // Lasciato mentre l'iPhone rispondeva: il microfono non resta acceso.
                if result == .onAir, !pressed { phone.releaseRoom() }
            } else {
                let result = await phone.ptt(true)
                guard pressed, count == mine else { return }
                switch result {
                case .phoneAway: fail("wr_phone_bring")
                // Nessuno dall'altra parte: lo si sente subito, senza guardare.
                case .sent(peers: 0): tap(.failure)
                case .sent: break
                }
            }
        }
    }

    private func release() {
        guard pressed else { return }
        pressed = false
        tap(.stop)
        if pressedInRoom {
            phone.releaseRoom()
        } else {
            Task { _ = await phone.ptt(false) }
        }
    }

    private func fail(_ why: String) {
        problem = why
        pressed = false
        tap(.failure)
    }
}

/// Il lucchetto c'e' solo nelle stanze private.
private struct RoomLabel: LabelStyle {
    let locked: Bool

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) {
            if locked { configuration.icon }
            configuration.title
        }
    }
}

/// La vibrazione al polso. Nel simulatore e' un suono nelle casse del Mac: si salta.
@MainActor func tap(_ kind: WKHapticType) {
    #if !targetEnvironment(simulator)
    WKInterfaceDevice.current().play(kind)
    #endif
}
