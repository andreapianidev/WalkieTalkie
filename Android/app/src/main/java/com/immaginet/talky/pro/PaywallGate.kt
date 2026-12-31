package com.immaginet.talky.pro

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.firebase.FirebaseManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull

/** Quello che la paywall ricorda fra un avvio e l'altro. */
data class PaywallMemory(
    val sessions: Int = 0,
    val transmissions: Int = 0,
    val fired: Set<String> = emptySet(),
    val lastShownMs: Long? = null,
    val dismissed: Int = 0,
    val shown: Int = 0
)

/** Quando la paywall puo' aprirsi, come `PaywallTriggerManager` su iPhone. */
object PaywallRules {
    const val SECOND_SESSION = "second_session"
    const val TWENTIETH_TRANSMISSION = "twentieth_transmission"
    const val MIN_INTERVAL_MS = 48L * 60 * 60 * 1000
    const val TRANSMISSION_MILESTONE = 20

    // I traguardi sono l'app che interrompe: una volta sola e distanziati. Gli
    // altri sono chi usa l'app che tocca una funzione bloccata, e un tocco che
    // non fa niente per due giorni sembra un'app rotta.
    val proactive = setOf(SECOND_SESSION, TWENTIETH_TRANSMISSION)

    fun allows(source: String, memory: PaywallMemory, isPro: Boolean, talking: Boolean, nowMs: Long, inRoom: Boolean = false): Boolean {
        if (isPro || talking) return false
        if (source !in proactive) return true
        // Entrare con un invito e' gratis: davanti alla stanza non si vende. Si riprova un'altra volta.
        if (inRoom || source in memory.fired) return false
        val last = memory.lastShownMs ?: return true
        return nowMs - last >= MIN_INTERVAL_MS
    }

    // Interrompere per vendere quello che qui non si puo' comprare (niente Play, niente rete, prezzi
    // non ancora arrivati) non serve a nessuno.
    fun canSell(source: String, shop: ShopStatus): Boolean = source !in proactive || shop == ShopStatus.OPEN

    /** La paywall e' comparsa davvero: solo adesso il traguardo si consuma. */
    fun shown(source: String, memory: PaywallMemory, nowMs: Long): PaywallMemory = memory.copy(
        fired = if (source in proactive) memory.fired + source else memory.fired,
        lastShownMs = nowMs,
        shown = memory.shown + 1
    )
}

object PaywallGate {
    private const val SHOP_WAIT_MS = 5_000L
    private const val PREFS = "talky_pro"
    private const val SESSIONS = "paywall_sessions"
    private const val TRANSMISSIONS = "paywall_transmissions"
    private const val FIRED = "paywall_fired"
    private const val LAST_SHOWN = "paywall_last_shown"
    private const val DISMISSED = "paywall_dismissed"
    private const val SHOWN = "paywall_shown_total"

    private val opened = MutableSharedFlow<String>(extraBufferCapacity = 1)
    val requests: SharedFlow<String> = opened

    private val scope by lazy { CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate) }
    private var prefs: SharedPreferences? = null
    private var asked: String? = null
    private var sessionCounted = false

    /** Vero mentre si parla o si riceve: in quel momento non si apre niente. */
    var talking = false

    /** Dentro una stanza privata, o in arrivo da un invito. */
    var inRoom = false

    var memory = PaywallMemory()
        private set

    internal fun start(context: Context) {
        val stored = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs = stored
        memory = PaywallMemory(
            sessions = stored.getInt(SESSIONS, 0),
            transmissions = stored.getInt(TRANSMISSIONS, 0),
            fired = stored.getStringSet(FIRED, null).orEmpty().toSet(),
            lastShownMs = if (stored.contains(LAST_SHOWN)) stored.getLong(LAST_SHOWN, 0) else null,
            dismissed = stored.getInt(DISMISSED, 0),
            shown = stored.getInt(SHOWN, 0)
        )
    }

    fun ask(source: String) {
        if (!PaywallRules.allows(source, memory, ProStore.isPro, talking, System.currentTimeMillis(), inRoom)) return
        if (!PaywallRules.canSell(source, ProStore.shop.value.status)) return
        asked = source
        opened.tryEmit(source)
    }

    /** Una volta per processo, a onboarding concluso. */
    fun registerSession() {
        if (sessionCounted) return
        sessionCounted = true
        remember(memory.copy(sessions = memory.sessions + 1))
        val source = PaywallRules.SECOND_SESSION
        if (memory.sessions < 2 ||
            !PaywallRules.allows(source, memory, ProStore.isPro, talking, System.currentTimeMillis())
        ) return
        // In questa sessione l'annuncio di apertura non parte: fra i due si sceglie la paywall.
        AdManager.appOpenBlocked = true
        scope.launch {
            AdManager.awaitPrivacyFlow()
            delay(1_500)
            withTimeoutOrNull(SHOP_WAIT_MS) { ProStore.shop.first { it.status != ShopStatus.CONNECTING } }
            ask(source)
        }
    }

    /** Trasmissione conclusa; conta solo se qualcuno ascoltava. */
    fun registerTransmission(connectedPeers: Int) {
        if (connectedPeers <= 0) return
        remember(memory.copy(transmissions = memory.transmissions + 1))
        if (memory.transmissions >= PaywallRules.TRANSMISSION_MILESTONE) ask(PaywallRules.TWENTIETH_TRANSMISSION)
    }

    internal fun shown(source: String) {
        // Anche quella aperta da una funzione bloccata: un traguardo due minuti dopo sarebbe insistere.
        remember(PaywallRules.shown(source, memory, System.currentTimeMillis()))
        if (source == asked) {
            asked = null
            FirebaseManager.trackEvent("paywall_triggered", mapOf("trigger" to source, "shown_total" to memory.shown))
        }
        FirebaseManager.trackEvent("paywall_shown", mapOf("trigger" to source))
    }

    internal fun dismissedWithoutPurchase(source: String, selected: Offer) {
        remember(memory.copy(dismissed = memory.dismissed + 1))
        FirebaseManager.trackEvent(
            "paywall_dismissed_no_purchase",
            mapOf("trigger" to source, "selected_product" to selected.productId)
        )
    }

    private fun remember(updated: PaywallMemory) {
        memory = updated
        prefs?.edit {
            putInt(SESSIONS, updated.sessions)
            putInt(TRANSMISSIONS, updated.transmissions)
            putStringSet(FIRED, updated.fired)
            putInt(DISMISSED, updated.dismissed)
            putInt(SHOWN, updated.shown)
            updated.lastShownMs?.let { putLong(LAST_SHOWN, it) }
        }
    }
}
