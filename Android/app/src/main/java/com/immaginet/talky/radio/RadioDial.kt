package com.immaginet.talky.radio

import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.AntennaMark
import com.immaginet.talky.ui.DialReading
import com.immaginet.talky.ui.DialReadings
import com.immaginet.talky.ui.Display
import com.immaginet.talky.ui.DisplayName
import com.immaginet.talky.ui.FitText
import com.immaginet.talky.ui.KeyRow
import com.immaginet.talky.ui.Lamp
import com.immaginet.talky.ui.MeterLamps
import com.immaginet.talky.ui.RoundKey
import com.immaginet.talky.ui.SoundScope
import com.immaginet.talky.ui.StatusLine
import com.immaginet.talky.ui.StatusPanel
import com.immaginet.talky.ui.TalkPage
import com.immaginet.talky.ui.theme.LocalPalette
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

/**
 * La radio del mondo. Elenco e timer li apre chi la ospita; [onPlay] passa dal servizio, che deve
 * fermare il walkie e aggiornare la notifica. [peers] e' il conto dei telefoni vicini sul display.
 */
@Composable
fun RadioDial(
    radio: RadioManager,
    peers: Int,
    header: @Composable () -> Unit,
    footer: @Composable () -> Unit,
    onBrowse: () -> Unit,
    onSleepTimer: () -> Unit,
    onNeedPro: (String) -> Unit,
    onPlay: (RadioStation) -> Unit
) {
    val status by radio.status.collectAsState()
    var volume by remember { mutableFloatStateOf(radio.volume) }
    val needPro by rememberUpdatedState(onNeedPro)
    LaunchedEffect(radio) { radio.blocked.collect { needPro("radio_pro_station") } }
    fun tune(offset: Int) {
        val next = if (offset == 1) radio.getNextStation() else radio.getPreviousStation()
        next?.let(onPlay)
    }

    TalkPage(
        top = {
            header()
            StationCard(status)
        },
        controls = { room ->
            StationDisplay(status, peers, room.compact, ::tune)
            StationKeys(radio, status, onBrowse, onSleepTimer)
            TransportKeys(radio, status, ::tune, onPlay) { change ->
                radio.volume = volume + change
                volume = radio.volume
            }
        },
        deck = { room ->
            Scope(radio, status, Modifier.height(room.scope))
            Readings(radio, status, volume)
            status.error?.let { StatusLine(stringResource(it), Lamp.red) } ?: status.trackTitle?.let {
                StatusLine(it, LocalPalette.current.text, R.drawable.ic_ui_volume_up)
            }
        },
        footer = footer
    )
}

@Composable
private fun StationCard(status: RadioManager.RadioStatus) {
    val palette = LocalPalette.current
    val none = "--"
    StatusPanel(
        title = "${stringResource(R.string.ios_station)}: ${status.station?.name ?: stringResource(R.string.ios_no_station)}",
        status = "${stringResource(R.string.ios_genre)}: ${status.station?.genre ?: none}",
        statusColor = palette.text.copy(alpha = 0.8f),
        detail = "${stringResource(R.string.ios_country)}: ${status.station?.countryName() ?: none}",
        lamp = if (status.isPlaying) Lamp.green else Lamp.red,
        busy = stringResource(R.string.ios_buffering).takeIf { status.isBuffering }
    )
}

/** Il display della stazione. Col dito di lato si passa alla vicina. */
@Composable
private fun StationDisplay(status: RadioManager.RadioStatus, peers: Int, compact: Boolean, onTune: (Int) -> Unit) {
    val palette = LocalPalette.current
    val tune by rememberUpdatedState(onTune)
    Display(
        Modifier.height(if (compact) 80.dp else 100.dp).pointerInput(Unit) {
            var dragged = 0f
            detectHorizontalDragGestures(
                onDragStart = { dragged = 0f },
                onDragEnd = { if (abs(dragged) > 30.dp.toPx()) tune(if (dragged < 0) 1 else -1) }
            ) { _, amount -> dragged += amount }
        }
    ) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.SpaceBetween) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                DisplayName(stringResource(R.string.ios_channel_1), Modifier.weight(1f))
                Text("$peers", color = palette.onInstrument, fontSize = 12.sp)
                AntennaMark(peers > 0, palette.onInstrument)
            }
            FitText(
                status.station?.displayLabel ?: "---.--", palette.lcd, Modifier.fillMaxWidth(),
                maxSize = if (compact) 28 else 36, weight = FontWeight.Bold, style = TextStyle(fontFamily = FontFamily.Monospace)
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(R.string.ios_en), Modifier.weight(1f), palette.onInstrument, fontSize = 12.sp)
                if (status.isBuffering) {
                    CircularProgressIndicator(Modifier.size(11.dp), palette.lcd, strokeWidth = 1.5.dp)
                    Text(" " + stringResource(R.string.ios_buffering), color = palette.lcd, fontSize = 11.sp, maxLines = 1)
                } else {
                    Text(status.station?.countryName().orEmpty(), color = palette.onInstrument.copy(alpha = 0.8f), fontSize = 12.sp, maxLines = 1)
                }
                Row(Modifier.weight(1f), Arrangement.End) { MeterLamps(0, spacing = 8.dp) }
            }
        }
    }
}

/** Elenco, preferita e timer. */
@Composable
private fun StationKeys(
    radio: RadioManager,
    status: RadioManager.RadioStatus,
    onBrowse: () -> Unit,
    onSleepTimer: () -> Unit
) = KeyRow {
    val palette = LocalPalette.current
    val shelf by radio.library.shelf.collectAsState()
    val sleepLeft by SleepTimer.shared.remaining.collectAsState()
    RoundKey(R.drawable.ic_radio_list, stringResource(R.string.ios_browse_stations), onBrowse, size = 44.dp)
    status.station?.let { station ->
        val favorite = station.id in shelf.favorites
        RoundKey(
            if (favorite) R.drawable.ic_radio_star else R.drawable.ic_radio_star_outline,
            stringResource(R.string.ios_favorites), { radio.library.toggleFavorite(station.id) },
            size = 44.dp, tint = if (favorite) palette.lcd else palette.onInstrument
        )
    }
    RoundKey(
        R.drawable.ic_radio_moon, stringResource(R.string.ios_sleep_timer), onSleepTimer,
        size = 44.dp, tint = if (sleepLeft != null) palette.lcd else palette.onInstrument
    )
}

/** Volume, stazioni accanto (tenendo premuto si salta di dieci) e avvio. */
@Composable
private fun TransportKeys(
    radio: RadioManager,
    status: RadioManager.RadioStatus,
    onTune: (Int) -> Unit,
    onPlay: (RadioStation) -> Unit,
    onVolume: (Float) -> Unit
) {
    val active = status.isPlaying || status.isBuffering
    Row(
        Modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(16.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically
    ) {
        RoundKey(R.drawable.ic_radio_volume_down, stringResource(R.string.radio_volume_down), { onVolume(-0.1f) }, size = 50.dp)
        RoundKey(
            R.drawable.ic_ui_previous, stringResource(R.string.radio_previous_station), { onTune(-1) },
            size = 50.dp, onLongClick = { radio.jump(-10) }
        )
        RoundKey(
            if (active) R.drawable.ic_ui_pause else R.drawable.ic_ui_play,
            stringResource(if (active) R.string.radio_stop_playing else R.string.radio_play),
            {
                when {
                    active -> radio.pause()
                    status.station == null && !radio.library.hasListened -> radio.playFirst()
                    status.station == null -> radio.library.resumeStation(ProStore.isPro)?.let(onPlay)
                    else -> radio.resume()
                }
            },
            size = 60.dp, fill = if (active) Lamp.red else Lamp.green, tint = Color.White
        )
        RoundKey(
            R.drawable.ic_ui_next, stringResource(R.string.radio_next_station), { onTune(1) },
            size = 50.dp, onLongClick = { radio.jump(10) }
        )
        RoundKey(R.drawable.ic_radio_volume_up, stringResource(R.string.radio_volume_up), { onVolume(0.1f) }, size = 50.dp)
    }
}

@Composable
private fun Readings(radio: RadioManager, status: RadioManager.RadioStatus, volume: Float) {
    val none = "--"
    val sleepLeft by SleepTimer.shared.remaining.collectAsState()
    var kbps by remember { mutableStateOf<Int?>(null) }
    LaunchedEffect(status.isPlaying, status.station?.id) {
        kbps = null
        while (status.isPlaying) {
            kbps = radio.streamKbps
            delay(2_000)
        }
    }
    val state = when {
        status.isBuffering -> R.string.ios_radio_state_buffering
        status.isPlaying -> R.string.ios_radio_state_on_air
        else -> R.string.ios_radio_state_paused
    }
    DialReadings(
        listOf(
            DialReading(stringResource(R.string.ios_radio_info_country), status.station?.countryName() ?: none),
            DialReading(stringResource(R.string.ios_radio_info_genre), status.station?.genre ?: none),
            DialReading(stringResource(R.string.ios_radio_info_bitrate), kbps?.let { stringResource(R.string.radio_kbps, it) } ?: none),
            DialReading(stringResource(R.string.ios_radio_info_state), stringResource(state), lit = status.isPlaying && !status.isBuffering),
            DialReading(stringResource(R.string.ios_radio_info_volume), "${(volume * 100).roundToInt()}%"),
            DialReading(
                stringResource(R.string.ios_radio_info_sleep),
                sleepLeft?.let(SleepTimer::format) ?: stringResource(R.string.radio_off), lit = sleepLeft != null
            )
        )
    )
}

/** Le barre di quello che sta suonando davvero. */
@Composable
private fun Scope(radio: RadioManager, status: RadioManager.RadioStatus, modifier: Modifier) {
    DisposableEffect(radio) {
        radio.bands.watched = true
        onDispose { radio.bands.watched = false }
    }
    val caption = when {
        status.station == null -> R.string.ios_radio_scope_pick
        status.isPlaying || status.isBuffering -> R.string.ios_radio_scope_buffering
        else -> R.string.ios_radio_scope_paused
    }
    SoundScope(
        radio.bands, status.isPlaying, modifier,
        tag = stringResource(R.string.radio_on_air).takeIf { status.isPlaying && !status.isBuffering },
        lamp = Lamp.red, caption = stringResource(caption)
    )
}
