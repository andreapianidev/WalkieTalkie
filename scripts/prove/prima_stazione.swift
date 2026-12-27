// La prima radio di chi non ne ha mai ascoltata una. Legge il catalogo vero dei
// due RadioManager. Lo lancia prova_prima_stazione.sh.
import Foundation

@main
struct ProvaPrimaStazione {
    static func main() throws {
        var errori = 0
        func controlla(_ ok: Bool, _ cosa: String) {
            print(ok ? "ok  " : "NO  ", cosa)
            if !ok { errori += 1 }
        }
        for file in CommandLine.arguments.dropFirst() {
            let testo = try String(contentsOfFile: file, encoding: .utf8)
            let riga = /RadioStation\(id: (\d+), name: "[^"]*", country: "([^"]*)".*?genre: "[^"]*"(?:, isPro: (true|false))?\)/
            let catalogo = testo.matches(of: riga).map { m in
                (id: Int(m.1)!, country: String(m.2), pro: m.3.map { $0 == "true" } ?? (Int(m.1)! > 30))
            }
            let libere = catalogo.filter { !$0.pro }.map { (id: $0.id, country: $0.country) }
            let elenco = testo[testo.range(of: "regionToCountry: [String: String] = [")!.upperBound...].prefix { $0 != "]" }
            let paesi = Dictionary(uniqueKeysWithValues: elenco.matches(of: /"([A-Z]{2})": "([^"]+)"/).map { (String($0.1), String($0.2)) })
            func prime(_ regione: String) -> [Int] { FirstStation.candidates(country: paesi[regione] ?? "", free: libere) }
            print(file, catalogo.count, "stazioni,", libere.count, "gratuite")

            controlla(prime("IT").first == 1, "Italia: RTL 102.5")
            controlla(prime("DE").first == 20, "Germania: Antenne Bayern")
            for r in ["AQ", "ZZ"] {
                controlla(prime(r) == FirstStation.anywhere, "\(r): musica senza confini, non una radio italiana")
            }
            let paeseDi = Dictionary(uniqueKeysWithValues: Dictionary(grouping: catalogo, by: \.id).map { ($0.key, $0.value[0].country) })
            let senzaRadioSua = paesi.filter { $0.value != "" && paeseDi[prime($0.key)[0]] != $0.value }.map(\.value)
            controlla(senzaRadioSua.isEmpty, "la prima radio e' sempre del Paese di chi ascolta \(senzaRadioSua.sorted())")
            controlla(prime("BR").contains(226), "Brasile: anche il samba")
            controlla(prime("MX").prefix(2) == [348, 349], "Messico: La Mejor e Alfa")
            let gratis = Set(libere.map(\.id))
            controlla(paesi.keys.allSatisfy { r in let p = prime(r); return p.count >= 3 && Set(p).count == p.count && p.allSatisfy(gratis.contains) },
                      "\(paesi.count) Paesi: almeno tre radio ciascuno, tutte gratuite, nessuna doppia")
            let orfani = Set(catalogo.map(\.country)).subtracting(paesi.values).subtracting(["Internet"])
            controlla(orfani.isEmpty, "ogni Paese del catalogo ha il suo codice \(orfani.sorted())")
        }
        exit(errori == 0 ? 0 : 1)
    }
}
