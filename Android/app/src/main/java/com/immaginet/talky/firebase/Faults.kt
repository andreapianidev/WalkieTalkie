package com.immaginet.talky.firebase

import android.content.Context
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.os.SystemClock
import android.util.Log
import com.google.firebase.crashlytics.FirebaseCrashlytics
import com.immaginet.talky.BuildConfig

/**
 * I guasti che non chiudono l'app, con gli stessi nomi dell'iPhone (`Shared/WidgetLink/Faults.swift`):
 * la radio che non parte, la voce che non parte o non si sente, il microfono muto.
 */
enum class Fault(val event: String, val needsInternet: Boolean = false) {
    RADIO_FAILED("fault_radio_failed", needsInternet = true),
    /** Nessun errore, ma dopo [Faults.PATIENCE_MS] non si sente ancora niente. */
    RADIO_SILENT("fault_radio_silent", needsInternet = true),
    /** Suonava e si e' interrotta, finiti i tentativi. */
    RADIO_STOPPED("fault_radio_stopped", needsInternet = true),
    MIC_FAILED("fault_mic_failed"),
    /** Tasto tenuto premuto, microfono aperto, nessun suono registrato. */
    MIC_SILENT("fault_mic_silent"),
    VOICE_NOT_SENT("fault_voice_not_sent"),
    /** Partita senza errori, ma l'altro telefono non ha risposto di averla ricevuta. */
    VOICE_UNCONFIRMED("fault_voice_unconfirmed"),
    VOICE_NOT_PLAYED("fault_voice_not_played"),
    /** Un telefono vicino visto e mai collegato, finiti i tentativi. */
    LINK_GAVE_UP("fault_link_gave_up"),
    /** Talky non riesce a farsi vedere o a cercare gli altri. */
    SEARCH_FAILED("fault_search_failed"),
    /** Solo Android: il sistema non lascia il servizio in primo piano, e in tasca Talky si spegne. */
    BACKGROUND_REFUSED("fault_background_refused"),
    RECORDING_FAILED("fault_recording_failed"),
    LIVE_FAILED("fault_live_failed", needsInternet = true),
    ROOM_FAILED("fault_room_failed", needsInternet = true),
    STORE_EMPTY("fault_store_empty", needsInternet = true),
    PURCHASE_FAILED("fault_purchase_failed", needsInternet = true)
}

/** Lo stesso guasto si racconta una volta ogni tanto: chi riprova dieci volte non vale dieci. */
class FaultGate {
    private val last = HashMap<String, Long>()
    private var sent = 0

    @Synchronized
    fun lets(fault: Fault, detail: String, online: Boolean, nowMs: Long): Boolean {
        // Senza rete questi falliscono per forza: non e' un guasto di Talky.
        if (fault.needsInternet && !online) return false
        val key = fault.event + detail
        if (last[key]?.let { nowMs - it < QUIET_MS } == true || sent >= PER_LAUNCH) return false
        last[key] = nowMs
        sent++
        return true
    }

    companion object {
        const val QUIET_MS = 600_000L
        const val PER_LAUNCH = 30
    }
}

/** Crashlytics raggruppa per tipo e righe di codice: il messaggio porta il guasto e il dettaglio. */
private class TalkyFault(message: String, cause: Throwable?) : Exception(message, cause)

object Faults {
    /** Quanto si lascia a una radio per farsi sentire. */
    const val PATIENCE_MS = 20_000L

    private val gate = FaultGate()
    @Volatile private var connectivity: ConnectivityManager? = null

    fun start(context: Context) {
        connectivity = context.getSystemService(ConnectivityManager::class.java)
    }

    /** [detail] dice dove, mai nomi di persone, di telefoni o di stanze. */
    fun report(fault: Fault, detail: String, cause: Throwable? = null) {
        val network = connectivity ?: return
        // Un Wi-Fi senza internet e' una rete, ma radio e negozio falliscono lo stesso.
        val online = network.getNetworkCapabilities(network.activeNetwork)
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED) == true
        if (!gate.lets(fault, detail, online, SystemClock.elapsedRealtime())) return
        Log.w("Talky", "${fault.event}: $detail", cause)
        if (BuildConfig.DEBUG) return
        FirebaseManager.trackEvent(fault.event, mapOf("detail" to detail.take(100)))
        val error = TalkyFault("${fault.event}: $detail", cause)
        // La prima riga deve essere chi ha visto il guasto, o Crashlytics li mette tutti insieme qui.
        error.stackTrace = error.stackTrace.dropWhile { it.className == Faults::class.java.name }.toTypedArray()
        FirebaseCrashlytics.getInstance().recordException(error)
    }
}
