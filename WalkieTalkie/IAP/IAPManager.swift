//creato da Andrea Piani - 22/05/26 - https://www.andreapiani.com - IAPManager.swift
//  WalkieTalkie
//
//  Created by Andrea Piani on 22/05/26.
//

import Foundation
import StoreKit
import Combine
import FirebaseAnalytics

/// Gestisce gli acquisti in-app (StoreKit 2) per Talky Pro e per il themes pack.
/// Singleton @MainActor che espone lo stato dell'abbonamento e del pack temi
/// via @Published properties.
///
/// Modello di unlock dei temi Pro-locked:
/// - Utente con subscription Talky Pro → accede a TUTTI i temi.
/// - Utente con themes pack (non-consumable one-shot) → accede a TUTTI i temi.
/// - Utente senza né l'uno né l'altro → solo temi free.
@MainActor
final class IAPManager: ObservableObject {
    static let shared = IAPManager()

    // MARK: - Published State

    @Published var products: [Product] = []
    @Published var isProUser: Bool = false {
        // I widget e il controllo della radio preferita si ricaricano solo
        // quando cambia questo, non a ogni lettura degli acquisti.
        didSet { RadioShelf.savePro(isProUser) }
    }
    @Published var activeSubscription: Product? = nil
    @Published var isLoading: Bool = false
    /// L'ultimo acquisto aspetta un'approvazione (Chiedi di acquistare, banca): si dice, senno' sembra annullato.
    @Published private(set) var awaitsApproval = false

    /// True se l'utente ha acquistato il themes pack non-consumable.
    /// Le View possono osservarlo per aggiornare l'UI dei badge "PRO" sui temi.
    @Published var hasThemesPack: Bool = false

    /// True se l'utente ha comprato Talky Pro una volta per sempre.
    ///
    /// Distinto da `isProUser` — che è vero anche per gli abbonati — perché la
    /// paywall deve poter dire "già tuo, per sempre" invece di riproporre
    /// l'acquisto, e perché a un abbonato ha senso mostrare il lifetime mentre
    /// a chi l'ha già comprato no.
    @Published var hasLifetime: Bool = false

    // MARK: - Private

    private let logger = Logger.shared
    private var transactionListenerTask: Task<Void, Never>? = nil

    /// Bridge fast-boot per `isProUser`: altre feature leggono questa chiave
    /// per evitare di attendere updateEntitlements() all'avvio.
    private static let fastBootKey = "fastboot_isProUser"

    /// Bridge fast-boot per il themes pack. ThemeManager legge questa chiave
    /// per validare l'accesso senza importare IAPManager.
    private static let fastBootThemesPackKey = "fastboot_hasThemesPack"

    /// Bridge fast-boot per l'acquisto a vita.
    private static let fastBootLifetimeKey = "fastboot_hasLifetime"

    #if DEBUG
    private var debugSimulatedProOverride: Bool? = nil
    #endif

    // MARK: - Lifecycle

    private init() {
        self.isProUser = UserDefaults.standard.bool(forKey: Self.fastBootKey)
        self.hasThemesPack = UserDefaults.standard.bool(forKey: Self.fastBootThemesPackKey)
        self.hasLifetime = UserDefaults.standard.bool(forKey: Self.fastBootLifetimeKey)

        self.transactionListenerTask = Task { [weak self] in
            await self?.listenForTransactions()
        }

        logger.logInfo("IAPManager inizializzato (fast-boot isProUser=\(isProUser), hasThemesPack=\(hasThemesPack))")
    }

    deinit {
        transactionListenerTask?.cancel()
    }

    // MARK: - Bootstrap

    func bootstrap() async {
        self.isProUser = UserDefaults.standard.bool(forKey: Self.fastBootKey)
        self.hasThemesPack = UserDefaults.standard.bool(forKey: Self.fastBootThemesPackKey)

        // Prima gli acquisti, che stanno anche sul telefono: con la rete lenta i
        // prezzi possono metterci molto e chi ha pagato resterebbe senza Pro.
        await updateEntitlements()
        do {
            try await loadProducts()
        } catch {
            logger.logError(error, context: "IAPManager.bootstrap loadProducts")
        }
        // Il piano attivo si legge dal catalogo, che adesso c'e'.
        if isProUser { await updateEntitlements() }
    }

    // MARK: - Products

    func loadProducts() async throws {
        isLoading = true
        defer { isLoading = false }

        let requested = ProductID.allIDs
        let storeProducts = try await Product.products(for: requested)
        self.products = storeProducts.sorted { lhs, rhs in
            return lhs.price < rhs.price
        }
        logger.logInfo("IAPManager: caricati \(self.products.count)/\(requested.count) prodotti")

        if self.products.count < requested.count {
            let returnedIDs = Set(storeProducts.map(\.id))
            let missing = requested.filter { !returnedIDs.contains($0) }
            logger.logWarning("""
            IAPManager: \(missing.count) prodotti mancanti dallo Store. Verifica:
              1. Gli ID corrispondono ESATTAMENTE a quelli in App Store Connect (case-sensitive)
              2. I prodotti sono "Pronto per la revisione" o approvati (non "Metadati mancanti")
              3. L'app è firmata con lo stesso bundle ID del record ASC (com.immaginet.talky)
              4. Per testing locale: collega WalkieTalkie/IAP/Talky.storekit allo scheme
                 (Edit Scheme → Run → Options → StoreKit Configuration)
            Mancanti: \(missing.joined(separator: ", "))
            """)
        }
    }

    /// Chiede allo Store i prodotti che mancano, fino a tre volte, e unisce le
    /// risposte a quelli gia' arrivati. Lo Store a volte risponde con una parte
    /// del catalogo: prima la si ricaricava solo a lista vuota, quindi una
    /// risposta parziale restava per tutta la sessione e il piano mancante non
    /// si poteva comprare.
    func loadMissingProducts() async {
        for tentativo in 0..<3 {
            let presenti = Set(products.map(\.id))
            let mancanti = ProductID.allIDs.filter { !presenti.contains($0) }
            guard !mancanti.isEmpty else { return }
            if tentativo > 0 { try? await Task.sleep(nanoseconds: 1_500_000_000) }
            do {
                let arrivati = try await Product.products(for: mancanti)
                let nuovi = arrivati.filter { !Set(products.map(\.id)).contains($0.id) }
                guard !nuovi.isEmpty else { continue }
                products = (products + nuovi).sorted { $0.price < $1.price }
                logger.logInfo("IAPManager: aggiunti \(nuovi.count) prodotti mancanti al tentativo \(tentativo + 1)")
            } catch {
                logger.logError(error, context: "IAPManager.loadMissingProducts")
            }
        }
        let missing = ProductID.allIDs.count - products.count
        if missing > 0 { Faults.shared.report(.storeEmpty, "\(missing) missing") }
    }

    // MARK: - Purchase

    /// Avvia l'acquisto di una subscription. Ritorna `true` se l'acquisto
    /// si conclude con successo (verificato), `false` se cancellato o pending.
    func purchase(_ product: Product) async throws -> Bool {
        Analytics.logEvent("purchase_initiated", parameters: [
            "product_id": product.id
        ])
        logger.logInfo("IAPManager: purchase_initiated \(product.id)")

        awaitsApproval = false
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await record(transaction)

                    // Firebase does not see StoreKit 2 purchases by itself: without
                    // this its revenue only counts renewals.
                    Analytics.logTransaction(transaction)
                    Analytics.logEvent("purchase_completed", parameters: [
                        "product_id": product.id,
                        "revenue": NSDecimalNumber(decimal: product.price).doubleValue
                    ])
                    logger.logInfo("IAPManager: purchase_completed \(product.id)")
                    return true

                case .unverified(_, let error):
                    // L'evento lo registra il catch qui sotto, una volta sola.
                    logger.logError(error, context: "IAPManager: unverified transaction")
                    throw error
                }

            case .userCancelled:
                Analytics.logEvent("purchase_cancelled", parameters: ["product_id": product.id])
                logger.logInfo("IAPManager: utente ha annullato l'acquisto \(product.id)")
                return false

            case .pending:
                awaitsApproval = true
                Analytics.logEvent("purchase_pending", parameters: ["product_id": product.id])
                logger.logInfo("IAPManager: purchase pending per \(product.id)")
                return false

            @unknown default:
                logger.logWarning("IAPManager: purchase result sconosciuto per \(product.id)")
                return false
            }
        } catch {
            Analytics.logEvent("purchase_failed", parameters: [
                "product_id": product.id,
                "error": error.localizedDescription
            ])
            logger.logError(error, context: "IAPManager.purchase")
            Faults.shared.report(.purchaseFailed, product.id, error)
            throw error
        }
    }

    /// Avvia l'acquisto del themes pack (non-consumable one-shot).
    /// Stesso flusso di `purchase(_:)` ma logga eventi Firebase dedicati
    /// (`themes_pack_*`) e su successo flagga `hasThemesPack = true`.
    ///
    /// - Returns: `true` se acquisto verificato; `false` se cancellato/pending.
    /// - Throws: errore se il prodotto non è disponibile o non verificato.
    func purchaseThemesPack() async throws -> Bool {
        guard let product = products.first(where: { $0.id == ProductID.themesPackID }) else {
            let error = NSError(
                domain: "IAPManager",
                code: -1,
                userInfo: [NSLocalizedDescriptionKey: "Themes pack product not loaded"]
            )
            Analytics.logEvent("themes_pack_purchase_failed", parameters: [
                "error": "product_not_loaded"
            ])
            logger.logError(error, context: "IAPManager.purchaseThemesPack: product not loaded")
            throw error
        }

        Analytics.logEvent("themes_pack_purchase_initiated", parameters: [
            "product_id": product.id
        ])
        logger.logInfo("IAPManager: themes_pack_purchase_initiated")

        awaitsApproval = false
        isLoading = true
        defer { isLoading = false }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await record(transaction)

                    // Firebase does not see StoreKit 2 purchases by itself: without
                    // this its revenue only counts renewals.
                    Analytics.logTransaction(transaction)
                    Analytics.logEvent("themes_pack_purchase_completed", parameters: [
                        "product_id": product.id,
                        "revenue": NSDecimalNumber(decimal: product.price).doubleValue
                    ])
                    logger.logInfo("IAPManager: themes_pack_purchase_completed")
                    return true

                case .unverified(_, let error):
                    logger.logError(error, context: "IAPManager.purchaseThemesPack: unverified")
                    throw error
                }

            case .userCancelled:
                Analytics.logEvent("themes_pack_purchase_cancelled", parameters: ["product_id": product.id])
                logger.logInfo("IAPManager: utente ha annullato l'acquisto themes pack")
                return false

            case .pending:
                awaitsApproval = true
                Analytics.logEvent("themes_pack_purchase_pending", parameters: ["product_id": product.id])
                logger.logInfo("IAPManager: themes pack purchase pending")
                return false

            @unknown default:
                logger.logWarning("IAPManager: themes pack purchase result sconosciuto")
                return false
            }
        } catch {
            Analytics.logEvent("themes_pack_purchase_failed", parameters: [
                "error": error.localizedDescription
            ])
            logger.logError(error, context: "IAPManager.purchaseThemesPack")
            Faults.shared.report(.purchaseFailed, product.id, error)
            throw error
        }
    }

    // MARK: - Restore

    func restorePurchases() async throws {
        isLoading = true
        defer { isLoading = false }

        try await AppStore.sync()
        await updateEntitlements()

        if let active = activeSubscription {
            Analytics.logEvent("subscription_restored", parameters: [
                "product_id": active.id
            ])
            logger.logInfo("IAPManager: subscription_restored \(active.id)")
        } else {
            logger.logInfo("IAPManager: restorePurchases completato (nessun abbonamento attivo)")
        }

        if hasThemesPack {
            Analytics.logEvent("themes_pack_restored", parameters: [:])
            logger.logInfo("IAPManager: themes pack ripristinato")
        }
    }

    // MARK: - Entitlements

    /// Comprati adesso e non ancora nell'elenco di Apple, che dopo un acquisto puo' restare vuoto
    /// qualche secondo: senza, chi ha appena pagato si ritrova la versione gratuita.
    private var justBought: [String: Transaction] = [:]

    /// Un acquisto verificato, da qualunque scheda arrivi: vale da subito.
    func record(_ transaction: Transaction) async {
        justBought[transaction.productID] = transaction
        await transaction.finish()
        await updateEntitlements()
    }

    /// Itera le entitlement correnti, salta le non verificate, e aggiorna
    /// sia lo stato subscription sia il flag `hasThemesPack`. Persiste i bridge.
    func updateEntitlements() async {
        var listed: [OwnedPurchases.Purchase] = []
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            listed.append(OwnedPurchases.Purchase(transaction))
            justBought[transaction.productID] = nil
        }
        var owned = OwnedPurchases(listed: listed, others: justBought.values.map(OwnedPurchases.Purchase.init))
        if owned.lost(pro: isProUser, themes: hasThemesPack, lifetime: hasLifetime) {
            var latest: [OwnedPurchases.Purchase] = []
            for id in ProductID.allIDs {
                if case .verified(let transaction)? = await Transaction.latest(for: id) { latest.append(OwnedPurchases.Purchase(transaction)) }
            }
            owned = OwnedPurchases(listed: listed, others: justBought.values.map(OwnedPurchases.Purchase.init) + latest)
        }
        #if DEBUG
        var isPro = owned.pro
        #else
        let isPro = owned.pro
        #endif
        let packOwned = owned.themes
        let lifetimeOwned = owned.lifetime
        let foundActiveProduct = products.first { $0.id == owned.subscriptionID }

        #if DEBUG
        // La scelta Free/Pro dell'avvio vale gia' qui: assegnare prima il
        // valore vero e poi quello simulato farebbe ricaricare i widget due volte.
        if let override = debugSimulatedProOverride { isPro = override }
        #endif
        // Prima i valori salvati, poi i @Published: chi ascolta `$isProUser`
        // viene avvisato prima del cambio e legge il permesso da questi
        // (LivePassManager.hasLiveExtras). Nell'ordine inverso la radio ferma
        // per i minuti finiti non ripartiva subito dopo l'acquisto di Pro.
        UserDefaults.standard.set(isPro, forKey: Self.fastBootKey)
        UserDefaults.standard.set(packOwned, forKey: Self.fastBootThemesPackKey)
        UserDefaults.standard.set(lifetimeOwned, forKey: Self.fastBootLifetimeKey)

        self.isProUser = isPro
        self.activeSubscription = foundActiveProduct
        self.hasThemesPack = packOwned
        self.hasLifetime = lifetimeOwned

        logger.logInfo("IAPManager: updateEntitlements isProUser=\(isPro) product=\(foundActiveProduct?.id ?? "nil") hasThemesPack=\(packOwned) hasLifetime=\(lifetimeOwned)")

        #if DEBUG
        if let override = debugSimulatedProOverride {
            UserDefaults.standard.set(override, forKey: Self.fastBootKey)
            self.isProUser = override
            logger.logInfo("IAPManager: DEBUG override applicato in updateEntitlements → isProUser=\(override)")
        }
        #endif
    }

    /// Alias di compatibilità: mantiene l'API precedente al refactor entitlements.
    func updateSubscriptionStatus() async {
        await updateEntitlements()
    }

    #if DEBUG
    /// Vero dopo la scelta Free/Pro dell'avviso di avvio: finche' l'avviso e'
    /// su, niente fogli sopra (ContentView, foglio Novita').
    var debugTierChosen: Bool { debugSimulatedProOverride != nil }

    func applyDebugSimulatedTier(isPro: Bool) {
        debugSimulatedProOverride = isPro
        UserDefaults.standard.set(isPro, forKey: Self.fastBootKey)
        self.isProUser = isPro
        logger.logInfo("IAPManager DEBUG override: simulazione tier=\(isPro ? "PRO" : "FREE")")
    }
    #endif

    // MARK: - Transaction Listener

    private func listenForTransactions() async {
        for await result in Transaction.updates {
            guard case .verified(let transaction) = result else { continue }

            await record(transaction)

            logger.logInfo("IAPManager: transaction update ricevuto per \(transaction.productID)")
        }
    }
}

private extension OwnedPurchases.Purchase {
    init(_ transaction: Transaction) {
        self.init(productID: transaction.productID, isRevoked: transaction.revocationDate != nil, expires: transaction.expirationDate)
    }
}
