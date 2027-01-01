//creato da Andrea Piani - 09/11/26 - https://www.andreapiani.com - ContactSection.swift
//  WalkieTalkie

import SwiftUI
import MessageUI
import UIKit

/// "Scrivimi" nelle impostazioni: problema, idea o due righe, verso la mail di
/// Andrea. Chi scrive invece di lasciare una stella e' un utente che si puo'
/// ancora aiutare, e in fondo al messaggio ci sono versione, sistema e modello,
/// cosi' non serve chiederli dopo. I dati si vedono nella mail prima di inviarla.
///
/// Il testo si scrive qui e non nella mail: aprendo direttamente la mail con
/// oggetto e destinatario gia' messi, sembrava pronta da spedire e arrivavano
/// mail con i soli dati tecnici (novembre 2026, 4 su 6).
enum ContactTopic: String, Identifiable, CaseIterable {
    case bug, idea, chat

    var id: String { rawValue }

    var title: String {
        switch self {
        case .bug: return "contact_bug".localized
        case .idea: return "contact_idea".localized
        case .chat: return "contact_chat".localized
        }
    }

    var prompt: String {
        switch self {
        case .bug: return "contact_note_bug".localized
        case .idea: return "contact_note_idea".localized
        case .chat: return "contact_note_chat".localized
        }
    }

    var icon: String {
        switch self {
        case .bug: return "ladybug.fill"
        case .idea: return "lightbulb.fill"
        case .chat: return "bubble.left.and.bubble.right.fill"
        }
    }

    var subject: String {
        let tag: String
        switch self {
        case .bug: tag = "contact_subject_bug".localized
        case .idea: tag = "contact_subject_idea".localized
        case .chat: tag = "contact_subject_chat".localized
        }
        return "Talky \(Contact.appVersion): \(tag)"
    }
}

enum Contact {
    static let address = "andreapiani.dev@gmail.com"
    static let reviewURL = URL(string: "https://apps.apple.com/app/id6748584483?action=write-review")!

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }

    /// Sotto questa lunghezza "Invia" resta spento: "Hey" non dice niente.
    static let minimumNote = 10

    static func body(_ note: String) -> String {
        var model = utsname()
        uname(&model)
        let machine = withUnsafeBytes(of: &model.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        let tier = UserDefaults.standard.bool(forKey: "fastboot_isProUser") ? "Pro" : "Free"
        let lang = Locale.preferredLanguages.first ?? "?"
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(trimmed)\n\n---\nTalky \(appVersion) · iOS \(UIDevice.current.systemVersion) · \(machine) · \(lang) · \(tier)"
    }

    static func mailtoURL(subject: String, note: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = address
        c.queryItems = [URLQueryItem(name: "subject", value: subject),
                        URLQueryItem(name: "body", value: body(note))]
        return c.url
    }
}

struct ContactSection: View {
    @State private var writing: ContactTopic?
    @State private var showThanks = false

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            HStack {
                Image(systemName: "envelope.fill")
                    .foregroundColor(Color("PrimaryTextColor"))
                Text("contact_title".localized)
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundColor(Color("PrimaryTextColor"))
                Spacer()
            }

            Text("contact_subtitle".localized)
                .font(.subheadline)
                .foregroundColor(Color("PrimaryTextColor").opacity(0.75))
                .fixedSize(horizontal: false, vertical: true)

            VStack(spacing: 0) {
                ForEach(ContactTopic.allCases) { topic in
                    row(topic.title, icon: topic.icon) { writing = topic }
                    Divider()
                }
                row("contact_rate".localized, icon: "star.fill") {
                    UIApplication.shared.open(Contact.reviewURL)
                }
                Divider()
                row(Thanks.title, icon: "heart.fill") { showThanks = true }
            }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color("SurfaceColor")))
        }
        .padding()
        .background(RoundedRectangle(cornerRadius: 15).fill(Color("SurfaceColor")))
        .sheet(isPresented: $showThanks) { ThanksSheet() }
        .sheet(item: $writing) { topic in
            ContactNote(topic: topic)
        }
    }

    private func row(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .foregroundColor(Color("PrimaryTextColor"))
                    .frame(width: 24)
                Text(title)
                    .font(.body)
                    .foregroundColor(Color("PrimaryTextColor"))
                Spacer()
                Image(systemName: "chevron.forward")
                    .font(.caption)
                    .foregroundColor(Color("PrimaryTextColor").opacity(0.4))
            }
            .padding()
        }
    }
}

/// Il foglio dove si scrive il messaggio. La mail si apre solo dopo, con il
/// testo gia' dentro: se l'utente la manda, il messaggio c'e'.
private struct ContactNote: View {
    let topic: ContactTopic
    @Environment(\.dismiss) private var dismiss
    @State private var note = ""
    @State private var sending = false
    @FocusState private var focused: Bool

    private var ready: Bool {
        note.trimmingCharacters(in: .whitespacesAndNewlines).count >= Contact.minimumNote
    }

    var body: some View {
        NavigationView {
            VStack(alignment: .leading, spacing: 12) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $note)
                        .focused($focused)
                        .padding(4)
                    if note.isEmpty {
                        Text(topic.prompt)
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 12)
                            .allowsHitTesting(false)
                    }
                }
                .background(RoundedRectangle(cornerRadius: 12).fill(Color(.secondarySystemBackground)))

                if !ready {
                    Text("contact_note_short".localized)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding()
            .navigationTitle(topic.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("cancel".localized) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("contact_send".localized) { sending = true }
                        .disabled(!ready)
                }
            }
            .onAppear { focused = true }
        }
        .navigationViewStyle(.stack)
        .contactMail(isPresented: $sending, subject: topic.subject, note: note) { dismiss() }
    }
}

extension View {
    /// La mail ad Andrea con il testo gia' dentro, per i moduli di "Scrivimi" e
    /// per chi lascia Talky Pro (RestaScheda). `onSent` arriva solo a mail
    /// andata, e solo dopo che il suo foglio se n'e' andato: chiudere due fogli
    /// insieme lascia SwiftUI a meta'.
    func contactMail(isPresented: Binding<Bool>, subject: String, note: String,
                     onSent: @escaping () -> Void) -> some View {
        modifier(ContactMail(requested: isPresented, subject: subject, note: note, onSent: onSent))
    }
}

private struct ContactMail: ViewModifier {
    @Binding var requested: Bool
    let subject: String
    let note: String
    let onSent: () -> Void
    @State private var mailing = false
    @State private var sent = false
    @State private var showNoMail = false

    func body(content: Content) -> some View {
        content
        .onChange(of: requested) { now in
            guard now else { return }
            requested = false
            send()
        }
        .sheet(isPresented: $mailing, onDismiss: { if sent { onSent() } }) {
            MailComposer(subject: subject, body: Contact.body(note)) { sent = $0 }
                .ignoresSafeArea()
        }
        .alert("contact_no_mail_title".localized, isPresented: $showNoMail) {
            Button("contact_copy_message".localized) {
                UIPasteboard.general.string = Contact.body(note)
            }
            Button("contact_copy_address".localized) { UIPasteboard.general.string = Contact.address }
            Button("paywall.close".localized, role: .cancel) {}
        } message: {
            Text(String(format: "contact_no_mail_body".localized, Contact.address))
        }
    }

    private func send() {
        if MFMailComposeViewController.canSendMail() {
            sent = false
            mailing = true
        } else if let url = Contact.mailtoURL(subject: subject, note: note) {
            // Gmail o un'altra app di posta impostata come predefinita. Si prova
            // ad aprire invece di chiedere `canOpenURL`, che senza dichiarare lo
            // schema in Info.plist risponde no anche quando un'app c'e'.
            UIApplication.shared.open(url) { opened in
                if opened { onSent() } else { showNoMail = true }
            }
        } else {
            showNoMail = true
        }
    }
}

/// Chi ha reso Talky migliore (Thanks.swift): nome, perche', e il link a
/// dove l'ha fatto.
private struct ThanksSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            List {
                Section {
                    ForEach(Thanks.shown) { entry in
                        VStack(alignment: .leading, spacing: 4) {
                            if let link = entry.link {
                                Link(entry.who, destination: link).font(.headline)
                            } else {
                                Text(entry.who).font(.headline)
                            }
                            Text(entry.why)
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text(Thanks.intro)
                }
            }
            .navigationTitle(Thanks.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("paywall.close".localized) { dismiss() }
                }
            }
        }
        .navigationViewStyle(.stack)
    }
}

private struct MailComposer: UIViewControllerRepresentable {
    let subject: String
    let body: String
    /// true se la mail e' partita o salvata in bozza: il foglio del messaggio
    /// si chiude. Annullata, si torna al testo per correggerlo.
    let onFinish: (Bool) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss, onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let mail = MFMailComposeViewController()
        mail.setToRecipients([Contact.address])
        mail.setSubject(subject)
        mail.setMessageBody(body, isHTML: false)
        mail.mailComposeDelegate = context.coordinator
        return mail
    }

    func updateUIViewController(_ uiViewController: MFMailComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let dismiss: DismissAction
        let onFinish: (Bool) -> Void
        init(dismiss: DismissAction, onFinish: @escaping (Bool) -> Void) {
            self.dismiss = dismiss
            self.onFinish = onFinish
        }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            onFinish(result == .sent || result == .saved)
            dismiss()
        }
    }
}
