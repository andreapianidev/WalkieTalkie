package com.immaginet.talky.live.rooms

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.live.ChannelRow
import com.immaginet.talky.live.freeTimeReading
import com.immaginet.talky.live.utcNow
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
import com.immaginet.talky.ui.theme.LocalPalette
import kotlin.math.ceil

private val RoomsState.place: String get() = room?.display ?: chosen?.name.orEmpty()

private val RoomsState.lamp
    get() = when {
        outOfFreeTime && room == null -> Lamp.orange
        link == LinkState.ONLINE -> Lamp.green
        problem != null -> Lamp.red
        else -> Lamp.orange
    }

/** Il server pubblico o la stanza a cui si e' collegati. */
@Composable
fun PocStatus(rooms: Rooms, onNeedPro: (String) -> Unit) {
    val state by rooms.state.collectAsState()
    val left = state.freeSecondsLeft
    val country = state.servers.firstOrNull { it.server == state.chosen }?.server?.country.orEmpty()
    StatusPanel(
        title = "${stringResource(R.string.ios_live_server)}: ${state.place.ifEmpty { "--" }}",
        status = if (state.link == LinkState.ONLINE) stringResource(R.string.ios_live_online) else statusText(state),
        statusColor = state.lamp,
        detail = if (left == null || state.outOfFreeTime) country
        else listOf(stringResource(R.string.ios_live_free_left, "%d:%02d".format(left / 60, left % 60)), country)
            .filter { it.isNotEmpty() }.joinToString(" · "),
        lamp = state.lamp,
        busy = "".takeIf { state.scouting || state.link == LinkState.CONNECTING },
        onClick = { onNeedPro("free_time") }.takeIf { state.outOfFreeTime && state.room == null }
    )
}

/** Display del POC, elenco dei canali e aggiornamento. */
@Composable
fun PocHead(
    rooms: Rooms,
    compact: Boolean,
    poweredOn: Boolean,
    listOpen: Boolean,
    onList: (Boolean) -> Unit,
    onNeedPro: (String) -> Unit,
    onGuide: () -> Unit
) {
    val state by rooms.state.collectAsState()
    val palette = LocalPalette.current
    LaunchedEffect(rooms, poweredOn) { if (poweredOn) rooms.openPoc() }
    ProPromptEffect(rooms, state.proPrompt, onNeedPro)

    Display(Modifier.height(if (compact) 80.dp else 100.dp)) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.SpaceBetween) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                DisplayName(
                    listOf(stringResource(R.string.ui_band_poc), state.place).filter { it.isNotEmpty() }.joinToString(" · "),
                    Modifier.weight(1f)
                )
                Box(Modifier.size(7.dp).background(state.lamp, CircleShape))
                Text(stringResource(R.string.live_rx), color = palette.onInstrument, fontSize = 12.sp, fontFamily = FontFamily.Monospace)
            }
            FitText(
                (state.room?.display ?: state.channelName).ifEmpty { "- - -" }.uppercase(), palette.lcd,
                Modifier.fillMaxWidth(), maxSize = if (compact) 22 else 26, weight = FontWeight.Bold,
                style = TextStyle(fontFamily = FontFamily.Monospace)
            )
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    statusText(state), Modifier.weight(1f).padding(end = 8.dp), palette.onInstrument.copy(alpha = 0.85f),
                    fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                MeterLamps(ceil(state.level * 5).toInt())
            }
        }
    }
    KeyRow {
        RoundKey(R.drawable.ic_ui_list, stringResource(R.string.ios_live_channels), { onList(true) }, size = 44.dp)
        RoundKey(R.drawable.ic_ui_refresh, stringResource(R.string.ios_live_refresh), rooms::rescan, size = 44.dp, enabled = !state.scouting)
        RoundKey(R.drawable.ic_ui_help, stringResource(R.string.band_guide_open), onGuide, size = 44.dp)
    }
    if (listOpen) PocList(rooms, state) { onList(false) }
}

/** La voce che arriva dal canale, le letture e il tasto per parlare. */
@Composable
fun PocDeck(rooms: Rooms, scopeHeight: Dp, compact: Boolean) {
    val state by rooms.state.collectAsState()
    val none = "--"
    // La finestra dei messaggi sta qui e non nel tasto, che sparisce quando cade la rete o l'altro
    // esce: si porterebbe via quello che si sta scrivendo.
    var showNotes by rememberSaveable(state.room?.code) { mutableStateOf(false) }
    val openNotes = { showNotes = true }
    if (showNotes && state.room != null) RoomChatSheet(rooms, state) { showNotes = false }
    // Collegati, il tasto viene prima di tutto: anche su un telefono basso si parla senza scorrere.
    if (state.canTalk) TalkControls(rooms, state, compact, openNotes)
    val alone = state.room?.takeIf { state.link == LinkState.ONLINE && state.inRoom && state.audience == 0 }
    if (alone != null) {
        RoomGuide(alone)
        if (!state.canTalk) TalkControls(rooms, state, compact, openNotes)
        return
    }
    SoundScope(
        // Coperto dai messaggi non si ridisegna: non lo vede nessuno.
        rooms.soundBands, state.link == LinkState.ONLINE && !state.readingNotes,
        Modifier.height(if (state.canTalk) minOf(scopeHeight, 132.dp) else scopeHeight),
        tag = state.talker ?: state.room?.display ?: state.channelName,
        lamp = if (state.talker != null) Lamp.red else Lamp.off
    )
    val talker = state.talker
    when {
        talker != null -> StatusLine(stringResource(R.string.ios_live_speaking, talker), Lamp.blue, R.drawable.ic_ui_volume_up, bold = true)
        state.link == LinkState.ONLINE -> StatusLine(stringResource(R.string.ios_live_silence), Lamp.green, R.drawable.ic_ui_volume_up)
        else -> StatusLine(statusText(state), state.lamp)
    }
    if (!state.canTalk) TalkControls(rooms, state, compact, openNotes)
    DialReadings(
        listOf(
            DialReading(stringResource(R.string.ios_live_server), state.place.ifEmpty { none }),
            DialReading(stringResource(R.string.ios_live_info_channel), state.channelName.ifEmpty { none }),
            DialReading(stringResource(R.string.ios_live_info_listeners), state.audience?.toString() ?: none),
            DialReading(stringResource(R.string.ios_live_info_talker), state.talker ?: none, lit = state.talker != null),
            DialReading(stringResource(R.string.live_utc), utcNow()),
            freeTimeReading(state.freeSecondsLeft)
        )
    )
}

/** Le stanze private e i canali pubblici con qualcuno dentro. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun PocList(rooms: Rooms, state: RoomsState, onClose: () -> Unit) {
    val palette = LocalPalette.current
    ModalBottomSheet(onDismissRequest = onClose, containerColor = palette.background) {
        LazyColumn(Modifier.fillMaxWidth()) {
            item { RoomsSection(rooms, state, onClose) }
            item {
                Row(Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Text(stringResource(R.string.ui_band_poc), Modifier.weight(1f), palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                    TextButton(rooms::rescan, enabled = !state.scouting) {
                        Text(stringResource(R.string.ios_live_refresh), color = palette.accent)
                    }
                }
            }
            if (state.servers.isEmpty()) {
                item {
                    Row(Modifier.padding(horizontal = 20.dp, vertical = 10.dp), Arrangement.spacedBy(10.dp), Alignment.CenterVertically) {
                        if (state.scouting) CircularProgressIndicator(Modifier.size(18.dp), palette.accent, strokeWidth = 2.dp)
                        Text(
                            stringResource(if (state.scouting) R.string.ios_live_scouting else R.string.ios_live_problem_no_channels),
                            color = palette.textSecondary
                        )
                    }
                }
            }
            items(state.servers, key = { it.server.id }) { entry ->
                ChannelRow(
                    entry.server.name,
                    listOf(entry.server.country, stringResource(R.string.ios_live_people_online, entry.users))
                        .filter { it.isNotEmpty() }.joinToString(" · "),
                    selected = state.room == null && entry.server == state.chosen
                ) {
                    rooms.select(entry.server)
                    onClose()
                }
            }
            item {
                Text(stringResource(R.string.ios_live_poc_footer), Modifier.padding(20.dp), palette.textSecondary, fontSize = 12.sp)
            }
        }
    }
}
