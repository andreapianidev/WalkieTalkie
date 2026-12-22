// Un KiwiSDR che accetta il WebSocket e poi tace: KiwiListener deve
// arrendersi da solo, cosi' LiveRadio passa al ricevitore dopo.
// Lo lancia prova_kiwi_muto.sh, con la porta del server finto.
import Foundation

@main
struct ProvaKiwiMuto {
    static func main() async {
        let porta = Int(CommandLine.arguments[1])!
        let muto = KiwiReceiver(id: "muto", name: "muto", host: "127.0.0.1", port: porta,
                                latitude: 0, longitude: 0, location: "", users: 0, slots: 8, snr: nil)
        let ascolto = KiwiListener(receiver: muto, tuning: Tuning(hz: 5_505_000, emission: .usb, bandwidth: 2800))
        let inizio = ContinuousClock.now
        Task { await ascolto.connect() }
        Task {
            try? await Task.sleep(for: .seconds(25))
            print("NO   dopo 25 s e' ancora in collegamento")
            exit(1)
        }
        for await evento in ascolto.events {
            if case .link(.dropped(let perche)) = evento {
                let secondi = (ContinuousClock.now - inizio).components.seconds
                print((11 ... 16).contains(secondi) ? "ok  " : "NO  ", "arreso dopo \(secondi) s: \(perche)")
                exit((11 ... 16).contains(secondi) ? 0 : 1)
            }
        }
    }
}
