package com.immaginet.talky.widget

import android.content.ComponentName
import android.content.Context
import android.service.quicksettings.TileService
import androidx.core.content.edit
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.updateAll
import com.immaginet.talky.pro.ProStore
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch

object TalkyWidgets {
    private const val PREFS = "talky_widget"
    private const val PRO = "is_pro"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    private val changes = MutableStateFlow(0)

    /**
     * I widget lo osservano: a sessione Glance gia' aperta, updateAll ricompone
     * senza rileggere i dati presi fuori dalla composizione.
     */
    val revision: StateFlow<Int> = changes

    fun refresh(context: Context) {
        val app = context.applicationContext
        TileService.requestListeningState(app, ComponentName(app, RadioTileService::class.java))
        scope.launch { redraw(app) }
    }

    /** Dal job periodico: si aspetta, o il processo puo' chiudersi prima del ridisegno. */
    suspend fun redraw(context: Context) {
        changes.update { it + 1 }
        listOf<GlanceAppWidget>(
            ChannelWidget(), PresetsWidget(), OnAirWidget(), PropagationWidget(), SunWidget()
        ).forEach { it.updateAll(context) }
    }

    /** Prima che Google Play risponda vale l'ultima risposta avuta. */
    fun hasPro(context: Context): Boolean {
        ProStore.start(context.applicationContext)
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val ownership = ProStore.ownership.value
        if (!ownership.known) return prefs.getBoolean(PRO, false)
        if (prefs.getBoolean(PRO, false) != ownership.isPro) prefs.edit { putBoolean(PRO, ownership.isPro) }
        return ownership.isPro
    }
}
