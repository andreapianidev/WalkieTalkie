package com.immaginet.talky.service

import android.Manifest
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.pm.PackageManager
import android.os.SystemClock
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import androidx.core.content.edit
import com.immaginet.talky.R

/** Un tipo di avviso al massimo ogni due secondi, come NotificationManager.swift. */
class NotificationCooldown(private val millis: Long = 2_000) {
    private val last = mutableMapOf<String, Long>()

    fun allow(type: String, now: Long): Boolean {
        val previous = last[type]
        if (previous != null && now - previous < millis) return false
        last[type] = now
        return true
    }
}

/** L'avviso "qualcuno sta parlando" quando Talky non e' sullo schermo. */
class TalkerAlerts(private val context: Context) {
    private val cooldown = NotificationCooldown()

    fun incoming(talker: String?, openApp: PendingIntent) {
        val allowed = ContextCompat.checkSelfPermission(context, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        if (!allowed || !enabled(context)) return
        if (!cooldown.allow("incoming_transmission", SystemClock.elapsedRealtime())) return
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_shortcut_walkie)
            .setContentTitle(context.getString(R.string.ios_incoming_transmission))
            .setContentText(
                talker?.let { context.getString(R.string.ios_live_speaking, it) }
                    ?: context.getString(R.string.ios_receiving_audio_message)
            )
            .setContentIntent(openApp)
            .setAutoCancel(true)
            .setTimeoutAfter(60_000)
            .setCategory(NotificationCompat.CATEGORY_MESSAGE)
            .build()
        context.getSystemService(NotificationManager::class.java).notify(NOTIFICATION_ID, notification)
    }

    fun clear() {
        context.getSystemService(NotificationManager::class.java).cancel(NOTIFICATION_ID)
    }

    companion object {
        const val CHANNEL_ID = "talky_talker"
        private const val NOTIFICATION_ID = 1002
        private const val PREFS = "talky_service"
        private const val ENABLED = "talker_alerts"

        fun enabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(ENABLED, true)

        /** Per l'interruttore "Notifiche" delle impostazioni. */
        fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit { putBoolean(ENABLED, enabled) }
        }
    }
}
