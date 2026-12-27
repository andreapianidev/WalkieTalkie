package com.immaginet.talky.ui

import android.content.Context
import android.os.Build
import android.provider.Settings
import android.view.SoundEffectConstants
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.net.CrossPlatformPeer
import com.immaginet.talky.protocol.TalkyProtocol
import com.immaginet.talky.ui.theme.LocalPalette

/** Le bande del walkie, nell'ordine del selettore di iOS. */
enum class WalkieBand(val id: String, @param:StringRes val label: Int, @param:DrawableRes val icon: Int) {
    LOCAL("local", R.string.ios_live_band_local, R.drawable.ic_ui_people),
    HF("hf", R.string.ui_band_hf, R.drawable.ic_ui_antenna),
    CB("cb", R.string.ui_band_cb, R.drawable.ic_ui_radio),
    POC("poc", R.string.ui_band_poc, R.drawable.ic_ui_poc)
}

/** I canali del walkie locale, nell'ordine in cui li scorrono i tasti. */
val WalkieChannels = listOf(TalkyProtocol.DEFAULT_CHANNEL) + (1..8).map { "ch$it" }

/** Il canale accanto, in tondo. Da un canale privato si torna ai pubblici. */
fun neighbourChannel(current: String, delta: Int): String {
    val index = WalkieChannels.indexOf(current)
    return if (index < 0) WalkieChannels.first() else WalkieChannels[(index + delta).mod(WalkieChannels.size)]
}

private val frequencies = listOf(
    "462.562", "462.587", "462.612", "462.637", "462.662", "462.687", "462.712", "467.562", "467.587"
)

data class WalkieState(
    val channel: String,
    val connected: Boolean,
    val transmitting: Boolean,
    val receiving: Boolean,
    val poweredOn: Boolean,
    val searching: Boolean,
    val status: String,
    val error: String?,
    val peers: List<CrossPlatformPeer>,
    val talker: String?,
    /** Di chi e' il messaggio che si puo' riascoltare, null se non ne e' arrivato nessuno. */
    val lastTalker: String?,
    val replaying: Boolean
)

class WalkieActions(
    val selectBand: (WalkieBand) -> Unit,
    val stepChannel: (Int) -> Unit,
    val home: () -> Unit,
    val power: () -> Unit,
    val press: () -> Unit,
    val release: () -> Unit,
    val privateChannels: () -> Unit,
    val hearAgain: () -> Unit
)

/** Le bande dal vivo, montate da chi conosce ricevitori e stanze. */
class LiveSlots(
    val status: @Composable () -> Unit,
    val head: @Composable (Room) -> Unit,
    val deck: @Composable (Room) -> Unit
)

/**
 * Il walkie: in locale l'altoparlante e il tasto per parlare, sulle bande dal vivo lo schermo del
 * ricevitore. Con [crowded] (il suggerimento della prima volta) l'altoparlante si accorcia: il tasto deve restare in vista.
 */
@Composable
fun WalkieScreen(
    header: @Composable () -> Unit,
    band: WalkieBand,
    state: WalkieState,
    actions: WalkieActions,
    live: LiveSlots,
    crowded: Boolean,
    footer: @Composable () -> Unit
) {
    val local = band == WalkieBand.LOCAL
    TalkPage(
        locked = state.transmitting,
        top = {
            header()
            if (local) LocalStatus(state) else live.status()
            BandSelector(band, state.poweredOn, actions.selectBand)
        },
        controls = { room ->
            if (local) ChannelDisplay(state, room.compact, actions.privateChannels) else live.head(room)
            WalkieKeys(local, state.poweredOn, actions)
        },
        deck = { room ->
            if (local) {
                // Sugli schermi minuscoli, o col primo passo aperto, prima di tutto si vede il tasto per parlare.
                // Il tasto per riascoltare prende il posto di tre file: se no finiva sotto la barra in fondo.
                val rows = (if (room.compact) 3 else 11) - if (state.lastTalker != null) 3 else 0
                if (!room.tiny && !crowded && rows > 0) SpeakerDots(state, rows)
                PttArea(state, room, actions)
            } else {
                Column(
                    Modifier.alpha(if (state.poweredOn) 1f else 0.4f),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(if (room.compact) 8.dp else 12.dp)
                ) { live.deck(room) }
            }
        },
        footer = footer
    )
}

/** Il nome dato al telefono nelle impostazioni, come su iPhone; la sigla del modello solo se manca. */
internal fun phoneName(context: Context): String =
    Settings.Global.getString(context.contentResolver, Settings.Global.DEVICE_NAME)?.ifBlank { null } ?: Build.MODEL

@Composable
private fun LocalStatus(state: WalkieState) {
    val tone = if (state.connected) Lamp.green else Lamp.red
    StatusPanel(
        title = "${stringResource(R.string.ios_device)}: ${phoneName(LocalContext.current)}",
        status = "${stringResource(R.string.ios_status)}: ${state.status}",
        statusColor = tone,
        detail = state.error ?: stringResource(R.string.ios_no_error),
        lamp = tone,
        detailColor = if (state.error == null) Lamp.green else Lamp.red,
        busy = stringResource(R.string.ios_scanning).takeIf { state.searching && !state.connected }
    )
}

@Composable
private fun BandSelector(selected: WalkieBand, enabled: Boolean, onSelect: (WalkieBand) -> Unit) {
    val palette = LocalPalette.current
    val view = LocalView.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        WalkieBand.entries.forEach { band ->
            val on = band == selected
            val ink = if (on) palette.instrument else palette.onInstrument
            val shape = RoundedCornerShape(9.dp)
            Row(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 40.dp)
                    .clip(shape)
                    .background(if (on) palette.lcd else palette.instrument)
                    .border(2.5.dp, palette.instrument, shape)
                    .selectable(selected = on, enabled = enabled, role = Role.Tab) {
                        view.playSoundEffect(SoundEffectConstants.CLICK)
                        onSelect(band)
                    }
                    .padding(horizontal = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(painterResource(band.icon), null, Modifier.size(14.dp), ink)
                FitText(
                    stringResource(band.label), ink, Modifier.weight(1f, fill = false), maxSize = 12, weight = FontWeight.Bold,
                    style = TextStyle(fontFamily = FontFamily.Monospace)
                )
            }
        }
    }
}

/** Il display nero con le cifre: da sinistra a destra anche in arabo, come sulle radio vere. */
@Composable
fun Display(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Box(
            modifier = modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(15.dp))
                .background(LocalPalette.current.instrument)
                .padding(horizontal = 15.dp, vertical = 8.dp)
        ) { content() }
    }
}

@Composable
private fun ChannelDisplay(state: WalkieState, compact: Boolean, onPrivate: () -> Unit) {
    val palette = LocalPalette.current
    val index = WalkieChannels.indexOf(state.channel)
    val name = when (index) {
        -1 -> stringResource(R.string.channel_private)
        0 -> stringResource(R.string.ui_channel_public)
        else -> stringResource(R.string.ui_channel_numbered, index)
    }
    Display(Modifier.height(if (compact) 80.dp else 100.dp)) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.SpaceBetween) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                DisplayName(
                    name,
                    Modifier.weight(1f).clip(RoundedCornerShape(6.dp)).clickable(role = Role.Button, onClick = onPrivate)
                )
                Text("${state.peers.size}", color = palette.onInstrument, fontSize = 12.sp)
                AntennaMark(state.connected, palette.onInstrument)
            }
            FitText(
                when {
                    !state.poweredOn -> stringResource(R.string.ios_off)
                    index >= 0 -> frequencies[index]
                    else -> stringResource(R.string.channel_private_caps)
                },
                if (state.poweredOn) palette.lcd else Lamp.red,
                Modifier.fillMaxWidth(), maxSize = if (compact) 30 else 36, weight = FontWeight.Bold,
                style = TextStyle(fontFamily = FontFamily.Monospace)
            )
            Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
                Text(stringResource(R.string.ios_en), color = palette.onInstrument, fontSize = 12.sp)
                MeterLamps(if (state.receiving) 5 else state.peers.size, spacing = 8.dp)
            }
        }
    }
}

@Composable
private fun WalkieKeys(local: Boolean, poweredOn: Boolean, actions: WalkieActions) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterHorizontally)) {
        RoundKey(
            R.drawable.ic_ui_home, stringResource(R.string.ui_home), actions.home, size = 50.dp,
            fill = if (local) Lamp.green else LocalPalette.current.instrument, tint = Color.White, enabled = poweredOn
        )
        RoundKey(
            R.drawable.ic_ui_previous, stringResource(R.string.ui_previous), { actions.stepChannel(-1) },
            size = 50.dp, enabled = poweredOn
        )
        RoundKey(
            R.drawable.ic_ui_next, stringResource(R.string.ui_next), { actions.stepChannel(1) },
            size = 50.dp, enabled = poweredOn
        )
        RoundKey(
            R.drawable.ic_ui_power, stringResource(R.string.ui_power), actions.power, size = 50.dp,
            fill = if (poweredOn) Lamp.green else Lamp.red, tint = Color.White
        )
    }
}

/** La griglia dell'altoparlante. Si accende e pulsa mentre arriva una voce. */
@Composable
private fun SpeakerDots(state: WalkieState, rows: Int) {
    val palette = LocalPalette.current
    val alpha = if (state.receiving) {
        val pulse = rememberInfiniteTransition(label = "rx")
        val value by pulse.animateFloat(
            0.25f, 1f, infiniteRepeatable(tween(450), RepeatMode.Reverse), label = "rxAlpha"
        )
        value
    } else {
        1f
    }
    val color = when {
        state.receiving -> Lamp.green
        state.transmitting -> Lamp.red
        else -> palette.instrument
    }
    Canvas(Modifier.width(280.dp).height((rows * 13).dp)) {
        val columns = 8
        for (column in 0 until columns) {
            for (row in 0 until rows) {
                drawCircle(
                    color = color,
                    radius = 2.5.dp.toPx(),
                    center = Offset((column + 0.5f) * size.width / columns, (row + 0.5f) * size.height / rows),
                    alpha = alpha
                )
            }
        }
    }
}

@Composable
private fun PttArea(state: WalkieState, room: Room, actions: WalkieActions) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        PttButton(
            size = if (room.compact) 106.dp else if (room.wide) 200.dp else 140.dp,
            transmitting = state.transmitting,
            ready = state.connected && !state.receiving,
            poweredOn = state.poweredOn,
            onPress = actions.press,
            onRelease = actions.release
        )
        Column(
            Modifier.semantics { liveRegion = LiveRegionMode.Polite },
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            if (state.connected) {
                StatusLine("${state.peers.size} ${stringResource(R.string.ios_devices_connected)}", Lamp.green, R.drawable.ic_ui_check)
            } else {
                StatusLine(stringResource(R.string.ios_no_connection), Lamp.red, R.drawable.ic_ui_warning)
            }
            when {
                state.transmitting -> StatusLine(stringResource(R.string.ios_transmission_in_progress), Lamp.red, bold = true)
                state.receiving -> StatusLine(
                    state.talker?.let { stringResource(R.string.ios_live_speaking, it) }
                        ?: stringResource(R.string.ios_reception_in_progress),
                    Lamp.blue, R.drawable.ic_ui_volume_up, bold = true
                )
                state.lastTalker == null || !state.poweredOn ->
                    StatusLine(stringResource(R.string.ios_no_transmission), Color.Gray)
            }
        }
        if (state.lastTalker != null && state.poweredOn && !state.transmitting && !state.receiving) {
            HearAgain(state.lastTalker, state.replaying, actions.hearAgain)
        }
    }
}

@Composable
private fun HearAgain(talker: String, playing: Boolean, onClick: () -> Unit) {
    val palette = LocalPalette.current
    val shape = RoundedCornerShape(50)
    Row(
        Modifier
            .widthIn(max = 340.dp)
            .heightIn(min = 40.dp)
            .clip(shape)
            .border(1.dp, palette.text.copy(alpha = 0.3f), shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 14.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(
            painterResource(if (playing) R.drawable.ic_ui_stop else R.drawable.ic_ui_replay),
            null, Modifier.size(16.dp), palette.text
        )
        Text(
            "${stringResource(R.string.ui_hear_again)} · $talker", color = palette.text, fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis
        )
    }
}
