package com.immaginet.talky.widget

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.actionStartService
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import com.immaginet.talky.R
import com.immaginet.talky.radio.RadioStation
import com.immaginet.talky.service.TalkyForegroundService

/** Cosa fa il tasto di una stazione: play, stop su quella in onda, lucchetto senza Pro. */
private data class RadioKey(val symbol: String, val description: Int, val action: Action)

private fun radioKey(context: Context, station: RadioStation, playing: Boolean, locked: Boolean) = when {
    playing -> RadioKey(
        "■", R.string.wid_w_intent_stop,
        actionStartService(TalkyForegroundService.stopRadioIntent(context), isForegroundService = true)
    )
    locked -> RadioKey("\uD83D\uDD12", R.string.talky_pro, openLink(context, TalkyLink.PAYWALL))
    else -> RadioKey(
        "▶", R.string.wid_w_intent_play,
        actionStartService(TalkyForegroundService.playIntent(context, station.id), isForegroundService = true)
    )
}

@Composable
private fun KeyButton(key: RadioKey, size: Int) {
    val description = LocalContext.current.getString(key.description)
    Box(
        GlanceModifier.size(size.dp).cornerRadius((size / 2).dp).background(Amber)
            .clickable(key.action).semantics { contentDescription = description },
        contentAlignment = Alignment.Center
    ) { Label(key.symbol, color = Dial, size = size / 3, bold = true) }
}

/** "Le mie radio": una stazione gratis, quattro o otto con Talky Pro. */
class PresetsWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(
        setOf(DpSize(120.dp, 110.dp), DpSize(250.dp, 110.dp), DpSize(250.dp, 250.dp))
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by TalkyWidgets.revision.collectAsState()
            val shelf = remember(revision) { RadioShelf.read(context) }
            val hasPro = remember(revision) { TalkyWidgets.hasPro(context) }
            Presets(shelf, hasPro)
        }
    }
}

@Composable
private fun Presets(shelf: RadioShelf.Snapshot, hasPro: Boolean) {
    val context = LocalContext.current
    val size = LocalSize.current
    val presets = shelf.presets
    val title = context.getString(
        if (shelf.showsRecents) R.string.wid_w_presets_recents else R.string.wid_w_presets_title
    )
    val wide = size.width >= 250.dp
    if (wide && !hasPro && presets.isNotEmpty()) {
        ProLock(context.getString(R.string.wid_w_presets_name))
        return
    }
    WidgetFrame(openLink(context, TalkyLink.RADIO)) {
        Label(title, color = Amber, size = 10, bold = true, mono = true)
        val now = System.currentTimeMillis()
        val playingId = shelf.last?.id?.takeIf { shelf.playing }
        if (presets.isEmpty()) {
            Spacer(GlanceModifier.defaultWeight())
            Label(context.getString(R.string.wid_w_presets_empty), size = 11, lines = 4)
            Spacer(GlanceModifier.defaultWeight())
        } else if (!wide) {
            // Gratis: la prima preferita che si puo' ascoltare.
            val station = presets.firstOrNull { !shelf.locked(it, hasPro, now) } ?: presets.first()
            Spacer(GlanceModifier.defaultWeight())
            Label(station.name, size = 16, bold = true, lines = 2)
            Label(station.displayLabel, color = Amber, size = 10, mono = true)
            Spacer(GlanceModifier.defaultWeight())
            KeyButton(
                radioKey(context, station, playingId == station.id, shelf.locked(station, hasPro, now)), 40
            )
        } else {
            val cards = presets.take(if (size.height >= 250.dp) 8 else 4)
            cards.chunked(2).forEach { pair ->
                Row(GlanceModifier.fillMaxWidth().padding(top = 6.dp)) {
                    pair.forEachIndexed { column, station ->
                        if (column > 0) Spacer(GlanceModifier.width(6.dp))
                        Row(
                            GlanceModifier.defaultWeight().cornerRadius(10.dp).background(Raised).padding(6.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(GlanceModifier.defaultWeight()) {
                                Label(station.name, size = 12, bold = true)
                                Label(station.displayLabel, color = Amber, size = 9, mono = true)
                            }
                            KeyButton(radioKey(context, station, playingId == station.id, false), 30)
                        }
                    }
                    if (pair.size == 1) {
                        Spacer(GlanceModifier.width(6.dp))
                        Spacer(GlanceModifier.defaultWeight())
                    }
                }
            }
        }
    }
}

/** "In onda adesso": la stazione che suona, o l'ultima ascoltata. */
class OnAirWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(DpSize(120.dp, 110.dp), DpSize(250.dp, 110.dp)))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by TalkyWidgets.revision.collectAsState()
            val shelf = remember(revision) { RadioShelf.read(context) }
            val hasPro = remember(revision) { TalkyWidgets.hasPro(context) }
            OnAir(shelf, hasPro)
        }
    }
}

@Composable
private fun OnAir(shelf: RadioShelf.Snapshot, hasPro: Boolean) {
    val context = LocalContext.current
    val station = shelf.last
    val locked = station != null && !shelf.playing && shelf.locked(station, hasPro, System.currentTimeMillis())
    WidgetFrame(openLink(context, if (locked) TalkyLink.PAYWALL else TalkyLink.RADIO)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Dot(if (shelf.playing) outlookColor(com.immaginet.talky.propagation.BandOutlook.OPEN) else Faded)
            Spacer(GlanceModifier.width(5.dp))
            Label(
                context.getString(if (shelf.playing) R.string.wid_w_onair_live else R.string.wid_w_onair_off),
                color = Amber, size = 10, bold = true, mono = true
            )
        }
        Spacer(GlanceModifier.defaultWeight())
        if (station == null) {
            Label(context.getString(R.string.wid_w_onair_never), size = 11, lines = 4)
            Spacer(GlanceModifier.defaultWeight())
        } else {
            Label(station.name, size = 16, bold = true, lines = 2)
            Label(station.displayLabel, color = Amber, size = 10, mono = true)
            if (!shelf.playing) Label(context.getString(R.string.wid_w_onair_last), color = Faded, size = 10)
            Spacer(GlanceModifier.defaultWeight())
            KeyButton(radioKey(context, station, shelf.playing, locked), 40)
        }
    }
}

class PresetsWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = PresetsWidget()
}

class OnAirWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = OnAirWidget()
}
