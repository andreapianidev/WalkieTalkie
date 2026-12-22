package com.immaginet.talky.radio

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

/**
 * Il quadrante della radio. Elenco, timer ed equalizzatore li monta chi lo ospita.
 * [onPlay] e [onStop] passano dal servizio, che deve fermare il walkie e aggiornare la notifica.
 */
@Composable
fun RadioDial(
    radio: RadioManager,
    onBrowse: () -> Unit,
    onSleepTimer: () -> Unit,
    onEqualizer: () -> Unit,
    onNeedPro: (String) -> Unit,
    modifier: Modifier = Modifier,
    onPlay: (RadioStation) -> Unit = radio::playStation,
    onStop: () -> Unit = radio::pause
) {
    val palette = LocalPalette.current
    val status by radio.status.collectAsState()
    val shelf by radio.library.shelf.collectAsState()
    val sleepLeft by SleepTimer.shared.remaining.collectAsState()
    var volume by remember { mutableFloatStateOf(radio.volume) }
    val needPro by rememberUpdatedState(onNeedPro)
    LaunchedEffect(radio) { radio.blocked.collect { needPro("radio_pro_station") } }

    val station = status.station
    val active = status.isPlaying || status.isBuffering
    fun tune(offset: Int) {
        val next = if (offset == 1) radio.getNextStation() else radio.getPreviousStation()
        next?.let(onPlay)
    }
    fun setVolume(value: Float) {
        radio.volume = value
        volume = radio.volume
    }

    Column(modifier = modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(palette.surface)
                .pointerInput(radio) {
                    var dragged = 0f
                    detectHorizontalDragGestures(
                        onDragStart = { dragged = 0f },
                        onDragEnd = { if (abs(dragged) > 60.dp.toPx()) tune(if (dragged < 0) 1 else -1) }
                    ) { _, amount -> dragged += amount }
                }
                .padding(16.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(
                station?.displayLabel ?: "---.--",
                color = palette.accent,
                fontSize = 44.sp,
                fontWeight = FontWeight.Bold,
                fontFamily = FontFamily.Monospace,
                maxLines = 1
            )
            Text(
                station?.name ?: stringResource(R.string.ios_no_station),
                color = palette.text,
                style = MaterialTheme.typography.titleLarge,
                textAlign = TextAlign.Center
            )
            Text(status.stationCountry, color = palette.textSecondary, style = MaterialTheme.typography.bodyMedium)
            if (status.isBuffering) {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    CircularProgressIndicator(Modifier.size(12.dp), color = palette.accent, strokeWidth = 2.dp)
                    Text(
                        stringResource(R.string.ios_buffering),
                        color = palette.accent,
                        style = MaterialTheme.typography.bodySmall
                    )
                }
            }
            status.trackTitle?.let {
                Text(
                    it,
                    color = palette.text,
                    style = MaterialTheme.typography.bodyMedium,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center
                )
            }
            status.error?.let {
                Text(
                    it,
                    color = MaterialTheme.colorScheme.error,
                    style = MaterialTheme.typography.bodySmall,
                    textAlign = TextAlign.Center
                )
            }
        }

        // Cascata delle frequenze e comandi di riproduzione restano da sinistra a destra anche in arabo.
        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Scope(radio, status)
        }

        val none = "--"
        var kbps by remember { mutableStateOf<Int?>(null) }
        LaunchedEffect(status.isPlaying, station?.id) {
            kbps = null
            while (status.isPlaying) {
                kbps = radio.streamKbps
                delay(2_000)
            }
        }
        val state = stringResource(
            when {
                status.isBuffering -> R.string.ios_radio_state_buffering
                status.isPlaying -> R.string.ios_radio_state_on_air
                else -> R.string.ios_radio_state_paused
            }
        )
        Row(Modifier.fillMaxWidth()) {
            Reading(R.string.ios_radio_info_country, status.stationCountry.ifEmpty { none }, Modifier.weight(1f))
            Reading(R.string.ios_radio_info_genre, station?.genre ?: none, Modifier.weight(1f))
            Reading(
                R.string.ios_radio_info_bitrate,
                kbps?.let { stringResource(R.string.radio_kbps, it) } ?: none,
                Modifier.weight(1f)
            )
        }
        Row(Modifier.fillMaxWidth()) {
            Reading(R.string.ios_radio_info_state, state, Modifier.weight(1f), lit = status.isPlaying)
            Reading(R.string.ios_radio_info_volume, "${(volume * 100).roundToInt()}%", Modifier.weight(1f))
            Reading(
                R.string.ios_radio_info_sleep,
                sleepLeft?.let(SleepTimer::format) ?: stringResource(R.string.radio_off),
                Modifier.weight(1f),
                lit = sleepLeft != null
            )
        }

        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
            RadioIconButton(R.drawable.ic_radio_list, stringResource(R.string.ios_browse_stations), onClick = onBrowse)
            val favorite = station != null && station.id in shelf.favorites
            RadioIconButton(
                if (favorite) R.drawable.ic_radio_star else R.drawable.ic_radio_star_outline,
                stringResource(R.string.ios_favorites),
                tint = if (favorite) palette.accent else palette.text
            ) { station?.let { radio.library.toggleFavorite(it.id) } }
            RadioIconButton(
                R.drawable.ic_radio_moon,
                stringResource(R.string.ios_sleep_timer),
                tint = if (sleepLeft != null) palette.accent else palette.text,
                onClick = onSleepTimer
            )
            RadioIconButton(
                R.drawable.ic_radio_equalizer,
                stringResource(R.string.ios_equalizer_title),
                onClick = onEqualizer
            )
        }

        CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
            Row(
                Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.SpaceEvenly,
                verticalAlignment = Alignment.CenterVertically
            ) {
                TransportKey(R.drawable.ic_radio_volume_down, stringResource(R.string.radio_volume_down), 48) {
                    setVolume(volume - 0.1f)
                }
                TransportKey(
                    R.drawable.ic_radio_previous,
                    stringResource(R.string.radio_previous_station),
                    56,
                    onLongClick = { radio.jump(-10) }
                ) { tune(-1) }
                TransportKey(
                    if (active) R.drawable.ic_radio_stop else R.drawable.ic_radio_play,
                    stringResource(if (active) R.string.radio_stop_playing else R.string.radio_play),
                    80,
                    fill = palette.accent,
                    tint = palette.background
                ) {
                    when {
                        active -> onStop()
                        station == null && !radio.library.hasListened -> radio.playFirst()
                        station == null -> radio.library.resumeStation(ProStore.isPro)?.let(onPlay)
                        else -> radio.resume()
                    }
                }
                TransportKey(
                    R.drawable.ic_radio_next,
                    stringResource(R.string.radio_next_station),
                    56,
                    onLongClick = { radio.jump(10) }
                ) { tune(1) }
                TransportKey(R.drawable.ic_radio_volume_up, stringResource(R.string.radio_volume_up), 48) {
                    setVolume(volume + 0.1f)
                }
            }
        }
    }
}

@Composable
private fun Reading(label: Int, value: String, modifier: Modifier, lit: Boolean = false) {
    val palette = LocalPalette.current
    Column(modifier, horizontalAlignment = Alignment.CenterHorizontally) {
        Text(stringResource(label), color = palette.textSecondary, style = MaterialTheme.typography.labelSmall)
        Text(
            value,
            color = if (lit) palette.accent else palette.text,
            style = MaterialTheme.typography.bodyMedium,
            fontFamily = FontFamily.Monospace,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun TransportKey(
    @DrawableRes icon: Int,
    label: String,
    diameter: Int,
    fill: Color = LocalPalette.current.surface,
    tint: Color = LocalPalette.current.text,
    onLongClick: (() -> Unit)? = null,
    onClick: () -> Unit
) {
    Box(
        modifier = Modifier
            .size(diameter.dp)
            .clip(CircleShape)
            .background(fill)
            .combinedClickable(role = Role.Button, onLongClick = onLongClick, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(painterResource(icon), contentDescription = label, tint = tint, modifier = Modifier.size((diameter / 2).dp))
    }
}

/** Le barre di quello che sta suonando davvero, con il livello degli ultimi sei secondi sotto. */
@Composable
private fun Scope(radio: RadioManager, status: RadioManager.RadioStatus) {
    val palette = LocalPalette.current
    var display by remember { mutableStateOf<SoundBands.Display?>(null) }
    DisposableEffect(radio) {
        radio.bands.watched = true
        onDispose { radio.bands.watched = false }
    }
    LaunchedEffect(radio, status.isPlaying) {
        // Da fermi le barre finiscono di scendere e poi non si ridisegna piu'.
        var settling = 60
        while (status.isPlaying || settling-- > 0) {
            withFrameNanos { display = radio.bands.display() }
        }
    }
    val flowing = status.isPlaying && display?.flowing == true
    val hot = MaterialTheme.colorScheme.error
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(150.dp)
            .clip(RoundedCornerShape(10.dp))
            .background(palette.surface),
        contentAlignment = Alignment.Center
    ) {
        Canvas(Modifier.fillMaxSize().padding(horizontal = 8.dp, vertical = 6.dp)) {
            display?.let { drawBands(it, palette.accent, hot) }
        }
        if (flowing) {
            Text(
                stringResource(R.string.radio_on_air),
                color = hot,
                style = MaterialTheme.typography.labelSmall,
                fontFamily = FontFamily.Monospace,
                modifier = Modifier.align(Alignment.TopStart).padding(8.dp)
            )
        } else {
            Text(
                stringResource(
                    when {
                        status.station == null -> R.string.ios_radio_scope_pick
                        status.isPlaying || status.isBuffering -> R.string.ios_radio_scope_buffering
                        else -> R.string.ios_radio_scope_paused
                    }
                ),
                color = palette.accent,
                style = MaterialTheme.typography.bodySmall,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(horizontal = 16.dp)
            )
        }
    }
}

private fun DrawScope.drawBands(display: SoundBands.Display, color: Color, hot: Color) {
    val split = size.height * 0.7f
    val gap = 3.dp.toPx()
    val width = (size.width - gap * (display.bands.size + 1)) / display.bands.size
    val step = 6.dp.toPx()
    val segments = max(4, (split / step).toInt())
    display.bands.forEachIndexed { i, value ->
        val x = gap + i * (width + gap)
        val lit = (value * segments).roundToInt()
        for (s in 0 until segments) {
            val base = if (s >= segments * 4 / 5) hot else color
            drawRoundRect(
                color = base.copy(alpha = if (s < lit) 1f else 0.09f),
                topLeft = Offset(x, split - (s + 1) * step),
                size = Size(width, step * 2 / 3),
                cornerRadius = CornerRadius(1.dp.toPx())
            )
        }
    }
    val column = size.width / display.history.size
    val history = size.height - split
    val middle = split + history / 2
    display.history.forEachIndexed { i, level ->
        val tall = max(1.dp.toPx(), level * history * 0.85f)
        drawRect(
            color = color.copy(alpha = 0.2f + 0.6f * i / display.history.size),
            topLeft = Offset(i * column, middle - tall / 2),
            size = Size(max(1f, column - 1f), tall)
        )
    }
}
