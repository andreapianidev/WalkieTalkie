package com.immaginet.talky.live.rooms

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LifecycleEventEffect
import com.immaginet.talky.R
import com.immaginet.talky.ui.Lamp
import com.immaginet.talky.ui.holdToTalk
import com.immaginet.talky.ui.theme.LocalPalette

/** Passa alla paywall la richiesta di Pro e la consuma. */
@Composable
internal fun ProPromptEffect(rooms: Rooms, prompt: String?, onNeedPro: (String) -> Unit) {
    LaunchedEffect(prompt) {
        if (prompt != null) {
            rooms.proShown()
            onNeedPro(prompt)
        }
    }
}

@Composable
internal fun AccentButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val palette = LocalPalette.current
    Button(
        onClick, modifier, enabled = enabled,
        colors = ButtonDefaults.buttonColors(containerColor = palette.accent, contentColor = palette.background)
    ) { Text(text, fontWeight = FontWeight.SemiBold) }
}

@Composable
internal fun statusText(state: RoomsState): String = when {
    state.outOfFreeTime && state.room == null -> stringResource(R.string.ios_live_free_time_up)
    state.scouting && state.room == null && state.servers.isEmpty() -> stringResource(R.string.ios_live_scouting)
    state.room == null && state.chosen == null && state.problem == null && state.servers.isNotEmpty() -> stringResource(R.string.ios_live_poc_pick)
    state.talker != null -> stringResource(R.string.ios_live_speaking, state.talker)
    state.link == LinkState.ONLINE -> state.audience?.let { stringResource(R.string.ios_live_listeners, it) }
        ?: stringResource(R.string.ios_live_online)
    state.problem != null -> stringResource(
        when (state.problem) {
            LiveProblem.FULL -> R.string.ios_live_problem_full_poc
            LiveProblem.REFUSED, LiveProblem.NEEDS_CERTIFICATE -> R.string.ios_live_problem_refused
            LiveProblem.DOWN -> R.string.ios_live_problem_no_channels
            LiveProblem.CLOSED -> R.string.ios_live_problem_closed
            LiveProblem.TIMEOUT -> R.string.ios_live_problem_timeout
        }
    )
    else -> stringResource(R.string.ios_live_connecting)
}

/** Tasto da tenere premuto, invito e sicurezza del canale o della stanza collegata. */
@Composable
internal fun TalkControls(rooms: Rooms, state: RoomsState, compact: Boolean, onOpenNotes: () -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    var showRules by rememberSaveable { mutableStateOf(false) }
    var reported by rememberSaveable { mutableStateOf<String?>(null) }
    var reportedServer by rememberSaveable { mutableStateOf("") }
    val askMic = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (!granted) rooms.micRefused()
    }
    // Con l'app non piu' davanti il dito non c'e': il microfono non resta acceso.
    LifecycleEventEffect(Lifecycle.Event.ON_PAUSE) { rooms.stopTalking() }

    // Regole e nome appena dentro la stanza: cosi' la prima pressione parla davvero.
    val entered = state.room != null && state.link == LinkState.ONLINE
    LaunchedEffect(entered) { if (entered && !rooms.manners.rulesAccepted) showRules = true }

    if (state.link == LinkState.ONLINE) {
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            if (state.canTalk) {
                TalkButton(state.talking, compact, onRelease = rooms::stopTalking) {
                    when {
                        !rooms.manners.rulesAccepted -> showRules = true
                        !rooms.hasMicPermission() -> askMic.launch(Manifest.permission.RECORD_AUDIO)
                        else -> rooms.startTalking()
                    }
                }
            } else {
                Text(stringResource(R.string.ios_mumble_listen_only), color = palette.textSecondary, fontSize = 12.sp)
            }
            if (state.micDenied) {
                TextButton({ openAppSettings(context) }) {
                    Text(stringResource(R.string.ios_mumble_mic_denied), color = Lamp.orange, fontSize = 12.sp)
                }
            }
            // Da soli, e senza niente da rileggere, i messaggi non servono: prima viene l'invito.
            if (state.room != null && state.inRoom && (state.audience != 0 || state.notes.isNotEmpty())) {
                RoomChatButton(state) { if (rooms.manners.rulesAccepted) onOpenNotes() else showRules = true }
            }
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.CenterVertically) {
                state.room?.let { room ->
                    Text(room.display, color = palette.textSecondary, fontSize = 12.sp, fontFamily = FontFamily.Monospace)
                    TextButton({ invite(context, room) }) {
                        Text(stringResource(R.string.ios_room_invite), color = palette.text, fontSize = 12.sp)
                    }
                }
                SafetyMenu(
                    state, onMute = rooms::muteTalker,
                    onReport = { reason ->
                        reportedServer = state.chosen?.id.orEmpty()
                        rooms.report(reason)
                        reported = reason
                    },
                    onRules = { showRules = true }
                )
                if (state.room == null) {
                    TextButton(rooms::leaveServer) { Text(stringResource(R.string.ios_disconnect), color = palette.textSecondary, fontSize = 12.sp) }
                }
            }
        }
    }

    if (showRules) ReadingDirection { RulesDialog(rooms.manners, onClose = { showRules = false }) }
    reported?.let { reason ->
        AlertDialog(
            onDismissRequest = { reported = null },
            containerColor = MaterialTheme.colorScheme.surface,
            text = { Text(stringResource(R.string.ios_mumble_report_done), color = palette.text) },
            confirmButton = {
                TextButton({ reported = null }) { Text(stringResource(R.string.ios_ok), color = palette.accent) }
            },
            dismissButton = {
                TextButton({
                    mailReport(context, reportedServer, reason)
                    reported = null
                }) { Text(stringResource(R.string.ios_mumble_report_mail), color = palette.accent) }
            }
        )
    }
}

/** Il tasto da tenere premuto, nero col centro bianco e il microfono; rosso mentre si parla. */
@Composable
private fun TalkButton(talking: Boolean, compact: Boolean, onRelease: () -> Unit, onPress: () -> Unit) {
    val palette = LocalPalette.current
    val press by rememberUpdatedState(onPress)
    val release by rememberUpdatedState(onRelease)
    val label = stringResource(R.string.ios_mumble_hold_to_talk)
    val size = if (compact) 64.dp else 84.dp
    DisposableEffect(Unit) { onDispose { release() } }
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Box(
            Modifier
                .size(size)
                .background(if (talking) Lamp.red else palette.instrument, CircleShape)
                .holdToTalk({ press() }, { release() })
                .semantics {
                    contentDescription = label
                    role = Role.Button
                }
                .padding(6.dp)
                .background(palette.onInstrument, CircleShape),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                painterResource(R.drawable.ic_ui_mic), null, Modifier.size(if (compact) 26.dp else 34.dp),
                if (talking) Lamp.red else palette.instrument
            )
        }
        Text(
            stringResource(if (talking) R.string.ios_mumble_talking else R.string.ios_mumble_hold_to_talk),
            color = if (talking) Lamp.red else palette.textSecondary, fontSize = 11.sp, lineHeight = 14.sp,
            fontWeight = FontWeight.SemiBold, textAlign = TextAlign.Center
        )
    }
}

/**
 * Sempre raggiungibile mentre si e' in un canale: chi e' disturbato silenzia e segnala senza
 * cercare. La stanza e' su un server di Talky: li' restano silenzia e regole.
 */
@Composable
private fun SafetyMenu(state: RoomsState, onMute: () -> Unit, onReport: (String) -> Unit, onRules: () -> Unit) {
    val palette = LocalPalette.current
    var open by remember { mutableStateOf(false) }
    Box {
        TextButton({ open = true }) { Text(stringResource(R.string.ios_mumble_safety), color = palette.textSecondary, fontSize = 12.sp) }
        DropdownMenu(open, onDismissRequest = { open = false }) {
            state.talker?.let { talker ->
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.ios_mumble_mute_user, talker)) },
                    onClick = {
                        open = false
                        onMute()
                    }
                )
            }
            if (state.room == null) {
                Text(stringResource(R.string.ios_mumble_report), Modifier.padding(horizontal = 12.dp), fontSize = 12.sp)
                listOf(
                    "abuse" to R.string.ios_mumble_report_reason_abuse,
                    "sexual" to R.string.ios_mumble_report_reason_sexual,
                    "spam" to R.string.ios_mumble_report_reason_spam
                ).forEach { (reason, label) ->
                    DropdownMenuItem(
                        text = { Text(stringResource(label)) },
                        onClick = {
                            open = false
                            onReport(reason)
                        }
                    )
                }
                HorizontalDivider()
            }
            DropdownMenuItem(
                text = { Text(stringResource(R.string.ios_mumble_rules_title)) },
                onClick = {
                    open = false
                    onRules()
                }
            )
        }
    }
}

/** Le regole del POC e il nome nei canali. Si accettano una volta. */
@Composable
private fun RulesDialog(manners: MumbleManners, onClose: () -> Unit) {
    val palette = LocalPalette.current
    var nickname by rememberSaveable { mutableStateOf(manners.nickname) }
    AlertDialog(
        onDismissRequest = onClose,
        containerColor = MaterialTheme.colorScheme.surface,
        title = { Text(stringResource(R.string.ios_mumble_rules_title), color = palette.text) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                Text(stringResource(R.string.ios_mumble_rules_body), color = palette.text)
                OutlinedTextField(
                    nickname, { nickname = it }, singleLine = true,
                    label = { Text(stringResource(R.string.ios_mumble_rules_name)) },
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false
                    ),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = palette.text, unfocusedTextColor = palette.text,
                        focusedBorderColor = palette.accent, focusedLabelColor = palette.accent,
                        unfocusedLabelColor = palette.textSecondary
                    )
                )
            }
        },
        confirmButton = {
            TextButton({
                manners.nickname = nickname
                manners.rulesAccepted = true
                onClose()
            }) { Text(stringResource(R.string.ios_mumble_rules_accept), color = palette.accent) }
        },
        dismissButton = {
            TextButton(onClose) { Text(stringResource(R.string.ios_cancel), color = palette.textSecondary) }
        }
    )
}

private fun openAppSettings(context: Context) = context.startActivity(
    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", context.packageName, null))
)

/** La segnalazione a chi gestisce Talky: una mail gia' scritta. [quote] e' il messaggio di cui ci si lamenta. */
internal fun mailReport(context: Context, server: String, reason: String, quote: String = "") {
    val version = context.packageManager.getPackageInfo(context.packageName, 0).versionName.orEmpty()
    val query = "subject=" + Uri.encode("Talky POC report: $reason") +
        "&body=" + Uri.encode("server: $server\nreason: $reason\napp: $version\n\n" + if (quote.isEmpty()) "" else "$quote\n\n")
    val mail = Intent(Intent.ACTION_SENDTO, "mailto:${MumbleManners.REPORT_ADDRESS}?$query".toUri())
    try {
        context.startActivity(mail)
    } catch (_: ActivityNotFoundException) {
        // Nessuna app di posta: la segnalazione resta registrata comunque.
    }
}
