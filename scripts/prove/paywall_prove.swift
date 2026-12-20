//creato da Andrea Piani - 20/12/26 - https://www.andreapiani.com - paywall_prove.swift
//  Prove di quale piano il paywall accende e quali mostra quando lo Store
//  restituisce solo una parte del catalogo (WalkieTalkie/IAP/PianiPaywall.swift),
//  compilate insieme a quel file da prova_tentativi.sh: niente StoreKit.

import Foundation

var falliti = 0
var fatti = 0

func verifica(_ condizione: Bool, _ nome: String, riga: Int = #line) {
    fatti += 1
    if condizione {
        print("ok   \(nome)")
    } else {
        falliti += 1
        print("NO   \(nome) (riga \(riga))")
    }
}

let annuale = ProductID.yearly.rawValue
let settimanale = ProductID.weekly.rawValue
let sempre = ProductID.lifetimeID
let tutti: Set<String> = [annuale, settimanale, sempre, ProductID.themesPackID]

// Catalogo completo: resta la scelta di sempre.
verifica(PianiPaywall.acceso(preferito: annuale, caricati: tutti) == annuale, "catalogo completo: annuale acceso")
verifica(PianiPaywall.acceso(preferito: sempre, caricati: tutti) == sempre, "catalogo completo: il per sempre scelto resta acceso")

// Il caso del difetto: lo Store non ha restituito l'annuale.
let senzaAnnuale: Set<String> = [settimanale, sempre]
verifica(PianiPaywall.acceso(preferito: annuale, caricati: senzaAnnuale) == settimanale,
         "senza annuale si accende il settimanale, non un piano senza prezzo")
verifica(!PianiPaywall.visibile(annuale, caricati: senzaAnnuale, risposto: true),
         "a risposta finita l'annuale mancante non si mostra")
verifica(PianiPaywall.visibile(annuale, caricati: senzaAnnuale, risposto: false),
         "mentre lo Store risponde l'annuale resta in attesa")

// Arriva solo il per sempre.
verifica(PianiPaywall.acceso(preferito: annuale, caricati: [sempre]) == sempre, "solo il per sempre: si accende quello")

// Senza rete non arriva niente: le tre righe restano, in attesa.
let niente: Set<String> = []
verifica(PianiPaywall.visibile(annuale, caricati: niente, risposto: true), "senza rete l'annuale resta visibile")
verifica(PianiPaywall.visibile(sempre, caricati: [ProductID.themesPackID], risposto: true),
         "con il solo pacchetto temi i piani restano visibili")
verifica(PianiPaywall.acceso(preferito: annuale, caricati: niente) == annuale, "senza rete resta acceso l'annuale")

print("\(fatti - falliti) su \(fatti) prove del paywall superate")
exit(falliti == 0 ? 0 : 1)
