// Talky per Mac sceglie la tabella di MacStrings con
// Bundle.preferredLocalizations(from:forPreferences:). Qui si rifa' la stessa
// scelta per ogni lingua di sistema che il Mac dichiara, e si controlla che
// arrivi alla tabella giusta e non all'inglese di ripiego.
//
// Uso: xcrun swift lingue_mac.swift "<supportate separate da virgola>" "<lingua=tabella attesa>"...

import Foundation

let argomenti = CommandLine.arguments
let supportate = argomenti[1].split(separator: ",").map(String.init)
var sbagliate = 0
for coppia in argomenti.dropFirst(2) {
    let parti = coppia.split(separator: "=").map(String.init)
    let scelta = Bundle.preferredLocalizations(from: supportate, forPreferences: [parti[0]]).first ?? "nessuna"
    let esito = scelta == parti[1] ? "ok" : "SBAGLIATA"
    if scelta != parti[1] { sbagliate += 1 }
    print("\(esito)  Mac, sistema in \(parti[0]): tabella \(scelta), attesa \(parti[1])")
}
exit(sbagliate == 0 ? 0 : 1)
