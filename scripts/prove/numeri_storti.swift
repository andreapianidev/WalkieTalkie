//creato da Andrea Piani - 30/12/26 - https://www.andreapiani.com - numeri_storti.swift
//  Numeri impossibili scritti a mano o mandati da un server: Talky li scarta,
//  invece di chiudersi convertendoli. Si lancia con prova_numeri_storti.sh.

import Foundation

@main
struct ProvaNumeriStorti {
    static func controlla(_ nome: String, _ va: Bool) {
        print(va ? "ok  " : "NO  ", nome)
        if !va { exit(1) }
    }

    static func riga(gps: String) -> [String: Any] {
        ["offline": "no", "status": "active", "url": "http://kiwi.example:8073", "bands": "0-30000000", "gps": gps]
    }

    static func main() async {
        let assurde = ["nan", "inf", "-inf", "1e300", String(repeating: "9", count: 40), "-1", ""]
        controlla("27,555 e 27555 valgono", CitizensBand.typed("27,555") == 27_555_000 && CitizensBand.typed(" 27555 ") == 27_555_000)
        controlla("frequenze assurde scartate", assurde.allSatisfy { CitizensBand.typed($0) == nil })

        // Campo 5, lunghezza a 64 bit tutti accesi, poi un byte.
        let lunghissimo = Data([0x2A] + [UInt8](repeating: 0xFF, count: 9) + [0x01, 0x41])
        controlla("lunghezza impossibile in un messaggio delle stanze", ProtoFields(lunghissimo) == nil)
        controlla("lunghezza oltre la fine", ProtoFields(Data([0x2A, 0x05, 0x41])) == nil)
        controlla("messaggio buono", ProtoFields(Data([0x2A, 0x01, 0x41]))?.string(5) == "A")

        controlla("posti assurdi dei ricevitori", ["(nan, 9)", "(45, inf)", "(1e300, 9)"].allSatisfy { KiwiDirectory.receiver(riga(gps: $0)) == nil })
        controlla("ricevitore buono", KiwiDirectory.receiver(riga(gps: "(45.0, 9.0)")) != nil)

        for durata in ["inf", "nan", "1e300", "-5"] {
            controlla("playlist con durata \(durata)", StreamTap.targetDuration("#EXTM3U\n#EXT-X-TARGETDURATION:\(durata)\n") == 6)
        }
        controlla("playlist buona", StreamTap.targetDuration("#EXTM3U\n#EXT-X-TARGETDURATION:10\n") == 10)

        // Un ricevitore vero che risponde numeri impossibili: si passa al prossimo.
        let porta = Int(CommandLine.arguments[1])!
        for frequenza in ["inf", "nan", "0", "1e300"] {
            let kiwi = KiwiReceiver(id: "storto", name: "storto", host: "127.0.0.1", port: porta,
                                    latitude: 0, longitude: 0, location: "", users: 0, slots: 8, snr: nil)
            let ascolto = KiwiListener(receiver: kiwi, tuning: Tuning(hz: 5_505_000, emission: .usb, bandwidth: 2800))
            let orologio = Task { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { print("NO   nessuna risposta"); exit(1) } }
            Task { await ascolto.connect() }
            for await evento in ascolto.events {
                if case .link(.refused) = evento { break }
                if case .link(.online) = evento { controlla("ricevitore con \(frequenza) rifiutato", false) }
            }
            orologio.cancel()
            await ascolto.disconnect()
            controlla("ricevitore con \(frequenza) rifiutato", true)
        }
    }
}
