//creato da Andrea Piani - 26/12/26 - https://www.andreapiani.com - RoomChat.swift
//  Talky (iOS e Mac)
//
//  I messaggi scritti nella stanza privata, per quando non si puo' parlare:
//  il tasto con quelli da leggere e l'ultimo arrivato, e la finestra dove si
//  scrive. Li riceve chi e' nella stanza in quel momento; uscendo spariscono.

import SwiftUI

/// Sotto il tasto per parlare: apre i messaggi e fa leggere l'ultimo arrivato.
/// La finestra la tiene chi ospita il tasto: il tasto sparisce quando cade la
/// rete o l'altro esce, e si porterebbe via quello che si sta scrivendo.
@available(iOS 16.0, macOS 14.0, *)
struct RoomChatButton: View {
    @ObservedObject private var live = LiveRadio.shared
    let ink: Color
    let accent: Color
    let onAccent: Color
    /// Prima di scrivere si accettano le regole, come prima di parlare.
    let needsRules: () -> Void
    let open: () -> Void

    var body: some View {
        Button(action: show) {
            HStack(spacing: 8) {
                Image(systemName: "text.bubble")
                Text(preview)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if live.unreadNotes > 0 {
                    Text("\(live.unreadNotes)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundColor(onAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(accent))
                }
            }
            .font(.subheadline)
            .foregroundColor(ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Capsule().fill(ink.opacity(0.08)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 420)
        .readingDirection()
        .accessibilityLabel(Tour.text("chat_title"))
        .accessibilityValue(live.unreadNotes > 0 ? "\(live.unreadNotes)" : "")
    }

    private func show() {
        if MumbleManners.rulesAccepted { open() } else { needsRules() }
    }

    private var preview: String {
        guard live.unreadNotes > 0, let last = live.roomNotes.last(where: { !$0.mine }) else { return Tour.text("chat_title") }
        return "\(last.sender): \(last.text)"
    }
}

@available(iOS 16.0, macOS 14.0, *)
struct RoomChat: View {
    @ObservedObject private var live = LiveRadio.shared
    let accent: Color
    let onAccent: Color
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var draft = ""
    @State private var sending = false
    @State private var failed = false
    @FocusState private var writing: Bool

    /// Mentre ci si ricollega non si sa chi c'e': non si dice "sei solo", e non si invia.
    private var alone: Bool { live.inRoom && live.audience == 0 }
    private var length: Int { RoomNote.oneLine(draft).count }
    private var tooLong: Bool { length > RoomNote.maxLength }
    private var canSend: Bool { live.inRoom && (live.audience ?? 0) > 0 && !sending && length > 0 && !tooLong }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(Tour.text("chat_title")).font(.headline)
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                .accessibilityLabel(Tour.text("chat_close"))
            }
            .padding(16)
            Divider()
            if live.roomNotes.isEmpty {
                Text(Tour.text("chat_empty"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                notes
            }
            Divider()
            composer
        }
        .readingDirection()
        #if os(macOS)
        .frame(width: 440, height: 520)
        #endif
        .onAppear {
            live.isReadingNotes = true
            writing = true
        }
        .onDisappear { live.isReadingNotes = false }
        // Usciti dalla stanza non c'e' piu' niente da leggere ne' a chi scrivere.
        .task(id: live.room) { if live.room == nil { dismiss() } }
    }

    private var notes: some View {
        GeometryReader { area in
            ScrollViewReader { list in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(live.roomNotes) { bubble($0).id($0.id) }
                    }
                    .padding(16)
                }
                .task(id: live.roomNotes.last?.id) { showLast(list) }
                // La tastiera accorcia l'elenco e coprirebbe gli ultimi arrivati.
                .task(id: area.size.height) { showLast(list) }
            }
        }
    }

    private func showLast(_ list: ScrollViewProxy) {
        list.scrollTo(live.roomNotes.last?.id, anchor: .bottom)
    }

    private func bubble(_ note: RoomNote) -> some View {
        VStack(alignment: note.mine ? .trailing : .leading, spacing: 3) {
            HStack(spacing: 6) {
                if !note.mine { Text(note.sender).fontWeight(.semibold) }
                Text(note.date, style: .time)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Text(verbatim: note.text)
                .foregroundColor(note.mine ? onAccent : .primary)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(RoundedRectangle(cornerRadius: 14).fill(note.mine ? accent : Color.primary.opacity(0.1)))
            if !note.mine { senderMenu(note) }
        }
        .frame(maxWidth: .infinity, alignment: note.mine ? .trailing : .leading)
        .padding(note.mine ? .leading : .trailing, 40)
    }

    /// Chi disturba si silenzia e si segnala dal suo messaggio, senza cercare.
    private func senderMenu(_ note: RoomNote) -> some View {
        Menu {
            Button(String(format: Tour.text("chat_mute"), note.sender)) { live.muteSender(of: note) }
            Button(Tour.text("chat_report")) {
                if let url = MumbleManners.reportMail(server: "private room", reason: "message",
                                                      quote: "\(note.sender): \(note.text)") { openURL(url) }
            }
        } label: {
            Image(systemName: "hand.raised")
                .font(.footnote)
                .frame(minWidth: 44, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        // Il menu prende la tinta dell'app, gialla: sul foglio chiaro non si vede.
        .tint(.secondary)
        .fixedSize()
        .accessibilityLabel(String(format: Tour.text("chat_mute"), note.sender))
    }

    private var composer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if alone || failed {
                Text(Tour.text(alone ? "guide_title" : "chat_failed"))
                    .font(.caption)
                    .foregroundColor(failed && !alone ? .red : .secondary)
            }
            if tooLong {
                Text(verbatim: "\(length)/\(RoomNote.maxLength)")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.red)
            }
            HStack(spacing: 10) {
                TextField(Tour.text("chat_write"), text: $draft)
                    .textFieldStyle(.roundedBorder)
                    .focused($writing)
                    .submitLabel(.send)
                    .onSubmit(send)
                Button(action: send) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title)
                        .foregroundColor(canSend ? accent : .secondary)
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
                .accessibilityLabel(Tour.text("chat_send"))
            }
        }
        .padding(16)
    }

    private func send() {
        guard canSend else { return }
        let text = draft
        sending = true
        Task {
            failed = await !live.writeNote(text)
            sending = false
            if !failed, draft == text { draft = "" }
            writing = true
        }
    }
}
