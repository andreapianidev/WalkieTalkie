package com.immaginet.talky.live

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

/** Colori di stato, come su iOS: il tema non li cambia. */
private val Online = Color(0xFF34C759)
private val Waiting = Color(0xFFFF9500)
private val Lost = Color(0xFFFF3B30)

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

/**
 * La banda HF o CB sotto il selettore del walkie. Ha gia' il suo scorrimento: non va messa dentro un
 * altro contenitore che scorre. Lasciare lo schermo non ferma l'ascolto: lo ferma `LiveRadio.stop()`.
 */
@Composable
fun LiveBandScreen(band: LiveBand, onNeedPro: (String) -> Unit) {
    val context = LocalContext.current
    val radio = remember { LiveRadio.of(context.activity() ?: context) }
    val state by radio.state.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    var channelsOpen by rememberSaveable { mutableStateOf(false) }
    var receiversOpen by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(band) { radio.start(band) }

    BoxWithConstraints(Modifier.fillMaxWidth()) {
        val scopeHeight = if (maxWidth >= 600.dp) 340.dp else 200.dp
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 12.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Dial(state, band)
            Scope(radio, state, scopeHeight)
            Readings(state, band, onReceiver = { receiversOpen = true })
            StatusLine(radio, state, band)
            if (band == LiveBand.CB) CbKeys(radio, state)
            MainKeys(radio, state, band, ownership.isPro, onChannels = { channelsOpen = true })
        }
    }

    if (channelsOpen) Channels(radio, state, band) { channelsOpen = false }
    if (receiversOpen) Receivers(radio, state) { receiversOpen = false }
    state.prompt?.let { ProDialog(radio, it, onNeedPro) }
}

@Composable
private fun statusText(state: LiveState): String = when {
    state.outOfFreeTime -> stringResource(R.string.ios_live_free_time_up)
    else -> when (val link = state.link) {
        LinkState.Idle, LinkState.Connecting -> stringResource(R.string.ios_live_connecting)
        LinkState.Online -> stringResource(R.string.ios_live_online)
        is LinkState.Failed -> stringResource(
            when (link.problem) {
                LiveProblem.FULL -> R.string.ios_live_problem_full
                LiveProblem.REFUSED -> R.string.ios_live_problem_refused
                LiveProblem.DOWN -> R.string.ios_live_problem_down
                LiveProblem.CLOSED -> R.string.ios_live_problem_closed
                LiveProblem.TIMEOUT -> R.string.ios_live_problem_timeout
            }
        )
    }
}

private fun statusColor(state: LiveState): Color = when {
    state.outOfFreeTime -> Waiting
    state.link == LinkState.Online -> Online
    state.link is LinkState.Failed -> Lost
    else -> Waiting
}

/** I nomi scritti dai proprietari sono lunghi: per un KiwiSDR si mostra il luogo. */
private val KiwiReceiver.shortName: String get() = location.ifEmpty { name }

@Composable
private fun Label(
    text: String,
    color: Color,
    size: TextUnit,
    modifier: Modifier = Modifier,
    bold: Boolean = false,
    mono: Boolean = false,
    lines: Int = 1
) = Text(
    text, modifier, color, fontSize = size,
    fontWeight = if (bold) FontWeight.Bold else null,
    fontFamily = if (mono) FontFamily.Monospace else null,
    maxLines = lines, overflow = TextOverflow.Ellipsis
)

/** Il quadrante: stazione o canale, frequenza, S-meter. */
@Composable
private fun Dial(state: LiveState, band: LiveBand) {
    val accent = LocalPalette.current.accent
    val channel = state.cbChannel
    val headline = if (band == LiveBand.HF) {
        "${stringResource(R.string.live_hf)} · ${state.hfChannel.name}"
    } else {
        val where = when {
            channel != null -> stringResource(R.string.live_ch, channel)
            CitizensBand.isDx(state.tuning.hz) -> stringResource(R.string.live_dx)
            else -> stringResource(R.string.live_cb)
        }
        "${stringResource(R.string.live_cb)} · $where" +
            if (state.squelchOn) " · ${stringResource(R.string.live_sql)}" else ""
    }
    val mhz = stringResource(R.string.live_mhz)
    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(15.dp)).background(ScopeGlass).padding(horizontal = 15.dp, vertical = 10.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Label(headline, Color.White, 12.sp, Modifier.weight(1f))
            Box(Modifier.size(7.dp).background(statusColor(state), CircleShape))
            Spacer(Modifier.width(4.dp))
            Label(stringResource(R.string.live_rx), Color.White, 12.sp, mono = true)
        }
        Row(verticalAlignment = Alignment.Bottom) {
            val big = if (band == LiveBand.CB && channel != null) stringResource(R.string.live_ch, channel)
            else state.tuning.megahertzText
            Label(big, accent, 38.sp, Modifier.alignByBaseline(), bold = true, mono = true)
            Spacer(Modifier.width(8.dp))
            val small = if (band == LiveBand.CB && channel != null) {
                "${state.tuning.megahertzText} $mhz ${state.tuning.emission.name}"
            } else {
                "$mhz ${state.tuning.emission.name}"
            }
            Label(small, accent.copy(alpha = 0.8f), 12.sp, Modifier.alignByBaseline(), mono = true)
        }
        Row(verticalAlignment = Alignment.CenterVertically) {
            val signal = state.signalDbm?.let { SignalScale.label(it) }
            Label(
                listOfNotNull(signal, state.receiver?.shortName).joinToString(" · "),
                Color.White.copy(alpha = 0.85f), 11.sp, Modifier.weight(1f)
            )
            val lit = state.signalDbm?.let { (SignalScale.fraction(it) * 5).roundToInt() } ?: 0
            repeat(5) { i ->
                val color = if (i >= 4) Lost else if (i >= 3) Waiting else Online
                Spacer(Modifier.width(6.dp))
                Box(Modifier.size(8.dp).background(if (i < lit) color else Color.Gray.copy(alpha = 0.5f), CircleShape))
            }
        }
    }
}

/** Spettro e cascata del ricevitore; se non li manda, le barre dell'audio che arriva. */
@Composable
private fun Scope(radio: LiveRadio, state: LiveState, height: Dp) {
    val accent = LocalPalette.current.accent
    val online = state.link == LinkState.Online
    val panorama = state.hasWaterfall || state.outOfFreeTime || !online
    Column {
        Box(
            Modifier.fillMaxWidth().height(height).clip(RoundedCornerShape(10.dp))
                .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(10.dp))
                .clickable(enabled = state.outOfFreeTime) { radio.showFreeTimePrompt() }
        ) {
            if (panorama) {
                PanoramaScope(radio.panorama, state.tuning, accent, Lost, Modifier.fillMaxSize())
                if (!online || radio.panorama.rows == 0) {
                    val waiting = stringResource(
                        when {
                            state.outOfFreeTime -> R.string.ios_live_free_time_up
                            state.spectrumSearching -> R.string.ios_live_pan_searching
                            state.spectrumMissing -> R.string.ios_live_pan_missing
                            else -> R.string.ios_live_pan_waiting
                        }
                    )
                    Text(
                        waiting, Modifier.align(Alignment.Center).padding(16.dp), accent.copy(alpha = 0.7f),
                        fontSize = 11.sp, fontFamily = FontFamily.Monospace, textAlign = TextAlign.Center
                    )
                }
            } else {
                SoundScope(radio.soundBands, online, accent, Lost, Modifier.fillMaxSize())
                Label(
                    stringResource(
                        if (state.spectrumSearching) R.string.ios_live_pan_searching else R.string.ios_live_audio_spectrum
                    ).uppercase(),
                    Color.White.copy(alpha = 0.8f), 9.sp, Modifier.padding(8.dp), bold = true, mono = true
                )
            }
        }
        if (panorama) Margin(radio, state)
    }
}

/** La riga sotto lo spettro: quanto il segnale in banda sta sopra il rumore. */
@Composable
private fun Margin(radio: LiveRadio, state: LiveState) {
    // Il margine cambia con le righe: si legge il contatore per rifare il testo.
    radio.panorama.frame
    val margin = radio.panorama.marginDb ?: return
    val words = if (margin >= 6) stringResource(R.string.ios_live_pan_over_noise, margin.roundToInt())
    else stringResource(R.string.ios_live_pan_noise_only)
    Label(words, LocalPalette.current.textSecondary, 11.sp, Modifier.padding(horizontal = 6.dp, vertical = 3.dp), mono = true)
}

private class Reading(val label: String, val value: String, val lit: Boolean = false, val onClick: (() -> Unit)? = null)

/** Le letture di una radio vera: da dove si ascolta, quanto arriva forte, come si demodula. */
@Composable
private fun Readings(state: LiveState, band: LiveBand, onReceiver: () -> Unit) {
    val palette = LocalPalette.current
    val none = "--"
    val pass = KiwiFrame.passband(state.tuning)
    val cells = buildList {
        add(
            Reading(
                stringResource(R.string.ios_live_receiver), state.receiver?.shortName ?: none,
                onClick = onReceiver.takeIf { state.candidates.isNotEmpty() }
            )
        )
        add(Reading(stringResource(R.string.ios_live_info_distance), state.distanceKm?.let { stringResource(R.string.live_km, it) } ?: none))
        add(
            Reading(
                stringResource(R.string.ios_live_info_signal),
                state.signalDbm?.let { "${SignalScale.label(it)} ${it.roundToInt()} dBm" } ?: none,
                lit = state.squelchOpen
            )
        )
        add(
            Reading(
                stringResource(R.string.ios_live_info_mode),
                "${state.tuning.emission.name} %.1f kHz".format((pass.last - pass.first) / 1000.0)
            )
        )
        if (band == LiveBand.CB) {
            val squelch = when {
                !state.squelchOn -> stringResource(R.string.live_off)
                state.squelchOpen -> stringResource(R.string.ios_live_info_open)
                else -> stringResource(R.string.ios_live_info_closed)
            }
            add(Reading(stringResource(R.string.ios_live_info_squelch), squelch, lit = state.squelchOpen))
        } else {
            add(Reading(stringResource(R.string.live_utc), utcNow()))
        }
        val left = state.freeSecondsLeft
        if (left == null) {
            add(Reading(stringResource(R.string.ios_live_info_listening), stringResource(R.string.live_pro_badge), lit = true))
        } else {
            add(Reading(stringResource(R.string.ios_live_info_free), "%d:%02d".format(left / 60, left % 60), lit = left < 60))
        }
    }
    Column(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(palette.surface).padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        cells.chunked(3).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                row.forEach { cell ->
                    val tap = cell.onClick
                    Column(
                        Modifier.weight(1f).semantics(mergeDescendants = true) {}
                            .then(if (tap != null) Modifier.clickable(onClick = tap) else Modifier)
                    ) {
                        Label(cell.label, palette.textSecondary, 10.sp, mono = true)
                        Label(cell.value, if (cell.lit) palette.accent else palette.text, 13.sp, bold = true, mono = true)
                    }
                }
            }
        }
    }
}

@Composable
private fun utcNow(): String {
    val time by produceState("") {
        val format = DateTimeFormatter.ofPattern("HH:mm")
        while (true) {
            value = ZonedDateTime.now(ZoneOffset.UTC).format(format)
            delay(15_000)
        }
    }
    return time
}

/** Stato del collegamento e che cosa si sta ascoltando. */
@Composable
private fun StatusLine(radio: LiveRadio, state: LiveState, band: LiveBand) {
    val online = state.link == LinkState.Online && !state.outOfFreeTime
    val text = when {
        state.band == null -> stringResource(R.string.ios_live_problem_closed)
        !online -> statusText(state)
        state.scanning && state.scanHolding -> stringResource(R.string.ios_live_scan_holding)
        state.scanning -> stringResource(R.string.ios_live_scan_searching)
        state.band == LiveBand.CB && state.squelchOn && !state.squelchOpen -> stringResource(R.string.ios_live_cb_quiet)
        else -> stringResource(R.string.ios_reception_in_progress)
    }
    val kind = if (state.band == LiveBand.CB) R.string.ios_live_hf_kind_citizens else when (state.hfChannel.kind) {
        HFChannel.Kind.AVIATION -> R.string.ios_live_hf_kind_aviation
        HFChannel.Kind.TIME -> R.string.ios_live_hf_kind_time
        HFChannel.Kind.AMATEUR -> R.string.ios_live_hf_kind_amateur
        HFChannel.Kind.DIGITAL -> R.string.ios_live_hf_kind_digital
    }
    Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
        Label(text, statusColor(state), 12.sp, bold = true, lines = 2)
        Label(stringResource(kind), LocalPalette.current.textSecondary, 11.sp)
        if (state.link is LinkState.Failed || state.band == null) {
            TextButton(onClick = { if (state.band == null) radio.start(band) else radio.retry() }) { Text(stringResource(R.string.ios_live_refresh), color = LocalPalette.current.accent) }
        }
    }
}

@Composable
private fun Key(
    text: String,
    label: String,
    modifier: Modifier = Modifier,
    lit: Boolean = false,
    badge: String? = null,
    onClick: () -> Unit
) {
    val palette = LocalPalette.current
    val ink = if (lit) palette.background else palette.text
    Row(
        modifier.height(48.dp).clip(RoundedCornerShape(24.dp))
            .background(if (lit) palette.accent else palette.surface)
            .clickable(onClick = onClick)
            .semantics {
                contentDescription = label
                selected = lit
            }
            .padding(horizontal = 8.dp),
        horizontalArrangement = Arrangement.Center,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Label(text, ink, 13.sp, bold = true, mono = true)
        if (badge != null) {
            Spacer(Modifier.width(4.dp))
            Label(
                badge, palette.background, 8.sp,
                Modifier.background(palette.accent, CircleShape).padding(horizontal = 4.dp, vertical = 1.dp), bold = true
            )
        }
    }
}

/** CB: parte (canali o DX), modo, squelch e sintonia fine. */
@Composable
private fun CbKeys(radio: LiveRadio, state: LiveState) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val section = if (CitizensBand.isDx(state.tuning.hz)) R.string.live_ch_section else R.string.live_dx
        Key(stringResource(section), stringResource(R.string.ios_live_cb_section), Modifier.weight(1f), onClick = radio::toggleCBSection)
        Key(state.tuning.emission.name, stringResource(R.string.ios_live_cb_mode), Modifier.weight(1f), onClick = radio::cycleCBMode)
        Key(
            stringResource(R.string.live_sql), stringResource(R.string.ios_live_cb_squelch), Modifier.weight(1f),
            lit = state.squelchOn, onClick = radio::toggleSquelch
        )
        Key(stringResource(R.string.live_khz_down), stringResource(R.string.ios_live_tune_down), Modifier.weight(1.3f)) { radio.nudge(-1) }
        Key(stringResource(R.string.live_khz_up), stringResource(R.string.ios_live_tune_up), Modifier.weight(1.3f)) { radio.nudge(1) }
    }
}

@Composable
private fun MainKeys(radio: LiveRadio, state: LiveState, band: LiveBand, isPro: Boolean, onChannels: () -> Unit) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val channels = stringResource(R.string.ios_live_channels)
        if (band == LiveBand.HF) {
            Key(stringResource(R.string.live_khz_down), stringResource(R.string.ios_live_tune_down), Modifier.weight(1f)) { radio.nudge(-1) }
            Key(channels, channels, Modifier.weight(1.4f), onClick = onChannels)
            Key(stringResource(R.string.live_khz_up), stringResource(R.string.ios_live_tune_up), Modifier.weight(1f)) { radio.nudge(1) }
        } else {
            Key(stringResource(R.string.live_ch_down), stringResource(R.string.ios_live_cb_prev), Modifier.weight(1f)) { radio.step(-1) }
            Key(channels, channels, Modifier.weight(1.3f), onClick = onChannels)
            Key(
                stringResource(R.string.live_scan_key), stringResource(R.string.ios_live_scan), Modifier.weight(1.3f),
                lit = state.scanning,
                badge = stringResource(R.string.live_pro_badge).takeIf { !isPro && !LiveRadio.hasLivePass() },
                onClick = radio::toggleScan
            )
            Key(stringResource(R.string.live_ch_up), stringResource(R.string.ios_live_cb_next), Modifier.weight(1f)) { radio.step(1) }
        }
    }
}

@Composable
private fun ChannelRow(title: String, subtitle: String, selected: Boolean, onClick: () -> Unit) {
    val palette = LocalPalette.current
    Column(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 20.dp, vertical = 10.dp)) {
        Label(title, if (selected) palette.accent else palette.text, 16.sp, bold = true)
        Label(subtitle, palette.textSecondary, 12.sp, lines = 2)
    }
}

@Composable
private fun Footer(text: Int) =
    Text(stringResource(text), Modifier.padding(20.dp), LocalPalette.current.textSecondary, fontSize = 12.sp)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Channels(radio: LiveRadio, state: LiveState, band: LiveBand, onClose: () -> Unit) {
    val palette = LocalPalette.current
    val mhz = stringResource(R.string.live_mhz)
    ModalBottomSheet(onDismissRequest = onClose, containerColor = palette.background) {
        LazyColumn(Modifier.fillMaxWidth()) {
            if (band == LiveBand.HF) {
                itemsIndexed(HFChannel.ALL) { i, ch ->
                    val kind = when (ch.kind) {
                        HFChannel.Kind.AVIATION -> R.string.ios_live_hf_kind_aviation
                        HFChannel.Kind.TIME -> R.string.ios_live_hf_kind_time
                        HFChannel.Kind.AMATEUR -> R.string.ios_live_hf_kind_amateur
                        HFChannel.Kind.DIGITAL -> R.string.ios_live_hf_kind_digital
                    }
                    ChannelRow(
                        ch.name,
                        "${ch.tuning.megahertzText} $mhz ${ch.tuning.emission.name} · ${stringResource(kind)}",
                        i == state.hfIndex
                    ) {
                        radio.selectHF(i)
                        onClose()
                    }
                }
                item { Footer(R.string.ios_live_hf_footer) }
            } else {
                item { TypedFrequency(radio, onClose) }
                item {
                    ChannelRow(
                        "${stringResource(R.string.live_dx)} ${Tuning.megahertz(CitizensBand.DX_CALL)}",
                        "${Tuning.megahertz(CitizensBand.DX_CALL)} $mhz USB · ${stringResource(R.string.ios_live_cb_dx_call)}",
                        state.tuning.hz == CitizensBand.DX_CALL
                    ) {
                        radio.tuneCB(CitizensBand.DX_CALL)
                        onClose()
                    }
                }
                item {
                    Label(stringResource(R.string.ios_live_cb_channels), palette.textSecondary, 13.sp, Modifier.padding(start = 20.dp, top = 16.dp))
                }
                itemsIndexed(CitizensBand.channels) { i, hz ->
                    ChannelRow(
                        stringResource(R.string.live_ch, i + 1),
                        "${Tuning.megahertz(hz)} $mhz ${CitizensBand.usualEmission(hz).name}",
                        state.cbChannel == i + 1
                    ) {
                        radio.selectCBChannel(i + 1)
                        onClose()
                    }
                }
                item { Footer(R.string.ios_live_cb_footer) }
            }
        }
    }
}

/** Il tastierino: la frequenza CB scritta a mano. */
@Composable
private fun TypedFrequency(radio: LiveRadio, onTuned: () -> Unit) {
    val palette = LocalPalette.current
    var typed by rememberSaveable { mutableStateOf("") }
    var wrong by rememberSaveable { mutableStateOf(false) }
    fun tune() {
        val hz = CitizensBand.parseTyped(typed)
        wrong = hz == null
        if (hz != null) {
            radio.tuneCB(hz)
            onTuned()
        }
    }
    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp)) {
        Label(stringResource(R.string.ios_live_cb_enter_frequency), palette.textSecondary, 13.sp, lines = 2)
        Row(verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                value = typed,
                onValueChange = { typed = it; wrong = false },
                modifier = Modifier.weight(1f),
                placeholder = { Text(stringResource(R.string.live_cb_typed_example)) },
                suffix = { Text(stringResource(R.string.live_mhz)) },
                singleLine = true,
                isError = wrong,
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal, imeAction = ImeAction.Go),
                keyboardActions = KeyboardActions(onGo = { tune() })
            )
            TextButton(onClick = ::tune, enabled = typed.isNotEmpty()) {
                Text(stringResource(R.string.ios_live_cb_tune), color = palette.accent)
            }
        }
        if (wrong) Label(stringResource(R.string.ios_live_cb_out_of_band), Lost, 12.sp, lines = 3)
    }
}

/** I ricevitori in fila per questa frequenza, con luogo, distanza e posti occupati. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun Receivers(radio: LiveRadio, state: LiveState, onClose: () -> Unit) {
    val palette = LocalPalette.current
    val here = remember { ApproximatePlace.current() }
    ModalBottomSheet(onDismissRequest = onClose, containerColor = palette.background) {
        LazyColumn(Modifier.fillMaxWidth()) {
            item { Label(stringResource(R.string.ios_live_receiver), palette.textSecondary, 13.sp, Modifier.padding(horizontal = 20.dp)) }
            itemsIndexed(state.candidates) { _, receiver ->
                ChannelRow(
                    receiver.shortName,
                    "${stringResource(R.string.live_km, receiver.distanceKm(here))} · ${receiver.users}/${receiver.slots} · ${receiver.name}",
                    receiver.id == state.receiver?.id
                ) {
                    radio.chooseReceiver(receiver.id)
                    onClose()
                }
            }
        }
    }
}

@Composable
private fun ProDialog(radio: LiveRadio, prompt: ProPrompt, onNeedPro: (String) -> Unit) {
    val palette = LocalPalette.current
    val activity = LocalContext.current.activity()
    val message = when (prompt) {
        ProPrompt.SCAN -> stringResource(R.string.ios_live_pro_scan_message)
        ProPrompt.BACKGROUND -> stringResource(R.string.ios_live_pro_background_message)
        ProPrompt.FREE_TIME -> stringResource(R.string.ios_live_pro_free_message, FreeMinutes.SECONDS_PER_DAY / 60)
    }
    AlertDialog(
        onDismissRequest = radio::dismissPrompt,
        containerColor = palette.surface,
        title = { Text(stringResource(R.string.ios_live_pro_title), color = palette.text) },
        text = { Text(message, color = palette.textSecondary) },
        confirmButton = {
            Column(horizontalAlignment = Alignment.End) {
                if (LiveRadio.offerPass != null && activity != null) {
                    TextButton(onClick = { radio.watchForPass(activity) }) {
                        Text(stringResource(R.string.ios_live_pro_video), color = palette.accent)
                    }
                }
                TextButton(onClick = {
                    radio.dismissPrompt()
                    onNeedPro(prompt.source)
                }) { Text(stringResource(R.string.ios_live_pro_discover), color = palette.accent) }
                TextButton(onClick = radio::dismissPrompt) {
                    Text(stringResource(R.string.ios_cancel), color = palette.textSecondary)
                }
            }
        }
    )
}
