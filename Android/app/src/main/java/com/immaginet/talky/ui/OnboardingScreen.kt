package com.immaginet.talky.ui

import android.Manifest
import android.content.Context
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.Canvas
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.core.content.edit
import com.immaginet.talky.R
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.pairing.InviteScreen
import com.immaginet.talky.settings.StartPath
import com.immaginet.talky.settings.TalkySettings
import com.immaginet.talky.settings.WhatsNew
import com.immaginet.talky.ui.theme.LocalPalette
import com.immaginet.talky.walkiePermissions
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.sin

// Le stesse preferenze di prima: chi aggiorna non deve rivedere l'onboarding.
private const val PREFS_NAME = "talky_prefs"
private const val KEY_SEEN_ONBOARDING = "has_seen_onboarding"

fun hasSeenOnboarding(context: Context): Boolean =
    context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        .getBoolean(KEY_SEEN_ONBOARDING, false)

private fun markOnboardingSeen(context: Context) {
    context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit { putBoolean(KEY_SEEN_ONBOARDING, true) }
}

private class Note(@param:StringRes val text: Int, val tag: String? = null)

private class Page(
    @param:DrawableRes val icon: Int,
    @param:StringRes val title: Int,
    @param:StringRes val body: Int? = null,
    val notes: List<Note> = emptyList(),
    val spectrum: Boolean = false
)

// Le pagine di iOS: la radio dal vivo prima del walkie,
// e subito la verita' sul walkie, che parla solo con chi ha Talky.
private val pages = listOf(
    Page(R.drawable.ic_ui_antenna, R.string.ui_ob_p1_title, R.string.ios_onboarding_p1_subtitle),
    Page(
        R.drawable.ic_ui_phone, R.string.ios_onboarding_two_talky_title, R.string.ios_onboarding_two_talky_body,
        listOf(Note(R.string.ui_ob_two_talky_wifi), Note(R.string.ios_onboarding_p2_range_caveat))
    ),
    Page(R.drawable.ic_ui_talk, R.string.family_title, R.string.family_body, listOf(Note(R.string.family_free))),
    Page(
        R.drawable.ic_ui_antenna, R.string.ios_onboarding_live_title, R.string.ios_onboarding_live_subtitle,
        listOf(
            Note(R.string.ios_onboarding_live_hf, "HF"),
            Note(R.string.ios_onboarding_live_cb, "CB"),
            Note(R.string.ios_onboarding_live_poc, "POC")
        ),
        spectrum = true
    ),
    Page(
        R.drawable.ic_ui_play, R.string.ios_onboarding_radio_mode_title, R.string.ios_onboarding_radio_mode_body,
        listOf(Note(R.string.ios_onboarding_radio_mode_streaming_note))
    ),
    Page(
        R.drawable.ic_ui_widgets, R.string.ios_onboarding_widgets_title, R.string.ui_ob_widgets_subtitle,
        listOf(
            Note(R.string.ios_onboarding_widgets_channel),
            Note(R.string.ios_onboarding_widgets_propagation),
            Note(R.string.ios_onboarding_widgets_sun)
        )
    ),
    Page(
        R.drawable.ic_ui_mic, R.string.ios_onboarding_p3_ptt_title, R.string.ios_onboarding_p3_ptt_body,
        listOf(Note(R.string.ios_onboarding_p3_ptt_rule))
    ),
    Page(
        R.drawable.ic_ui_talk, R.string.ios_onboarding_p4_frequency_title, R.string.ios_onboarding_p4_frequency_analogy,
        listOf(Note(R.string.ui_ob_channel_keys), Note(R.string.ios_onboarding_p4_private_channels_teaser))
    ),
    Page(
        R.drawable.ic_ui_check, R.string.ios_onboarding_p5_steps_title,
        notes = listOf(
            Note(R.string.ios_onboarding_p5_step1, "1"),
            Note(R.string.ui_ob_step_wait, "2"),
            Note(R.string.ios_onboarding_p5_step3, "3")
        )
    )
)

/** Minuti al giorno di ascolto gratuito dal vivo, come FreeListening su iOS. */
private const val FREE_LIVE_MINUTES = 5

private enum class Step { PAGES, PERMISSION, START }

@Composable
fun OnboardingScreen(settings: TalkySettings, onFinish: () -> Unit) {
    val context = LocalContext.current
    var step by rememberSaveable { mutableStateOf(Step.PAGES) }
    var page by rememberSaveable { mutableIntStateOf(0) }
    var inviting by rememberSaveable { mutableStateOf(false) }

    if (inviting) {
        BackHandler { inviting = false }
        InviteScreen(onClose = { inviting = false })
        return
    }

    when (step) {
        Step.PAGES -> {
            BackHandler(enabled = page > 0) { page-- }
            LaunchedEffect(page) { FirebaseManager.trackEvent("onboarding_page_view", mapOf("page_index" to page)) }
            Pages(
                page = page,
                onBack = { page-- },
                onSkip = {
                    FirebaseManager.trackEvent("onboarding_skip", mapOf("page_index" to page))
                    step = Step.PERMISSION
                },
                onNext = { if (page < pages.lastIndex) page++ else step = Step.PERMISSION },
                onInvite = { inviting = true }
            )
        }
        Step.PERMISSION -> PermissionStep(onDone = { step = Step.START })
        Step.START -> StartStep { path ->
            settings.startPath = path
            // Chi installa adesso ha appena visto tutto: le novita' sono per chi aggiorna.
            settings.seenNotesVersion = WhatsNew.NOTES_VERSION
            markOnboardingSeen(context)
            FirebaseManager.once(context, "first_onboarding_complete")
            FirebaseManager.trackEvent("onboarding_path", mapOf("path" to path.id))
            onFinish()
        }
    }
}

@Composable
private fun Pages(page: Int, onBack: () -> Unit, onSkip: () -> Unit, onNext: () -> Unit, onInvite: () -> Unit) {
    val palette = LocalPalette.current
    val current = pages[page]
    Column(Modifier.fillMaxSize().padding(horizontal = 24.dp, vertical = 16.dp), horizontalAlignment = Alignment.CenterHorizontally) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            pages.indices.forEach { index ->
                Box(
                    Modifier
                        .height(8.dp)
                        .width(if (index == page) 24.dp else 8.dp)
                        .clip(RoundedCornerShape(50))
                        .background(palette.text.copy(alpha = if (index <= page) 1f else 0.25f))
                )
            }
        }
        // Ogni pagina scorre: sugli schermi corti il testo tagliato e' gia' costato stelle.
        key(page) {
            Column(
                Modifier.weight(1f).widthIn(max = 560.dp).fillMaxWidth().verticalScroll(rememberScrollState()).padding(vertical = 20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(18.dp)
            ) {
                Icon(painterResource(current.icon), null, tint = palette.text, modifier = Modifier.size(72.dp))
                Text(
                    stringResource(current.title),
                    color = palette.text,
                    style = MaterialTheme.typography.headlineMedium,
                    fontWeight = FontWeight.Bold,
                    textAlign = TextAlign.Center
                )
                current.body?.let {
                    Text(stringResource(it), color = palette.text, style = MaterialTheme.typography.bodyLarge, textAlign = TextAlign.Center)
                }
                if (current.spectrum) SpectrumSketch()
                current.notes.forEach { NoteRow(it) }
                if (current.spectrum) {
                    Text(
                        stringResource(R.string.ios_onboarding_live_note, FREE_LIVE_MINUTES),
                        color = palette.textSecondary,
                        style = MaterialTheme.typography.bodySmall,
                        textAlign = TextAlign.Center
                    )
                }
                if (current.title == R.string.ios_onboarding_two_talky_title) {
                    OutlinedButton(onClick = onInvite) { Text(stringResource(R.string.ios_invite_button)) }
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            TextButton(onClick = if (page > 0) onBack else onSkip) {
                Text(stringResource(if (page > 0) R.string.ios_onboarding_back else R.string.ios_onboarding_skip))
            }
            Button(onClick = onNext) {
                Text(
                    stringResource(
                        if (page < pages.lastIndex) R.string.ios_onboarding_continue else R.string.ios_onboarding_get_started
                    ),
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
    }
}

@Composable
private fun NoteRow(note: Note) {
    val palette = LocalPalette.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        if (note.tag == null) {
            Box(Modifier.padding(top = 8.dp).size(8.dp).clip(RoundedCornerShape(50)).background(palette.text))
        } else {
            Text(
                note.tag,
                modifier = Modifier
                    .width(44.dp)
                    .clip(RoundedCornerShape(7.dp))
                    .background(palette.instrument)
                    .padding(vertical = 2.dp),
                color = palette.lcd,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center
            )
        }
        Text(stringResource(note.text), color = palette.text, modifier = Modifier.weight(1f))
    }
}

/** Un disegno di spettro e cascata, non un segnale vero: qui non ci si collega a niente. */
@Composable
private fun SpectrumSketch() {
    val palette = LocalPalette.current
    Canvas(Modifier.fillMaxWidth().height(80.dp).clip(RoundedCornerShape(12.dp)).background(palette.instrument)) {
        val split = size.height * 0.38f
        val rows = 14
        val rowHeight = (size.height - split) / rows
        fun level(x: Float, row: Int): Float {
            val noise = (sin(x * 61 + row * 1.7f) + sin(x * 23 + row * 0.9f)) * 0.08f
            val peaks = max(0f, 1 - abs(x - 0.32f) * 40) + max(0f, 1 - abs(x - 0.61f) * 40)
            return (0.2f + noise + peaks * 0.7f).coerceIn(0f, 1f)
        }
        val step = 3.dp.toPx()
        var x = 0f
        while (x < size.width) {
            val at = x / size.width
            repeat(rows) { row ->
                drawRect(palette.lcd, Offset(x, split + row * rowHeight), Size(step, rowHeight), alpha = level(at, row) * 0.9f)
            }
            drawLine(
                palette.lcd,
                Offset(x, split - 4 - level(at, 0) * (split - 8)),
                Offset(x + step, split - 4 - level((x + step) / size.width, 0) * (split - 8)),
                strokeWidth = 1.5.dp.toPx()
            )
            x += step
        }
    }
}

/**
 * Il messaggio prima delle domande di sistema. Il bottone dice "Continua" e porta
 * sempre alla richiesta, qualunque sia poi la risposta. Le notifiche si chiedono
 * dopo il primo uso riuscito, quando si capisce a cosa servono.
 */
@Composable
private fun PermissionStep(onDone: () -> Unit) {
    val palette = LocalPalette.current
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { results ->
        results[Manifest.permission.RECORD_AUDIO]?.let { granted ->
            FirebaseManager.trackEvent(if (granted) "permission_mic_granted" else "permission_mic_denied")
        }
        onDone()
    }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).wrapContentWidth().widthIn(max = 560.dp).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(20.dp)
    ) {
        Icon(painterResource(R.drawable.ic_ui_mic), null, tint = palette.text, modifier = Modifier.size(72.dp))
        Text(
            stringResource(if (walkiePermissions.size > 1) R.string.ui_ob_permission_title else R.string.ios_onboarding_microphone_permission),
            color = palette.text,
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center
        )
        Text(stringResource(R.string.ios_onboarding_mic_description), color = palette.text, textAlign = TextAlign.Center)
        TalkyCard {
            SectionTitle(stringResource(R.string.ios_onboarding_microphone_permission))
            Text(stringResource(R.string.ios_onboarding_permission_mic_why), color = palette.textSecondary)
            if (walkiePermissions.size > 1) {
                SectionTitle(stringResource(R.string.ui_ob_nearby))
                Text(stringResource(R.string.ui_ob_nearby_why), color = palette.textSecondary)
            }
        }
        Button(
            onClick = {
                launcher.launch(walkiePermissions)
            },
            modifier = Modifier.fillMaxWidth()
        ) { Text(stringResource(R.string.ios_onboarding_continue), fontWeight = FontWeight.SemiBold) }
    }
}

/** Le due strade, dopo le domande di sistema: da dove si comincia. */
@Composable
private fun StartStep(onChoose: (StartPath) -> Unit) {
    val palette = LocalPalette.current
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).wrapContentWidth().widthIn(max = 560.dp).padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        Text(
            stringResource(R.string.ios_onboarding_start_title),
            color = palette.text,
            style = MaterialTheme.typography.headlineMedium,
            fontWeight = FontWeight.Bold,
            textAlign = TextAlign.Center
        )
        TalkyCard {
            LinkRow(
                stringResource(R.string.ios_onboarding_start_friend),
                subtitle = stringResource(R.string.ios_onboarding_start_friend_detail),
                onClick = { onChoose(StartPath.FRIEND) }
            )
        }
        TalkyCard {
            LinkRow(
                stringResource(R.string.ios_onboarding_start_solo),
                subtitle = stringResource(R.string.ios_onboarding_start_solo_detail),
                onClick = { onChoose(StartPath.SOLO) }
            )
        }
    }
}
