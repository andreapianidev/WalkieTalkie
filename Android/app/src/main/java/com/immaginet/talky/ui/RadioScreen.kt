package com.immaginet.talky.ui

import android.content.Context
import android.media.AudioManager
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.radio.RadioManager
import com.immaginet.talky.radio.RadioStation
import com.immaginet.talky.ui.theme.LocalPalette

/** Di quante stazioni saltano avanti e indietro i tasti tenuti premuti. */
private const val JUMP = 10

/** La stazione a [delta] passi da quella scelta, in tondo sull'elenco. */
fun stationAfter(stations: List<RadioStation>, currentId: Int, delta: Int): RadioStation? {
    if (stations.isEmpty()) return null
    val index = stations.indexOfFirst { it.id == currentId }
    return if (index < 0) stations.first() else stations[(index + delta).mod(stations.size)]
}

/**
 * La radio del mondo. [station] e' quella che suona, oppure quella che il tasto
 * centrale fara' ripartire.
 */
@Composable
fun RadioScreen(
    header: @Composable () -> Unit,
    station: RadioStation?,
    status: RadioManager.RadioStatus,
    onPlay: (RadioStation) -> Unit,
    onStop: () -> Unit,
    onOpen: (Screen) -> Unit,
    dial: @Composable () -> Unit,
    footer: @Composable () -> Unit
) {
    val active = status.isPlaying || status.isBuffering
    val controls: @Composable () -> Unit = {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            header()
            StationCard(station, status)
            StationDisplay(station, status)
            StationKeys(station, active, onPlay, onStop, onOpen)
        }
    }
    val scope: @Composable () -> Unit = {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            dial()
            StationInfo(station, status)
            footer()
        }
    }
    BoxWithConstraints(Modifier.fillMaxSize()) {
        if (maxWidth >= 840.dp) {
            Row(Modifier.fillMaxSize().padding(horizontal = 24.dp), horizontalArrangement = Arrangement.spacedBy(32.dp)) {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState())) { controls() }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(top = 8.dp)) { scope() }
            }
        } else {
            Column(
                Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                controls()
                scope()
            }
        }
    }
}

@Composable
private fun StationCard(station: RadioStation?, status: RadioManager.RadioStatus) {
    val palette = LocalPalette.current
    TalkyCard(padding = 12.dp) {
        Text(
            "${stringResource(R.string.ios_station)}: ${station?.name ?: stringResource(R.string.ios_no_station)}",
            color = palette.text,
            style = MaterialTheme.typography.titleSmall,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Text(
            "${stringResource(R.string.ios_genre)}: ${station?.genre ?: "--"}",
            color = palette.textSecondary,
            style = MaterialTheme.typography.bodySmall
        )
        status.error?.let { Text(it, color = palette.alert, style = MaterialTheme.typography.bodySmall) }
    }
}

@Composable
private fun StationDisplay(station: RadioStation?, status: RadioManager.RadioStatus) {
    val palette = LocalPalette.current
    Display {
        Column(Modifier.fillMaxWidth().padding(vertical = 8.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(
                station?.displayLabel ?: "---.--",
                color = palette.lcd,
                fontFamily = FontFamily.Monospace,
                fontWeight = FontWeight.Bold,
                fontSize = 36.sp,
                maxLines = 1
            )
            Text(station?.country.orEmpty(), color = palette.onInstrument, style = MaterialTheme.typography.labelMedium)
            if (status.isBuffering) {
                Text(stringResource(R.string.ios_buffering), color = palette.lcd, style = MaterialTheme.typography.labelSmall)
            }
        }
    }
}

@Composable
private fun StationKeys(
    station: RadioStation?,
    active: Boolean,
    onPlay: (RadioStation) -> Unit,
    onStop: () -> Unit,
    onOpen: (Screen) -> Unit
) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    fun step(delta: Int) {
        stationAfter(RadioManager.stations, station?.id ?: -1, delta)?.let(onPlay)
    }
    fun volume(direction: Int) {
        context.getSystemService(Context.AUDIO_SERVICE).let { it as AudioManager }
            .adjustStreamVolume(AudioManager.STREAM_MUSIC, direction, AudioManager.FLAG_SHOW_UI)
    }
    // Indietro e avanti non si scambiano di posto in arabo.
    CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) {
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                RoundKey(
                    R.drawable.ic_ui_list, stringResource(R.string.ios_browse_stations),
                    { onOpen(Screen.StationBrowser) }, size = 48.dp
                )
                RoundKey(
                    R.drawable.ic_ui_sleep, stringResource(R.string.ios_sleep_timer),
                    { onOpen(Screen.SleepTimer) }, size = 48.dp
                )
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly, verticalAlignment = Alignment.CenterVertically) {
                RoundKey(R.drawable.ic_ui_volume_down, stringResource(R.string.ui_volume_down), { volume(AudioManager.ADJUST_LOWER) })
                RoundKey(
                    R.drawable.ic_ui_previous, stringResource(R.string.ui_previous), { step(-1) },
                    onLongClick = { step(-JUMP) }
                )
                RoundKey(
                    if (active) R.drawable.ic_ui_pause else R.drawable.ic_ui_play,
                    stringResource(if (active) R.string.ui_pause else R.string.ui_play),
                    { if (active) onStop() else (station ?: RadioManager.stations.firstOrNull())?.let(onPlay) },
                    size = 64.dp,
                    fill = if (active) palette.alert else palette.positive
                )
                RoundKey(
                    R.drawable.ic_ui_next, stringResource(R.string.ui_next), { step(1) },
                    onLongClick = { step(JUMP) }
                )
                RoundKey(R.drawable.ic_ui_volume_up, stringResource(R.string.ui_volume_up), { volume(AudioManager.ADJUST_RAISE) })
            }
        }
    }
}

@Composable
private fun StationInfo(station: RadioStation?, status: RadioManager.RadioStatus) {
    val palette = LocalPalette.current
    val state = stringResource(
        when {
            status.isBuffering -> R.string.ios_radio_state_buffering
            status.isPlaying -> R.string.ios_radio_state_on_air
            else -> R.string.ios_radio_state_paused
        }
    )
    Display {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            listOf(
                R.string.ios_radio_info_country to (station?.country ?: "--"),
                R.string.ios_radio_info_genre to (station?.genre ?: "--"),
                R.string.ios_radio_info_state to state
            ).forEach { (label, value) ->
                Column(Modifier.weight(1f)) {
                    Text(stringResource(label), color = palette.onInstrument.copy(alpha = 0.6f), style = MaterialTheme.typography.labelSmall)
                    Text(value, color = palette.onInstrument, style = MaterialTheme.typography.titleSmall, fontFamily = FontFamily.Monospace)
                }
            }
        }
    }
}
