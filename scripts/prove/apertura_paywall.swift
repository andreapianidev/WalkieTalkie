// Il trigger che arriva alla pagina deve essere quello richiesto, anche alla
// prima apertura. "prima" e' il modo di Talky fino alla 4.3.2, "ora" quello di
// ContentView da allora in poi. Lo lancia prova_apertura_paywall.sh.
import AppKit
import SwiftUI

@MainActor var arrivati: [String: String] = [:]

struct Pagina: View {
    let modo: String, trigger: String
    var body: some View { Color.black.frame(width: 80, height: 80).onAppear { arrivati[modo] = trigger } }
}

struct Prima: View {
    @State private var aperta = false
    @State private var trigger = "radio_pro_station"
    var body: some View {
        Color.clear.sheet(isPresented: $aperta) { Pagina(modo: "prima", trigger: trigger) }
            .task { trigger = "second_session"; aperta = true }
    }
}

struct Ora: View {
    @State private var paywall: PaywallOpening?
    var body: some View {
        Color.clear.sheet(item: $paywall) { Pagina(modo: "ora", trigger: $0.trigger) }
            .task { paywall = PaywallOpening(trigger: "second_session") }
    }
}

@main
struct Prova {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let finestre = [NSHostingView(rootView: AnyView(Prima())), NSHostingView(rootView: AnyView(Ora()))].map { vista in
            let f = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 120, height: 120), styleMask: [.titled], backing: .buffered, defer: false)
            f.contentView = vista
            f.orderBack(nil)
            return f
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            _ = finestre
            print("prima:", arrivati["prima"] ?? "non aperta")
            let giusto = arrivati["ora"] == "second_session"
            print(giusto ? "ok  " : "NO  ", "ora:", arrivati["ora"] ?? "non aperta")
            exit(giusto ? 0 : 1)
        }
        app.run()
    }
}
