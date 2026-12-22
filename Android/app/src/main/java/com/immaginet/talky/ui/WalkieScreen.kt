package com.immaginet.talky.ui

import android.os.Build
import android.view.SoundEffectConstants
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
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.net.CrossPlatformPeer
import com.immaginet.talky.protocol.TalkyProtocol
import com.immaginet.talky.ui.theme.LocalPalette

/** Le bande del walkie, nell'ordine del selettore di iOS. */
enum class WalkieBand(val id: String, @param:StringRes val label: Int) {
    LOCAL("local", R.string.ios_live_band_local),
    HF("hf", R.string.ui_band_hf),
    CB("cb", R.string.ui_band_cb),
    POC("poc", R.string.ui_band_poc)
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
    val status: String,
    val error: String?,
    val peers: List<CrossPlatformPeer>,
    val talker: String?
)

class WalkieActions(
    val selectBand: (WalkieBand) -> Unit,
    val stepChannel: (Int) -> Unit,
    val home: () -> Unit,
    val power: () -> Unit,
    val press: () -> Unit,
    val release: () -> Unit,
    val privateChannels: () -> Unit
)

/**
 * La schermata del walkie: testa di comando (modo, stato, bande, display, tasti)
 * e sotto l'altoparlante col tasto per parlare. Sopra gli 840 dp stanno affiancati.
 */
@Composable
fun WalkieScreen(
    header: @Composable () -> Unit,
    band: WalkieBand,
    state: WalkieState,
    actions: WalkieActions,
    liveBand: @Composable () -> Unit,
    footer: @Composable () -> Unit
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 840.dp
        val compact = maxHeight < 640.dp
        val viewport = maxHeight
        val head: @Composable () -> Unit = {
            Column(verticalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 12.dp)) {
                header()
                if (band == WalkieBand.LOCAL) StatusCard(state)
                BandSelector(band, state.poweredOn, actions.selectBand)
                if (band == WalkieBand.LOCAL) {
                    ChannelDisplay(state, compact, actions.privateChannels)
                    WalkieKeys(state.poweredOn, actions)
                }
            }
        }
        if (band != WalkieBand.LOCAL) {
            // Le bande dal vivo hanno elenchi e cascate loro: niente scorrimento qui attorno.
            Column(Modifier.fillMaxSize().padding(horizontal = 16.dp)) {
                head()
                Box(Modifier.weight(1f).fillMaxWidth()) { if (state.poweredOn) liveBand() }
                footer()
            }
        } else if (wide) {
            Row(
                Modifier.fillMaxSize().padding(horizontal = 24.dp),
                horizontalArrangement = Arrangement.spacedBy(32.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState(), !state.transmitting)) { head() }
                Column(
                    Modifier.weight(1f).verticalScroll(rememberScrollState(), !state.transmitting),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(32.dp)
                ) {
                    SpeakerDots(state, rows = 10)
                    PttArea(state, compact = false, actions = actions)
                    footer()
                }
            }
        } else {
            // Scorre solo se non ci sta (schermi bassi, caratteri grandi), e mai
            // mentre si parla.
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState(), enabled = !state.transmitting)
                    .heightIn(min = viewport)
                    .padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.SpaceBetween,
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                head()
                SpeakerDots(state, rows = if (compact) 3 else 7)
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    PttArea(state, compact, actions)
                    footer()
                }
            }
        }
    }
}

@Composable
private fun StatusCard(state: WalkieState) {
    val palette = LocalPalette.current
    TalkyCard(padding = 12.dp) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(
                    "${stringResource(R.string.ios_device)}: ${Build.MODEL}",
                    color = palette.text,
                    style = MaterialTheme.typography.titleSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    "${stringResource(R.string.ios_status)}: ${state.status}",
                    color = if (state.connected) palette.positive else palette.alert,
                    style = MaterialTheme.typography.bodySmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    state.error ?: stringResource(R.string.ios_no_error),
                    color = if (state.error == null) palette.positive else palette.alert,
                    style = MaterialTheme.typography.labelSmall,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Box(
                Modifier.size(12.dp).clip(CircleShape)
                    .background(if (state.connected) palette.positive else palette.alert)
            )
        }
    }
}

@Composable
private fun BandSelector(selected: WalkieBand, enabled: Boolean, onSelect: (WalkieBand) -> Unit) {
    val palette = LocalPalette.current
    val view = LocalView.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        WalkieBand.entries.forEach { band ->
            val on = band == selected
            val shape = RoundedCornerShape(10.dp)
            Box(
                modifier = Modifier
                    .weight(1f)
                    .heightIn(min = 40.dp)
                    .clip(shape)
                    .background(if (on) palette.lcd else palette.instrument)
                    .border(2.dp, palette.instrument, shape)
                    .selectable(selected = on, enabled = enabled, role = Role.Tab) {
                        view.playSoundEffect(SoundEffectConstants.CLICK)
                        onSelect(band)
                    }
                    .padding(horizontal = 4.dp),
                contentAlignment = Alignment.Center
            ) {
                FitText(stringResource(band.label), if (on) palette.instrument else palette.onInstrument)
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
    val small = MaterialTheme.typography.labelMedium
    Display {
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.fillMaxWidth()) {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(
                    "> $name",
                    modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable(role = Role.Button, onClick = onPrivate),
                    color = palette.onInstrument,
                    style = small
                )
                Text("${state.peers.size}", color = palette.onInstrument, style = small)
            }
            Text(
                text = when {
                    !state.poweredOn -> stringResource(R.string.ios_off)
                    index >= 0 -> frequencies[index]
                    else -> stringResource(R.string.channel_private_caps)
                },
                color = if (state.poweredOn) palette.lcd else palette.alert,
                fontFamily = FontFamily.Monospace,
                fontWeight = FontWeight.Bold,
                fontSize = if (compact) 30.sp else 38.sp,
                maxLines = 1
            )
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(stringResource(R.string.ios_en), color = palette.onInstrument, style = small)
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    repeat(5) { dot ->
                        val lit = dot < state.peers.size || state.receiving
                        Box(
                            Modifier.size(8.dp).clip(CircleShape)
                                .background(if (lit) palette.positive else palette.onInstrument.copy(alpha = 0.3f))
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun WalkieKeys(poweredOn: Boolean, actions: WalkieActions) {
    val palette = LocalPalette.current
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(20.dp, Alignment.CenterHorizontally)) {
            RoundKey(
                R.drawable.ic_ui_home, stringResource(R.string.ui_home), actions.home,
                fill = palette.positive, enabled = poweredOn
            )
            RoundKey(
                R.drawable.ic_ui_previous, stringResource(R.string.ui_previous), { actions.stepChannel(-1) },
                enabled = poweredOn
            )
            RoundKey(
                R.drawable.ic_ui_next, stringResource(R.string.ui_next), { actions.stepChannel(1) },
                enabled = poweredOn
            )
            RoundKey(
                R.drawable.ic_ui_power, stringResource(R.string.ui_power), actions.power,
                fill = if (poweredOn) palette.positive else palette.alert
            )
        }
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
        state.receiving -> palette.positive
        state.transmitting -> palette.alert
        else -> palette.text
    }
    Canvas(Modifier.width(260.dp).height((rows * 11).dp)) {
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
private fun PttArea(state: WalkieState, compact: Boolean, actions: WalkieActions) {
    val palette = LocalPalette.current
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
        PttButton(
            size = if (compact) 140.dp else 184.dp,
            transmitting = state.transmitting,
            ready = state.poweredOn && state.connected && !state.receiving,
            onPress = actions.press,
            onRelease = actions.release
        )
        // Chi parla. Altezza fissa: il tasto sopra non deve spostarsi.
        val line = when {
            state.receiving && state.talker != null -> stringResource(R.string.ios_live_speaking, state.talker)
            state.receiving -> stringResource(R.string.ios_reception_in_progress)
            state.transmitting -> stringResource(R.string.ios_transmission_in_progress)
            state.connected -> stringResource(R.string.ptt_hint_ready)
            else -> stringResource(R.string.ios_no_connection)
        }
        Text(
            text = line,
            modifier = Modifier
                .widthIn(max = 360.dp)
                .semantics { liveRegion = LiveRegionMode.Polite },
            color = when {
                state.receiving -> palette.positive
                state.transmitting || !state.connected -> palette.alert
                else -> palette.textSecondary
            },
            style = if (state.receiving) MaterialTheme.typography.titleMedium else MaterialTheme.typography.bodyMedium,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center,
            minLines = 2,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(4.dp))
    }
}
