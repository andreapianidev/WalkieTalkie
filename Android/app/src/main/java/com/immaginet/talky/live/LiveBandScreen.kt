package com.immaginet.talky.live

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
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
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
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
import com.immaginet.talky.ui.DialReading
import com.immaginet.talky.ui.DialReadings
import com.immaginet.talky.ui.Display
import com.immaginet.talky.ui.DisplayName
import com.immaginet.talky.ui.KeyRow
import com.immaginet.talky.ui.Lamp
import com.immaginet.talky.ui.MeterLamps
import com.immaginet.talky.ui.PillKey
import com.immaginet.talky.ui.RoundKey
import com.immaginet.talky.ui.SoundScope
import com.immaginet.talky.ui.StatusLine
import com.immaginet.talky.ui.StatusPanel
import com.immaginet.talky.ui.theme.LocalPalette
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.time.format.DateTimeFormatter
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

private tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

@Composable
private fun liveRadio(): LiveRadio {
    val context = LocalContext.current
    return remember { LiveRadio.of(context.activity() ?: context) }
}

/** Da dove si ascolta e in che stato e' il collegamento. */
@Composable
fun LiveBandStatus(band: LiveBand) {
    val radio = liveRadio()
    val state by radio.state.collectAsState()
    val kind = stringResource(
        if (band == LiveBand.CB) R.string.ios_live_hf_kind_citizens else when (if (state.hunting) HFChannel.Kind.AMATEUR else state.hfChannel.kind) {
            HFChannel.Kind.AVIATION -> R.string.ios_live_hf_kind_aviation
            HFChannel.Kind.TIME -> R.string.ios_live_hf_kind_time
            HFChannel.Kind.AMATEUR -> R.string.ios_live_hf_kind_amateur
            HFChannel.Kind.DIGITAL -> R.string.ios_live_hf_kind_digital
        }
    )
    val left = state.freeSecondsLeft
    StatusPanel(
        title = "${stringResource(R.string.ios_live_receiver)}: ${state.receiver?.shortName ?: "--"}",
        status = statusText(state),
        statusColor = statusColor(state),
        detail = if (left == null || state.outOfFreeTime) kind
        else stringResource(R.string.ios_live_free_left, "%d:%02d".format(left / 60, left % 60)) + " · " + kind,
        lamp = statusColor(state),
        busy = "".takeIf { state.link == LinkState.Connecting },
        onClick = when {
            state.outOfFreeTime -> radio::showFreeTimePrompt
            state.link is LinkState.Failed -> radio::retry
            else -> null
        }
    )
}

/**
 * Display e tasti della banda HF o CB. Lasciare lo schermo non ferma l'ascolto: lo ferma `LiveRadio.stop()`.
 */
@Composable
fun LiveBandHead(band: LiveBand, compact: Boolean, poweredOn: Boolean, onNeedPro: (String) -> Unit, onSearchHF: () -> Unit, onGuide: () -> Unit) {
    val radio = liveRadio()
    val state by radio.state.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    var channelsOpen by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(band, poweredOn) { if (poweredOn) radio.start(band) }

    Dial(state, band, compact)
    VoiceSearch(radio, state, band, onSearchHF)
    if (band == LiveBand.CB) CbKeys(radio, state)
    MainKeys(radio, state, band, ownership.isPro, onChannels = { channelsOpen = true }, onGuide = onGuide)

    if (channelsOpen) Channels(radio, state, band) { channelsOpen = false }
    state.prompt?.let { ProDialog(radio, it, onNeedPro) }
}

/** Al posto del tasto per parlare: spettro e cascata del ricevitore, le letture e lo stato. */
@Composable
fun LiveBandDeck(band: LiveBand, scopeHeight: Dp) {
    val radio = liveRadio()
    val state by radio.state.collectAsState()
    var receiversOpen by rememberSaveable { mutableStateOf(false) }
    Scope(radio, state, scopeHeight)
    Readings(state, band, onReceiver = { receiversOpen = true })
    Listening(state)
    if (receiversOpen) Receivers(radio, state) { receiversOpen = false }
}

@Composable
private fun statusText(state: LiveState): String = when {
    state.outOfFreeTime -> stringResource(R.string.ios_live_free_time_up)
    state.hunt == Hunt.SEARCHING -> stringResource(R.string.voice_searching_title)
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
    state.outOfFreeTime -> Lamp.orange
    state.link == LinkState.Online -> Lamp.green
    state.link is LinkState.Failed -> Lamp.red
    else -> Lamp.orange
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

/** Il display: stazione o canale, frequenza, S-meter. */
@Composable
private fun Dial(state: LiveState, band: LiveBand, compact: Boolean) {
    val palette = LocalPalette.current
    val channel = state.cbChannel.takeIf { band == LiveBand.CB }
    val headline = if (band == LiveBand.HF) {
        "${stringResource(R.string.live_hf)} · ${state.hfTitle}"
    } else {
        val where = when {
            channel != null -> stringResource(R.string.live_ch, channel)
            CitizensBand.isDx(state.tuning.hz) -> stringResource(R.string.live_dx)
            else -> stringResource(R.string.live_cb)
        }
        "${stringResource(R.string.live_cb)} · $where" +
            if (state.squelchOn) " · ${stringResource(R.string.live_sql)}" else ""
    }
    val mode = state.tuning.emission.name
    Display(Modifier.height(if (compact) 80.dp else 100.dp)) {
        Column(Modifier.fillMaxSize(), verticalArrangement = Arrangement.SpaceBetween) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                DisplayName(headline, Modifier.weight(1f))
                Box(Modifier.size(7.dp).background(statusColor(state), CircleShape))
                Label(stringResource(R.string.live_rx), palette.onInstrument, 12.sp, mono = true)
            }
            Row(Modifier.align(Alignment.CenterHorizontally)) {
                val size = if (compact) 30.sp else 36.sp
                val big = if (channel != null) stringResource(R.string.live_ch, channel) else state.tuning.megahertzText
                val small = if (channel != null) "${state.tuning.megahertzText} $mode" else "${stringResource(R.string.live_mhz)} $mode"
                Text(
                    big, Modifier.alignByBaseline(), palette.lcd, fontSize = size, lineHeight = size,
                    fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, maxLines = 1
                )
                Spacer(Modifier.width(8.dp))
                Label(small, palette.lcd.copy(alpha = 0.8f), 12.sp, Modifier.alignByBaseline(), mono = true)
            }
            Row(verticalAlignment = Alignment.CenterVertically) {
                val place = state.receiver?.shortName
                val foot = when {
                    state.scanning -> stringResource(if (state.scanHolding) R.string.ios_live_scan_holding else R.string.ios_live_scan_searching)
                    else -> listOfNotNull(state.signalDbm?.let { SignalScale.label(it) }, place).joinToString(" · ")
                }
                Label(foot, palette.onInstrument.copy(alpha = 0.85f), 11.sp, Modifier.weight(1f))
                MeterLamps(state.signalDbm?.let { (SignalScale.fraction(it) * 5).roundToInt() } ?: 0)
            }
        }
    }
}

/** Il tasto che trova una persona che parla adesso, e a che punto e' la ricerca. */
@Composable
private fun VoiceSearch(radio: LiveRadio, state: LiveState, band: LiveBand, onSearchHF: () -> Unit) {
    val palette = LocalPalette.current
    val ground = if (band == LiveBand.CB) HuntGround.CITIZENS else HuntGround.AMATEUR
    val hunt = state.hunt.takeIf { !state.outOfFreeTime }
    val failed = state.link is LinkState.Failed
    if (hunt != null) {
        val title = when {
            hunt == Hunt.SEARCHING -> R.string.voice_searching_title
            hunt == Hunt.VOICE -> R.string.voice_live_title
            failed -> R.string.voice_failed_title
            hunt == Hunt.WEATHER -> R.string.voice_weather_title
            else -> R.string.hunt_cb_none_title
        }
        val detail = when {
            state.hunting && state.receiver == null -> stringResource(R.string.voice_waiting)
            state.hunting -> listOfNotNull(
                state.cbChannel?.let { stringResource(R.string.live_ch, it) },
                "${state.tuning.megahertzText} ${stringResource(R.string.live_mhz)}",
                state.receiver?.shortName,
                state.distanceKm?.let { stringResource(R.string.live_km, it) }
            ).joinToString(" · ")
            failed -> stringResource(R.string.voice_failed_body)
            hunt == Hunt.WEATHER -> stringResource(R.string.voice_weather_body)
            else -> stringResource(R.string.hunt_cb_none_body)
        }
        Row(
            Modifier.fillMaxWidth().clip(RoundedCornerShape(12.dp)).background(palette.surface)
                .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite }
                .padding(horizontal = 14.dp, vertical = 8.dp),
            horizontalArrangement = Arrangement.spacedBy(10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (hunt == Hunt.SEARCHING) CircularProgressIndicator(Modifier.size(18.dp), palette.accent, strokeWidth = 2.dp)
            else Box(Modifier.size(9.dp).background(if (hunt == Hunt.VOICE) Lamp.green else Lamp.orange, CircleShape))
            Column(Modifier.weight(1f)) {
                Label(stringResource(title), palette.text, 14.sp, bold = true, lines = 2)
                Label(detail, palette.textSecondary, 12.sp, lines = if (state.hunting) 1 else 4)
            }
        }
    }
    if (hunt == Hunt.SEARCHING) return
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val find = stringResource(
            when (hunt) {
                null -> R.string.voice_someone
                Hunt.VOICE -> R.string.voice_another
                else -> R.string.voice_retry
            }
        )
        PillKey(find, find, Modifier.weight(1f), lit = true) { radio.findVoice(ground) }
        if (hunt == Hunt.NOTHING && band == LiveBand.CB) {
            val elsewhere = stringResource(R.string.hunt_try_hf)
            PillKey(elsewhere, elsewhere, Modifier.weight(1f)) {
                radio.findVoice(HuntGround.AMATEUR)
                onSearchHF()
            }
        }
    }
}

/** Spettro e cascata del ricevitore; se non li manda, le barre dell'audio che arriva. */
@Composable
private fun Scope(radio: LiveRadio, state: LiveState, height: Dp) {
    val amber = LocalPalette.current.lcd
    val online = state.link == LinkState.Online
    val panorama = state.hasWaterfall || state.outOfFreeTime || !online
    if (!panorama) {
        SoundScope(
            radio.soundBands, online, Modifier.height(height),
            tag = stringResource(if (state.spectrumSearching) R.string.ios_live_pan_searching else R.string.ios_live_audio_spectrum)
        )
        return
    }
    Column(Modifier.height(height), verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Box(
            Modifier.fillMaxWidth().weight(1f).clip(RoundedCornerShape(10.dp))
                .border(1.dp, Color.White.copy(alpha = 0.12f), RoundedCornerShape(10.dp))
                .clickable(enabled = state.outOfFreeTime) { radio.showFreeTimePrompt() }
        ) {
            PanoramaScope(radio.panorama, state.tuning, amber, Modifier.fillMaxSize())
            if (radio.panorama.rows == 0 || !online && state.hunt != Hunt.SEARCHING) {
                val waiting = stringResource(
                    when {
                        state.outOfFreeTime -> R.string.ios_live_free_time_up
                        state.hunt == Hunt.SEARCHING -> R.string.voice_waiting
                        state.spectrumSearching -> R.string.ios_live_pan_searching
                        state.spectrumMissing -> R.string.ios_live_pan_missing
                        else -> R.string.ios_live_pan_waiting
                    }
                )
                Text(
                    waiting, Modifier.align(Alignment.Center).padding(16.dp), amber.copy(alpha = 0.7f),
                    fontSize = 11.sp, fontFamily = FontFamily.Monospace, textAlign = TextAlign.Center
                )
            }
        }
        Margin(radio, state)
    }
}

/** La riga sotto lo spettro: S-meter e quanto il segnale sta sopra il rumore. */
@Composable
private fun Margin(radio: LiveRadio, state: LiveState) {
    // Il margine cambia con le righe: si legge il contatore per rifare il testo.
    radio.panorama.frame
    val palette = LocalPalette.current
    val margin = radio.panorama.marginDb
    val words = when {
        margin == null -> ""
        margin >= 6 -> stringResource(R.string.ios_live_pan_over_noise, margin.roundToInt())
        else -> stringResource(R.string.ios_live_pan_noise_only)
    }
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(6.dp)).background(palette.instrument).padding(horizontal = 6.dp, vertical = 1.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        state.signalDbm?.let { Label(SignalScale.label(it), palette.lcd, 11.sp, bold = true, mono = true) }
        Label(words, palette.onInstrument.copy(alpha = 0.85f), 11.sp, mono = true)
    }
}

/** Le letture di una radio vera: da dove si ascolta, quanto arriva forte, come si demodula. */
@Composable
private fun Readings(state: LiveState, band: LiveBand, onReceiver: () -> Unit) {
    val none = "--"
    val pass = KiwiFrame.passband(state.tuning)
    val cells = buildList {
        add(
            DialReading(
                stringResource(R.string.ios_live_receiver), state.receiver?.shortName ?: none,
                onClick = onReceiver.takeIf { state.candidates.isNotEmpty() }
            )
        )
        add(DialReading(stringResource(R.string.ios_live_info_distance), state.distanceKm?.let { stringResource(R.string.live_km, it) } ?: none))
        add(
            DialReading(
                stringResource(R.string.ios_live_info_signal),
                state.signalDbm?.let { "${SignalScale.label(it)} ${it.roundToInt()} dBm" } ?: none,
                lit = state.squelchOpen
            )
        )
        add(
            DialReading(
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
            add(DialReading(stringResource(R.string.ios_live_info_squelch), squelch, lit = state.squelchOpen))
        } else {
            add(DialReading(stringResource(R.string.live_utc), utcNow()))
        }
        add(freeTimeReading(state.freeSecondsLeft))
    }
    DialReadings(cells)
}

/** I minuti gratis che restano oggi, o PRO. */
@Composable
internal fun freeTimeReading(left: Int?): DialReading =
    if (left == null) DialReading(stringResource(R.string.ios_live_info_listening), stringResource(R.string.live_pro_badge), lit = true)
    else DialReading(stringResource(R.string.ios_live_info_free), "%d:%02d".format(left / 60, left % 60), lit = left < 60)

@Composable
internal fun utcNow(): String {
    val time by produceState("") {
        val format = DateTimeFormatter.ofPattern("HH:mm")
        while (true) {
            value = ZonedDateTime.now(ZoneOffset.UTC).format(format)
            delay(15_000)
        }
    }
    return time
}

/** Che cosa si sta ricevendo, o lo stato del collegamento. */
@Composable
private fun Listening(state: LiveState) {
    val online = state.link == LinkState.Online && !state.outOfFreeTime
    val text = when {
        !online -> statusText(state)
        state.scanning && state.scanHolding -> stringResource(R.string.ios_live_scan_holding)
        state.scanning -> stringResource(R.string.ios_live_scan_searching)
        state.band == LiveBand.CB && state.squelchOn && !state.squelchOpen -> stringResource(R.string.ios_live_cb_quiet)
        else -> stringResource(R.string.ios_reception_in_progress)
    }
    StatusLine(text, statusColor(state), R.drawable.ic_ui_volume_up.takeIf { online })
}

/** CB: parte (canali o DX), modo, squelch e sintonia fine. */
@Composable
private fun CbKeys(radio: LiveRadio, state: LiveState) {
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        val section = if (CitizensBand.isDx(state.tuning.hz)) R.string.live_ch_section else R.string.live_dx
        val key = Modifier.weight(1f)
        PillKey(stringResource(section), stringResource(R.string.ios_live_cb_section), key, 40.dp, onClick = radio::toggleCBSection)
        PillKey(state.tuning.emission.name, stringResource(R.string.ios_live_cb_mode), key, 40.dp, onClick = radio::cycleCBMode)
        PillKey(
            stringResource(R.string.live_sql), stringResource(R.string.ios_live_cb_squelch), key, 40.dp,
            lit = state.squelchOn, onClick = radio::toggleSquelch
        )
        PillKey(stringResource(R.string.live_k_down), stringResource(R.string.ios_live_tune_down), key, 40.dp) { radio.nudge(-1) }
        PillKey(stringResource(R.string.live_k_up), stringResource(R.string.ios_live_tune_up), key, 40.dp) { radio.nudge(1) }
    }
}

@Composable
private fun MainKeys(radio: LiveRadio, state: LiveState, band: LiveBand, isPro: Boolean, onChannels: () -> Unit, onGuide: () -> Unit) = KeyRow(
    // In CB i tasti sono cinque: su un telefono stretto col rientro si toccano.
    inset = if (band == LiveBand.CB) 0.dp else 10.dp
) {
    RoundKey(R.drawable.ic_ui_list, stringResource(R.string.ios_live_channels), onChannels, size = 44.dp)
    if (band == LiveBand.HF) {
        PillKey(stringResource(R.string.live_khz_down), stringResource(R.string.ios_live_tune_down), Modifier.width(80.dp)) { radio.nudge(-1) }
        PillKey(stringResource(R.string.live_khz_up), stringResource(R.string.ios_live_tune_up), Modifier.width(80.dp)) { radio.nudge(1) }
    } else {
        PillKey(stringResource(R.string.live_ch_down), stringResource(R.string.ios_live_cb_prev), Modifier.width(60.dp)) { radio.step(-1) }
        PillKey(
            stringResource(R.string.live_scan_key), stringResource(R.string.ios_live_scan), Modifier.width(88.dp),
            lit = state.scanning,
            badge = stringResource(R.string.live_pro_badge).takeIf { !isPro && !LiveRadio.hasLivePass() },
            onClick = radio::toggleScan
        )
        PillKey(stringResource(R.string.live_ch_up), stringResource(R.string.ios_live_cb_next), Modifier.width(60.dp)) { radio.step(1) }
    }
    RoundKey(R.drawable.ic_ui_help, stringResource(R.string.band_guide_open), onGuide, size = 44.dp)
}

@Composable
internal fun ChannelRow(title: String, subtitle: String, selected: Boolean, onClick: () -> Unit) {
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
                        !state.hunting && i == state.hfIndex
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
        if (wrong) Label(stringResource(R.string.ios_live_cb_out_of_band), Lamp.red, 12.sp, lines = 3)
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
        containerColor = MaterialTheme.colorScheme.surface,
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
