package com.immaginet.talky.service

import android.app.PendingIntent
import android.content.Intent
import android.util.Log
import androidx.core.content.ContextCompat
import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage
import com.immaginet.talky.MainActivity
import com.immaginet.talky.live.rooms.RoomBell
import com.immaginet.talky.pro.ProStore

/** Il custode delle stanze dice che qualcuno parla: Talky si ricollega e lo fa sentire. */
class RoomPushService : FirebaseMessagingService() {
    // Fuori da una stanza collegata non c'e' nessuno da avvisare: il nuovo gettone va al prossimo ingresso.
    override fun onNewToken(token: String) = RoomBell.tokenChanged()

    override fun onMessageReceived(message: RemoteMessage) {
        val speaker = message.data["speaker"] ?: return
        ContextCompat.getMainExecutor(this).execute {
            ProStore.start(applicationContext)
            if (!ProStore.isPro || !RoomBell(this).rings(message.data["room"])) return@execute
            // Android lascia partire il servizio dal background solo se la notifica e'
            // arrivata davvero ad alta priorita'; altrimenti si avvisa e basta.
            val started = message.priority == RemoteMessage.PRIORITY_HIGH && try {
                ContextCompat.startForegroundService(this, TalkyForegroundService.wakeRoomIntent(this))
                true
            } catch (refused: IllegalStateException) {
                Log.w("Talky", "avvio dalla notifica negato", refused)
                false
            }
            if (!started) TalkerAlerts(this).incoming(speaker, openApp())
        }
    }

    private fun openApp(): PendingIntent = PendingIntent.getActivity(
        this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
}
