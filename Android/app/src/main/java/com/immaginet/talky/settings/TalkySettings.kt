package com.immaginet.talky.settings

import android.content.Context
import android.content.SharedPreferences
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.core.content.edit
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.ui.theme.TalkyTheme

/** Dove porta l'ultima scelta dell'onboarding, una volta sola. */
enum class StartPath(val id: String) { FRIEND("friend"), SOLO("solo") }

/** Le preferenze delle schermate. I valori osservati da Compose sono proprieta' di stato. */
class TalkySettings(context: Context) {
    private val prefs: SharedPreferences =
        context.applicationContext.getSharedPreferences("talky_schermate", Context.MODE_PRIVATE)

    var theme by mutableStateOf(TalkyTheme.of(prefs.getString("theme", null)))
        private set
    var darkMode by mutableStateOf(prefs.getBoolean("dark_mode", false))
        private set
    var haptics by mutableStateOf(prefs.getBoolean("haptics", true))
        private set
    var seenCoach by mutableStateOf(prefs.getBoolean("seen_first_run_coach", false))
        private set
    var seenModeHint by mutableStateOf(prefs.getBoolean("seen_mode_switch_hint", false))
        private set
    var adFreeUntil by mutableLongStateOf(prefs.getLong("ad_free_until", 0L))
        private set

    var radioMode: Boolean?
        get() = if (prefs.contains("radio_mode")) prefs.getBoolean("radio_mode", false) else null
        set(value) = prefs.edit { if (value == null) remove("radio_mode") else putBoolean("radio_mode", value) }

    var lastStationId: Int
        get() = prefs.getInt("last_station", -1)
        set(value) = prefs.edit { putInt("last_station", value) }

    var seenNotesVersion: String?
        get() = prefs.getString("whats_new_seen", null)
        set(value) = prefs.edit { putString("whats_new_seen", value) }

    var startPath: StartPath?
        get() = StartPath.entries.firstOrNull { it.id == prefs.getString("start_path", null) }
        set(value) = prefs.edit { putString("start_path", value?.id) }

    var notificationsAsked: Boolean
        get() = prefs.getBoolean("notifications_asked", false)
        set(value) = prefs.edit { putBoolean("notifications_asked", value) }

    fun chooseTheme(value: TalkyTheme) {
        theme = value
        prefs.edit { putString("theme", value.id) }
    }

    fun changeDarkMode(value: Boolean) {
        darkMode = value
        prefs.edit { putBoolean("dark_mode", value) }
        track("darkMode", value)
    }

    fun changeHaptics(value: Boolean) {
        haptics = value
        prefs.edit { putBoolean("haptics", value) }
        track("hapticFeedback", value)
    }

    fun dismissCoach() {
        if (seenCoach) return
        seenCoach = true
        prefs.edit { putBoolean("seen_first_run_coach", true) }
    }

    fun dismissModeHint() {
        seenModeHint = true
        prefs.edit { putBoolean("seen_mode_switch_hint", true) }
    }

    fun grantAdFreeHour(now: Long = System.currentTimeMillis()) {
        adFreeUntil = now + AD_FREE_MS
        prefs.edit { putLong("ad_free_until", adFreeUntil) }
    }

    fun reset() {
        changeDarkMode(false)
        changeHaptics(true)
    }

    private fun track(setting: String, value: Boolean) = FirebaseManager.trackEvent(
        "settings_change",
        mapOf("setting_name" to setting, "setting_value" to value.toString())
    )

    companion object {
        const val AD_FREE_MS = 60L * 60 * 1000

        /** Minuti ancora senza pubblicita', arrotondati per eccesso; zero se scaduta. */
        fun adFreeMinutes(until: Long, now: Long): Int {
            val left = until - now
            // Un orologio spostato indietro non regala piu' di un'ora.
            return if (left <= 0 || left > AD_FREE_MS) 0 else ((left + 59_999) / 60_000).toInt()
        }
    }
}
