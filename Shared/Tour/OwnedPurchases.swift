//creato da Andrea Piani - 25/12/26 - https://www.andreapiani.com - OwnedPurchases.swift
//  Talky (iOS e Mac)
//
//  Che cosa possiede chi ha comprato. Tipo puro: si prova sul Mac con
//  `scripts/prove/prova_tentativi.sh`.

import Foundation

struct OwnedPurchases: Equatable {
    /// Quello che serve di una transazione di StoreKit.
    struct Purchase {
        let productID: String
        var isRevoked = false
        var expires: Date?
    }

    private(set) var pro = false
    private(set) var themes = false
    private(set) var lifetime = false
    private(set) var subscriptionID: String?

    /// - Parameters:
    ///   - listed: l'elenco `currentEntitlements`. Decide Apple: ci lascia anche
    ///     chi e' nel periodo di tolleranza, con la scadenza gia' passata e il
    ///     pagamento in attesa. Qui la scadenza non si guarda.
    ///   - others: acquisti che l'elenco non riporta ancora. Per questi la
    ///     scadenza e' l'unica cosa che dice se valgono.
    init(listed: [Purchase], others: [Purchase] = [], now: Date = Date()) {
        for purchase in listed where !purchase.isRevoked { add(purchase.productID) }
        for purchase in others where !purchase.isRevoked && (purchase.expires ?? .distantFuture) > now { add(purchase.productID) }
    }

    private mutating func add(_ id: String) {
        if ProductID.subscriptionIDs.contains(id) {
            pro = true
            subscriptionID = id
        } else if ProductID.isLifetime(id) {
            // Chi paga una volta sola non deve trovare un secondo paywall per i temi.
            (pro, themes, lifetime) = (true, true, true)
        } else if ProductID.isThemesPack(id) {
            themes = true
        }
    }

    /// Vero se rispetto a prima manca qualcosa: prima di toglierlo si chiede a
    /// StoreKit l'ultima transazione di ogni prodotto, perche' un elenco vuoto
    /// puo' essere un errore.
    func lost(pro hadPro: Bool, themes hadThemes: Bool, lifetime hadLifetime: Bool) -> Bool {
        (hadPro && !pro) || (hadThemes && !themes) || (hadLifetime && !lifetime)
    }
}
