package com.immaginet.talky.pro

import android.app.Activity
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import androidx.core.content.edit
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClient.BillingResponseCode
import com.android.billingclient.api.BillingClient.ProductType
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingFlowParams.ProductDetailsParams.SubscriptionProductReplacementParams
import com.android.billingclient.api.BillingFlowParams.ProductDetailsParams.SubscriptionProductReplacementParams.ReplacementMode
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.firebase.FirebaseManager
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update

/** Cosa ha comprato chi usa l'app. [known] e' false finche' Google Play non ha risposto. */
data class Ownership(
    val isPro: Boolean = false,
    val hasThemes: Boolean = false,
    val known: Boolean = false,
    val hasLifetime: Boolean = false
)

/** Le offerte della paywall, come su iPhone. Gli ID sono quelli di Play Console. */
enum class Offer(val productId: String, val basePlanId: String? = null) {
    WEEKLY("talky_pro_weekly", "weekly"),
    YEARLY("talky_pro_annual", "annual"),
    LIFETIME("talky_pro_lifetime"),
    THEMES("talky_themes_allpack")
}

enum class ShopStatus { CONNECTING, OPEN, UNAVAILABLE }

data class ActiveSubscription(val offer: Offer, val token: String, val autoRenewing: Boolean)

/** Cosa si puo' comprare adesso e a che punto sono gli acquisti. */
data class Shop(
    val status: ShopStatus = ShopStatus.CONNECTING,
    val prices: Map<Offer, Price> = emptyMap(),
    val pending: Set<Offer> = emptySet(),
    val subscription: ActiveSubscription? = null
)

/** Esito da dire una volta a chi ha toccato un bottone. */
enum class Notice { PURCHASED, PENDING, FAILED, RESTORED, NOTHING_TO_RESTORE, RESTORE_FAILED, PLAN_CHANGE_SCHEDULED }

object ProStore {
    private const val TAG = "ProStore"
    private const val PREFS = "talky_pro"
    private const val SUBSCRIPTIONS = "subscriptions"
    private const val ONE_TIME = "one_time"

    private val owned = MutableStateFlow(Ownership())
    val ownership: StateFlow<Ownership> = owned

    private val counter = MutableStateFlow(Shop())
    val shop: StateFlow<Shop> = counter

    private val outcome = MutableStateFlow<Notice?>(null)
    val notice: StateFlow<Notice?> = outcome

    val isPro: Boolean get() = owned.value.isPro
    val hasThemes: Boolean get() = owned.value.isPro || owned.value.hasThemes

    // Le risposte di Billing non arrivano per forza sul thread principale.
    private val main by lazy { Handler(Looper.getMainLooper()) }
    private var client: BillingClient? = null
    private var appContext: Context? = null
    private var possession = Possession()
    private var connecting = false
    private val details = mutableMapOf<Offer, ProductDetails>()
    private val offerTokens = mutableMapOf<Offer, String>()

    // Con il cambio piano differito Google Play risponde OK senza un acquisto nuovo.
    private var deferredChange = false
    // Google Play non dice quale prodotto e' fallito: si ricorda l'ultimo chiesto.
    private var asked: Offer? = null
    private val acknowledging = mutableSetOf<String>()

    /** Da chiamare una volta sola all'avvio, sul thread principale; le chiamate successive non fanno niente. */
    fun start(context: Context) {
        if (client != null) return
        val app = context.applicationContext
        appContext = app
        val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        possession = Possession(
            subscriptions = prefs.getStringSet(SUBSCRIPTIONS, null).orEmpty().toSet(),
            oneTime = prefs.getStringSet(ONE_TIME, null).orEmpty().toSet()
        )
        owned.value = possession.ownership()
        PaywallGate.start(app)
        client = BillingClient.newBuilder(app)
            .setListener { result, purchases -> onPurchasesUpdated(result, purchases.orEmpty()) }
            .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            .enableAutoServiceReconnection()
            .build()
        connect()
    }

    /** A ogni ritorno in primo piano: un abbonamento scaduto o un rimborso non avvisano nessuno. */
    fun refresh() {
        val billing = client ?: return
        if (billing.isReady) {
            queryPrices()
            queryPurchases()
        } else {
            connect()
        }
    }

    /** Con la paywall aperta: riprova senza rimettere la rotella dove si legge gia' "non disponibile". */
    fun retryPrices() {
        if (client?.isReady == true) queryPrices() else connect(quietly = true)
    }

    fun buy(activity: Activity, offer: Offer) {
        val billing = client
        val product = details[offer]
        if (billing == null || product == null) {
            outcome.value = Notice.FAILED
            refresh()
            return
        }
        val line = BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(product)
        offerTokens[offer]?.let { line.setOfferToken(it) }
        val flow = BillingFlowParams.newBuilder()

        val current = counter.value.subscription
        deferredChange = false
        if (current != null && offer.basePlanId != null && current.offer != offer) {
            // Da settimanale ad annuale si paga subito e il resto della
            // settimana diventa credito; al contrario si aspetta il rinnovo,
            // come fa Apple nello stesso gruppo di abbonamenti.
            val mode = if (offer == Offer.YEARLY) ReplacementMode.CHARGE_FULL_PRICE else ReplacementMode.DEFERRED
            deferredChange = mode == ReplacementMode.DEFERRED
            flow.setSubscriptionUpdateParams(
                BillingFlowParams.SubscriptionUpdateParams.newBuilder().setOldPurchaseToken(current.token).build()
            )
            line.setSubscriptionProductReplacementParams(
                SubscriptionProductReplacementParams.newBuilder()
                    .setOldProductId(current.offer.productId)
                    .setReplacementMode(mode)
                    .build()
            )
        }

        trackPurchase("purchase_initiated", offer, mapOf("product_id" to offer.productId))
        asked = offer
        val result = billing.launchBillingFlow(activity, flow.setProductDetailsParamsList(listOf(line.build())).build())
        if (result.responseCode != BillingResponseCode.OK) onPurchasesUpdated(result, emptyList())
    }

    fun restore() {
        val billing = client ?: return
        if (!billing.isReady) {
            outcome.value = Notice.RESTORE_FAILED
            connect()
            return
        }
        queryPurchases { ok ->
            if (ok) trackRestore()
            outcome.value = when {
                !ok -> Notice.RESTORE_FAILED
                owned.value.isPro || owned.value.hasThemes -> Notice.RESTORED
                else -> Notice.NOTHING_TO_RESTORE
            }
        }
    }

    /** Su iPhone i temi hanno eventi loro: qui gli stessi, o i due imbuti non si confrontano. */
    private fun trackPurchase(event: String, offer: Offer?, params: Map<String, Any>) =
        FirebaseManager.trackEvent(if (offer == Offer.THEMES) "themes_pack_$event" else event, params)

    private fun trackAsked(event: String) =
        trackPurchase(event, asked, mapOf("product_id" to (asked?.productId ?: "unknown")))

    private fun trackRestore() {
        if (owned.value.isPro) {
            val product = counter.value.subscription?.offer ?: Offer.LIFETIME
            FirebaseManager.trackEvent("subscription_restored", mapOf("product_id" to product.productId))
        } else if (owned.value.hasThemes) {
            FirebaseManager.trackEvent("themes_pack_restored")
        }
    }

    fun consumeNotice() {
        outcome.value = null
    }

    private fun connect(quietly: Boolean = false) {
        val billing = client ?: return
        if (connecting || billing.isReady) return
        connecting = true
        if (!quietly && counter.value.status == ShopStatus.UNAVAILABLE) counter.update { it.copy(status = ShopStatus.CONNECTING) }
        billing.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(result: BillingResult) {
                main.post {
                    connecting = false
                    if (result.responseCode == BillingResponseCode.OK) {
                        queryPrices()
                        queryPurchases()
                    } else {
                        Log.w(TAG, "Billing setup: ${result.responseCode} ${result.debugMessage}")
                        counter.update { it.copy(status = ShopStatus.UNAVAILABLE) }
                        if (isOurs(result)) Faults.report(Fault.STORE_EMPTY, "setup ${result.responseCode}")
                    }
                }
            }

            override fun onBillingServiceDisconnected() {
                main.post { connecting = false }
            }
        })
    }

    private fun queryPrices() {
        val billing = client ?: return
        // Una richiesta per tipo: Google Play rifiuta un elenco misto.
        Offer.entries.groupBy { if (it.basePlanId != null) ProductType.SUBS else ProductType.INAPP }
            .forEach { (type, offers) ->
                val products = offers.map {
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(it.productId)
                        .setProductType(type)
                        .build()
                }
                val params = QueryProductDetailsParams.newBuilder().setProductList(products).build()
                billing.queryProductDetailsAsync(params) { result, response ->
                    val found = if (result.responseCode == BillingResponseCode.OK) response.productDetailsList else emptyList()
                    if (found.size < offers.size && isOurs(result)) {
                        Faults.report(Fault.STORE_EMPTY, "$type ${offers.size - found.size} missing, code ${result.responseCode}")
                    }
                    main.post { stock(type, offers, found) }
                }
            }
    }

    private fun stock(type: String, offers: List<Offer>, found: List<ProductDetails>) {
        val prices = mutableMapOf<Offer, Price>()
        for (product in found) {
            val offer = offers.firstOrNull { it.productId == product.productId } ?: continue
            val price = priceOf(offer, product) ?: continue
            details[offer] = product
            prices[offer] = price
        }
        counter.update { shop ->
            val all = shop.prices + prices
            // Play c'e' ma non conosce nessun prodotto: e' una copia non venduta
            // da Google Play, oppure manca la rete.
            val status = when {
                all.isNotEmpty() -> ShopStatus.OPEN
                type == ProductType.INAPP -> ShopStatus.UNAVAILABLE
                else -> shop.status
            }
            shop.copy(status = status, prices = all)
        }
    }

    private fun priceOf(offer: Offer, product: ProductDetails): Price? {
        val basePlan = offer.basePlanId
        if (basePlan == null) {
            val once = product.oneTimePurchaseOfferDetails ?: return null
            once.offerToken?.let { offerTokens[offer] = it }
            return Price(once.formattedPrice, once.priceAmountMicros, once.priceCurrencyCode)
        }
        val plans = product.subscriptionOfferDetails.orEmpty().map { detail ->
            PlanOffer(
                basePlanId = detail.basePlanId,
                offerId = detail.offerId,
                token = detail.offerToken,
                phases = detail.pricingPhases.pricingPhaseList.map {
                    Phase(it.formattedPrice, it.priceAmountMicros, it.priceCurrencyCode, it.billingPeriod, it.billingCycleCount)
                }
            )
        }
        val chosen = chooseOffer(plans, basePlan) ?: return null
        offerTokens[offer] = chosen.token
        return chosen.price()
    }

    private fun queryPurchases(onDone: ((Boolean) -> Unit)? = null) {
        val billing = client ?: return
        var waiting = ProductKind.entries.size
        var allOk = true
        for (kind in ProductKind.entries) {
            val type = if (kind == ProductKind.SUBSCRIPTION) ProductType.SUBS else ProductType.INAPP
            val params = QueryPurchasesParams.newBuilder().setProductType(type).build()
            billing.queryPurchasesAsync(params) { result, purchases ->
                main.post {
                    if (result.responseCode == BillingResponseCode.OK) {
                        record(possession.answer(kind, purchases.map(::receipt)))
                        notePurchases(kind, purchases)
                        purchases.forEach(::acknowledge)
                    } else {
                        allOk = false
                    }
                    if (--waiting == 0) onDone?.invoke(allOk)
                }
            }
        }
    }

    private fun onPurchasesUpdated(result: BillingResult, purchases: List<Purchase>) {
        when (result.responseCode) {
            BillingResponseCode.OK -> {
                record(possession.add(purchases.map(::receipt)))
                purchases.forEach(::acknowledge)
                val paid = purchases.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED }
                outcome.value = when {
                    deferredChange -> Notice.PLAN_CHANGE_SCHEDULED
                    paid.isNotEmpty() -> Notice.PURCHASED
                    purchases.isNotEmpty() -> Notice.PENDING
                    else -> null
                }
                if (paid.isEmpty() && purchases.isNotEmpty()) trackAsked("purchase_pending")
                paid.flatMap { it.productIds }.forEach { id ->
                    trackPurchase("purchase_completed", Offer.entries.find { it.productId == id }, mapOf("product_id" to id))
                }
                queryPurchases()
            }
            BillingResponseCode.USER_CANCELED -> trackAsked("purchase_cancelled")
            BillingResponseCode.ITEM_ALREADY_OWNED -> {
                trackAsked("purchase_already_owned")
                restore()
            }
            else -> {
                Log.w(TAG, "Purchase: ${result.responseCode} ${result.debugMessage}")
                trackPurchase("purchase_failed", asked, mapOf("code" to result.responseCode.toString()))
                if (isOurs(result)) Faults.report(Fault.PURCHASE_FAILED, "code ${result.responseCode}")
                outcome.value = Notice.FAILED
            }
        }
        deferredChange = false
    }

    private fun receipt(purchase: Purchase) = Receipt(
        products = purchase.productIds,
        purchased = purchase.purchaseState == Purchase.PurchaseState.PURCHASED,
        token = purchase.purchaseToken,
        autoRenewing = purchase.renews
    )

    private val Purchase.productIds: List<String>
        get() = productsList.map { it.productId }

    // Il dato per prodotto sostituisce quello deprecato sull'acquisto, che resta
    // per le risposte in cui manca: senza, chi rinnova sembrerebbe in uscita.
    @Suppress("DEPRECATION")
    private val Purchase.renews: Boolean
        get() = productsList.firstNotNullOfOrNull { it.isAutoRenewing } ?: isAutoRenewing

    private fun notePurchases(kind: ProductKind, purchases: List<Purchase>) {
        val offers = Offer.entries.filter { (it.basePlanId != null) == (kind == ProductKind.SUBSCRIPTION) }
        val pending = offers.filterTo(mutableSetOf()) { offer ->
            purchases.any { it.purchaseState == Purchase.PurchaseState.PENDING && offer.productId in it.productIds }
        }
        counter.update { shop ->
            val subscription = if (kind == ProductKind.SUBSCRIPTION) {
                purchases.filter { it.purchaseState == Purchase.PurchaseState.PURCHASED }
                    .firstNotNullOfOrNull { purchase ->
                        offers.firstOrNull { it.productId in purchase.productIds }
                            ?.let { ActiveSubscription(it, purchase.purchaseToken, purchase.renews) }
                    }
            } else {
                shop.subscription
            }
            shop.copy(pending = shop.pending - offers.toSet() + pending, subscription = subscription)
        }
    }

    /** Falso se Google Play non risponde o su questo telefono non c'e': Talky non ci puo' fare niente. */
    private fun isOurs(result: BillingResult) = result.responseCode !in setOf(
        BillingResponseCode.SERVICE_DISCONNECTED, BillingResponseCode.SERVICE_UNAVAILABLE,
        BillingResponseCode.NETWORK_ERROR, BillingResponseCode.BILLING_UNAVAILABLE
    )

    // Senza conferma entro tre giorni Google Play rimborsa: si insiste per un
    // minuto, poi si riprova alla lettura successiva degli acquisti.
    private fun acknowledge(purchase: Purchase) {
        if (purchase.purchaseState != Purchase.PurchaseState.PURCHASED || purchase.isAcknowledged) return
        if (acknowledging.add(purchase.purchaseToken)) acknowledge(purchase.purchaseToken, listOf(2L, 10L, 60L))
    }

    private fun acknowledge(token: String, waits: List<Long>) {
        val params = AcknowledgePurchaseParams.newBuilder().setPurchaseToken(token).build()
        client?.acknowledgePurchase(params) { result ->
            main.post {
                val wait = waits.firstOrNull()
                if (result.responseCode == BillingResponseCode.OK) {
                    acknowledging.remove(token)
                } else if (wait != null) {
                    main.postDelayed({ acknowledge(token, waits.drop(1)) }, wait * 1_000)
                } else {
                    acknowledging.remove(token)
                    Log.w(TAG, "Acknowledge: ${result.responseCode} ${result.debugMessage}")
                    Faults.report(Fault.PURCHASE_FAILED, "acknowledge ${result.responseCode}")
                }
            }
        }
    }

    private fun record(updated: Possession) {
        possession = updated
        appContext?.getSharedPreferences(PREFS, Context.MODE_PRIVATE)?.edit {
            putStringSet(SUBSCRIPTIONS, updated.subscriptions)
            putStringSet(ONE_TIME, updated.oneTime)
        }
        owned.value = updated.ownership()
    }
}
