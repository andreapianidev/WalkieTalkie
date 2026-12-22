package com.immaginet.talky.ads

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.immaginet.talky.pro.ProStore
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Tre ore per un video: un giorno intero valeva quasi quanto il Pro. */
const val PASS_DURATION_MS = 3L * 3600 * 1000

/** La nuova scadenza parte da adesso e non si somma: due video di fila non accumulano ore. */
fun grantPass(passes: Map<Int, Long>, stationId: Int, nowMs: Long): Map<Int, Long> =
    passes.filterValues { it > nowMs } + (stationId to nowMs + PASS_DURATION_MS)

/**
 * I pass guadagnati guardando un video: una stazione Pro (StationPassManager su
 * iPhone) oppure SCAN e ascolto a schermo spento (LivePassManager).
 */
object Passes {
    private const val PREFS = "talky_ads"
    private const val STATIONS = "station_passes"
    private const val LIVE_UNTIL = "live_pass_until"
    private const val REMOVE_ADS_UNTIL = "remove_ads_until"

    private var prefs: SharedPreferences? = null

    private val stationExpiry = MutableStateFlow<Map<Int, Long>>(emptyMap())

    /** Id della stazione e scadenza in epoch. */
    val stations: StateFlow<Map<Int, Long>> = stationExpiry

    private val liveExpiry = MutableStateFlow(0L)
    val liveUntil: StateFlow<Long> = liveExpiry

    private val noAdsExpiry = MutableStateFlow(0L)
    val removeAdsUntil: StateFlow<Long> = noAdsExpiry

    /** Sicura da richiamare: serve sia all'Activity sia al servizio che suona la radio. */
    fun load(context: Context) {
        if (prefs != null) return
        val stored = context.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        prefs = stored
        val now = System.currentTimeMillis()
        stationExpiry.value = stored.getStringSet(STATIONS, null).orEmpty()
            .mapNotNull { entry ->
                val id = entry.substringBefore(':').toIntOrNull()
                val until = entry.substringAfter(':').toLongOrNull()
                if (id != null && until != null && until > now) id to until else null
            }
            .toMap()
        liveExpiry.value = stored.getLong(LIVE_UNTIL, 0)
        noAdsExpiry.value = stored.getLong(REMOVE_ADS_UNTIL, 0)
    }

    fun isStationUnlocked(stationId: Int): Boolean =
        (stationExpiry.value[stationId] ?: 0) > System.currentTimeMillis()

    val isLiveActive: Boolean get() = liveExpiry.value > System.currentTimeMillis()

    /** Pro o pass attivo. */
    val hasLiveExtras: Boolean get() = ProStore.isPro || isLiveActive

    val adsRemoved: Boolean get() = noAdsExpiry.value > System.currentTimeMillis()

    internal fun grantStation(stationId: Int) {
        val updated = grantPass(stationExpiry.value, stationId, System.currentTimeMillis())
        stationExpiry.value = updated
        prefs?.edit { putStringSet(STATIONS, updated.map { "${it.key}:${it.value}" }.toSet()) }
    }

    internal fun grantLive() {
        liveExpiry.value = System.currentTimeMillis() + PASS_DURATION_MS
        prefs?.edit { putLong(LIVE_UNTIL, liveExpiry.value) }
    }

    internal fun grantNoAds() {
        noAdsExpiry.value = System.currentTimeMillis() + AdConfig.FrequencyCap.REMOVE_ADS_REWARD_MS
        prefs?.edit { putLong(REMOVE_ADS_UNTIL, noAdsExpiry.value) }
    }
}
