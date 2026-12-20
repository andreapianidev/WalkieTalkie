//creato da Andrea Piani - 20/12/26 - https://www.andreapiani.com - PianiPaywall.swift
//  WalkieTalkie
//
//  Quale piano del paywall si accende e quali si mostrano, a partire dai
//  prodotti che lo Store ha restituito davvero. Fuori dalla vista perche' si
//  prova sul Mac senza StoreKit (scripts/prove/paywall_prove.swift).

import Foundation

enum PianiPaywall {
    /// Ordine di ripiego quando il piano preferito non e' arrivato: l'annuale
    /// resta il primo, come nella preselezione di sempre.
    static let ordine = [ProductID.yearly.rawValue, ProductID.weekly.rawValue, ProductID.lifetimeID]

    /// Il piano preferito se lo Store l'ha restituito, altrimenti il primo
    /// arrivato. Prima restava acceso l'annuale anche senza prodotto: prezzo
    /// "…" e bottone spento, cioe' un paywall da cui non si poteva comprare.
    static func acceso(preferito: String, caricati: Set<String>) -> String {
        if caricati.contains(preferito) { return preferito }
        return ordine.first(where: caricati.contains) ?? preferito
    }

    /// Un piano si mostra se il suo prodotto c'e', finche' lo Store sta ancora
    /// rispondendo, oppure se non e' arrivato nessun piano (senza rete: meglio
    /// le tre righe in attesa che un paywall vuoto).
    static func visibile(_ id: String, caricati: Set<String>, risposto: Bool) -> Bool {
        caricati.contains(id) || !risposto || caricati.isDisjoint(with: ordine)
    }
}
