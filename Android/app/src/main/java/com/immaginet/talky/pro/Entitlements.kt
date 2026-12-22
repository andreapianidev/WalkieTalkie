package com.immaginet.talky.pro

/** Una riga di `queryPurchases`, senza le classi di Play Billing: cosi' le regole si provano sul Mac. */
data class Receipt(
    val products: List<String>,
    val purchased: Boolean,
    val token: String,
    val autoRenewing: Boolean = false
)

enum class ProductKind { SUBSCRIPTION, ONE_TIME }

/**
 * Quello che risulta comprato. Si tiene separato per tipo perche' Google Play
 * risponde per abbonamenti e acquisti singoli con due domande distinte: una
 * risposta mancata non deve cancellare quello che si ricordava, una risposta
 * vuota invece vince sul ricordo.
 */
data class Possession(
    val subscriptions: Set<String> = emptySet(),
    val oneTime: Set<String> = emptySet(),
    val answered: Set<ProductKind> = emptySet()
) {
    /** La risposta completa di Google Play per un tipo: sostituisce il ricordo. */
    fun answer(kind: ProductKind, receipts: List<Receipt>): Possession {
        val owned = owned(receipts)
        return when (kind) {
            ProductKind.SUBSCRIPTION -> copy(subscriptions = owned, answered = answered + kind)
            ProductKind.ONE_TIME -> copy(oneTime = owned, answered = answered + kind)
        }
    }

    /** Un acquisto appena arrivato: aggiunge, senza dire niente sul resto. */
    fun add(receipts: List<Receipt>): Possession {
        val owned = owned(receipts)
        val subs = owned.filterTo(mutableSetOf()) { it == Offer.WEEKLY.productId || it == Offer.YEARLY.productId }
        return copy(subscriptions = subscriptions + subs, oneTime = oneTime + (owned - subs))
    }

    fun ownership(): Ownership {
        val lifetime = Offer.LIFETIME.productId in oneTime
        val pro = lifetime || Offer.WEEKLY.productId in subscriptions || Offer.YEARLY.productId in subscriptions
        return Ownership(
            isPro = pro,
            hasThemes = pro || Offer.THEMES.productId in oneTime,
            known = answered.size == ProductKind.entries.size,
            hasLifetime = lifetime
        )
    }

    // Un pagamento in attesa non sblocca niente.
    private fun owned(receipts: List<Receipt>): Set<String> =
        receipts.filter { it.purchased }.flatMapTo(mutableSetOf()) { it.products }
}
