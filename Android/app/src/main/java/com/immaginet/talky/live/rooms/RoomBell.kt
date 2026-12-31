package com.immaginet.talky.live.rooms

import android.content.Context
import android.util.Log
import androidx.core.content.edit
import com.google.android.gms.tasks.Task
import com.google.android.gms.tasks.Tasks
import com.google.firebase.messaging.FirebaseMessaging
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow

/**
 * Il campanello di una stanza: il gettone Firebase che il custode usa per svegliare Talky quando
 * qualcuno parla e l'app non e' collegata (su iPhone lo fa Push to Talk di Apple). Il gettone
 * nasce entrando in una stanza con Pro e si cancella uscendone, cosi' il custode smette di
 * suonare anche se in quel momento la rete non c'e'.
 */
class RoomBell(context: Context) {
    private val prefs = context.applicationContext.getSharedPreferences("talky_rooms", Context.MODE_PRIVATE)
    private var forgetting: Task<Void>? = null

    /** La notifica e' per la stanza in cui si e' rimasti? */
    fun rings(bellId: String?): Boolean = bellId != null && bellId == prefs.getString(ROOM, null)

    fun hang(room: TalkyRoom, onToken: (String) -> Unit) {
        prefs.edit { putString(ROOM, room.bellId) }
        val ready = forgetting ?: Tasks.forResult(null)
        ready.continueWithTask { FirebaseMessaging.getInstance().token }
            .addOnSuccessListener(onToken)
            .addOnFailureListener {
                Log.w("TalkyBell", "nessun gettone", it)
                Faults.report(Fault.ROOM_FAILED, "bell", it)
            }
    }

    fun forget() {
        if (!prefs.contains(ROOM)) return
        prefs.edit { remove(ROOM) }
        forgetting = runCatching { FirebaseMessaging.getInstance().deleteToken() }.getOrNull()
    }

    companion object {
        private const val ROOM = "bell_room"
        private val changes = MutableSharedFlow<Unit>(extraBufferCapacity = 1)

        /** Firebase ha cambiato il gettone: il custode ha ancora quello vecchio. */
        val renewed: SharedFlow<Unit> = changes

        fun tokenChanged() {
            changes.tryEmit(Unit)
        }
    }
}
