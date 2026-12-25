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
verifica(PianiPaywall.acceso(preferito: annuale, caricati: senzaAnnuale) == sempre,
         "senza annuale si accende il per sempre, non un piano senza prezzo")
verifica(PianiPaywall.acceso(preferito: sempre, caricati: [annuale, settimanale]) == annuale,
         "senza il per sempre si accende l'annuale")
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

// Di cosa parla la pagina: ogni trigger che l'app usa davvero.
for (trigger, feature, atteso) in [
    ("onboarding", nil, PaywallFocus.onboarding), ("radio_pro_station", nil, .stations), ("station_browser", nil, .stations),
    ("live_feature_attempt", "scan", .scan), ("live_feature_attempt", "background", .background),
    ("live_feature_attempt", "freeTime", .live), ("live_feature_attempt", "", .live), ("live_feature_attempt", "room", .room),
    ("private_channel_attempt", nil, .privateChannel), ("recording_attempt", nil, .recording), ("history_locked", nil, .recording),
    ("sleep_timer", nil, .sleep), ("sleep_timer_locked", nil, .sleep), ("equalizer_locked", nil, .equalizer),
    ("second_session", nil, .everything), ("twentieth_transmission", nil, .everything), ("settings_manual", nil, .everything)
] as [(String, String?, PaywallFocus)] {
    verifica(PaywallFocus(trigger: trigger, feature: feature) == atteso, "\(trigger) \(feature ?? ""): \(atteso.rawValue)")
}
verifica(PaywallFocus.allCases.allSatisfy { Set($0.perks).count == 3 }, "tre vantaggi diversi sopra i prezzi")

// Chi possiede cosa.
typealias Acquisto = OwnedPurchases.Purchase
let oggi = Date(timeIntervalSince1970: 1_798_200_000), ieri = oggi.addingTimeInterval(-86_400), domani = oggi.addingTimeInterval(86_400)
func possiede(_ listed: [Acquisto], _ others: [Acquisto] = []) -> OwnedPurchases { OwnedPurchases(listed: listed, others: others, now: oggi) }
let annualeID = ProductID.yearly.rawValue
verifica(possiede([Acquisto(productID: annualeID, expires: ieri)]).pro, "periodo di tolleranza: nell'elenco di Apple con la scadenza passata resta Pro")
verifica(possiede([Acquisto(productID: annualeID, expires: domani)]).subscriptionID == annualeID, "abbonato in regola: Pro, con il suo piano")
verifica(!possiede([Acquisto(productID: annualeID, isRevoked: true, expires: domani)]).pro, "rimborsato: niente Pro")
verifica(possiede([], [Acquisto(productID: annualeID, expires: domani)]).pro, "appena comprato e non ancora in elenco: Pro subito")
verifica(!possiede([], [Acquisto(productID: annualeID, expires: ieri)]).pro, "scaduto e fuori dall'elenco: niente Pro")
let perSempre = possiede([], [Acquisto(productID: ProductID.lifetimeID)])
verifica(perSempre.pro && perSempre.themes && perSempre.lifetime, "a vita con elenco vuoto: Pro e temi restano")
let soloTemi = possiede([Acquisto(productID: ProductID.themesPackID)])
verifica(soloTemi.themes && !soloTemi.pro, "pacchetto temi: temi, non Pro")
verifica(possiede([]).lost(pro: true, themes: false, lifetime: false), "elenco vuoto a chi era Pro: si ricontrolla")
verifica(!possiede([]).lost(pro: false, themes: false, lifetime: false), "chi non ha mai comprato non si ricontrolla")

// La prova di dieci minuti, con un orologio finto.
let cassetto = UserDefaults(suiteName: "talky.prova.minuti")!
cassetto.removePersistentDomain(forName: "talky.prova.minuti")
var adesso = Date(timeIntervalSince1970: 1_798_200_000)
let minuti = DailyAllowance(dayKey: "g", usedKey: "u", defaults: cassetto, now: { adesso })
verifica(minuti.secondsLeft == 600, "dieci minuti al giorno")
for _ in 0..<119 { minuti.spend(5) }
verifica(minuti.secondsLeft == 5, "dopo 9:55 restano 5 secondi")
minuti.spend(5); minuti.spend(5)
verifica(minuti.secondsLeft == 0, "finiti, e mai sotto zero")
adesso += 86_400
verifica(minuti.secondsLeft == 600, "il giorno dopo si ricomincia")
cassetto.removePersistentDomain(forName: "talky.prova.minuti")

print("\(fatti - falliti) su \(fatti) prove del paywall superate")
exit(falliti == 0 ? 0 : 1)
