package com.immaginet.talky.pro

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import androidx.core.net.toUri
import com.immaginet.talky.BuildConfig
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.ui.theme.LocalPalette
import java.util.Locale

/**
 * A chi ha spento il rinnovo si chiede una volta perche' se ne va. Su iPhone
 * c'e' anche l'annuale a meta' prezzo: su Google Play quell'offerta non
 * esiste, quindi non si promette.
 */
data class LeavingMemory(val askedToken: String? = null, val askedAtMs: Long? = null)

object LeavingRules {
    const val PAUSE_MS = 7L * 24 * 60 * 60 * 1000

    fun shouldAsk(
        subscription: ActiveSubscription?,
        hasLifetime: Boolean,
        firstSession: Boolean,
        busy: Boolean,
        memory: LeavingMemory,
        nowMs: Long
    ): Boolean {
        if (subscription == null || subscription.autoRenewing) return false
        if (hasLifetime || firstSession || busy) return false
        if (memory.askedToken == subscription.token) return false
        val last = memory.askedAtMs ?: return true
        return nowMs - last >= PAUSE_MS
    }

    /** Se il rinnovo viene riacceso, un'altra disdetta e' un'altra domanda. */
    fun renewed(subscription: ActiveSubscription?, memory: LeavingMemory): LeavingMemory =
        if (subscription != null && subscription.autoRenewing && subscription.token == memory.askedToken) {
            memory.copy(askedToken = null)
        } else {
            memory
        }
}

private const val PREFS = "talky_pro"
private const val ASKED_TOKEN = "leaving_token"
private const val ASKED_AT = "leaving_asked_at"
private const val ADDRESS = "andreapiani.dev@gmail.com"

private enum class Reason(val text: Int) {
    PRICE(R.string.resta_why_price),
    RARELY(R.string.resta_why_rarely),
    NOBODY(R.string.resta_why_nobody),
    BROKEN(R.string.resta_why_broken),
    ONCE(R.string.resta_why_once),
    OTHER(R.string.resta_why_other)
}

/** Da montare una volta nella radice: compare da sola quando tocca. */
@Composable
fun LeavingProPrompt() {
    val context = LocalContext.current
    val palette = LocalPalette.current
    val shop by ProStore.shop.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    var asking by rememberSaveable { mutableStateOf(false) }
    var reason by rememberSaveable { mutableStateOf<Reason?>(null) }
    var story by rememberSaveable { mutableStateOf("") }
    var weekly by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(shop.subscription) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val stored = LeavingMemory(
            askedToken = prefs.getString(ASKED_TOKEN, null),
            askedAtMs = if (prefs.contains(ASKED_AT)) prefs.getLong(ASKED_AT, 0) else null
        )
        val memory = LeavingRules.renewed(shop.subscription, stored)
        if (memory != stored) prefs.edit { remove(ASKED_TOKEN) }
        val now = System.currentTimeMillis()
        val ask = LeavingRules.shouldAsk(
            shop.subscription, ownership.hasLifetime,
            firstSession = PaywallGate.memory.sessions < 2,
            busy = PaywallGate.talking || AdManager.paywallVisible,
            memory = memory, nowMs = now
        )
        val subscription = shop.subscription
        if (ask && subscription != null) {
            prefs.edit {
                putString(ASKED_TOKEN, subscription.token)
                putLong(ASKED_AT, now)
            }
            weekly = subscription.offer == Offer.WEEKLY
            asking = true
            FirebaseManager.trackEvent("retention_reason_asked")
        }
    }
    if (!asking) return

    val title = stringResource(R.string.resta_why_title)
    val chosen = reason?.let { stringResource(it.text) }
    val sendable = reason != null && (reason != Reason.OTHER || story.trim().length >= 3)

    AlertDialog(
        onDismissRequest = { asking = false },
        containerColor = MaterialTheme.colorScheme.surface,
        title = { Text(title, color = palette.text) },
        text = {
            Column(Modifier.verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(stringResource(R.string.resta_why_subtitle), color = palette.textSecondary)
                Reason.entries.forEach { entry ->
                    Row(
                        Modifier.fillMaxWidth()
                            .selectable(selected = reason == entry, role = Role.RadioButton) { reason = entry }
                            .padding(vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        RadioButton(
                            selected = reason == entry,
                            onClick = null,
                            colors = RadioButtonDefaults.colors(selectedColor = palette.accent, unselectedColor = palette.textSecondary)
                        )
                        Text(stringResource(entry.text), color = palette.text)
                    }
                }
                OutlinedTextField(
                    value = story,
                    onValueChange = { story = it },
                    placeholder = { Text(stringResource(R.string.resta_why_placeholder)) },
                    minLines = 3,
                    modifier = Modifier.fillMaxWidth(),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = palette.text,
                        unfocusedTextColor = palette.text,
                        focusedBorderColor = palette.accent,
                        cursorColor = palette.accent
                    )
                )
                Text(stringResource(R.string.resta_why_note), color = palette.textSecondary, fontSize = 12.sp)
            }
        },
        confirmButton = {
            TextButton(
                enabled = sendable,
                onClick = {
                    val picked = reason ?: return@TextButton
                    val plan = if (weekly) "weekly" else "yearly"
                    val note = listOfNotNull(chosen, story.trim().ifEmpty { null }, "[${picked.name.lowercase()}, $plan]")
                    sendReason(context, title, note.joinToString("\n\n"))
                    FirebaseManager.trackEvent("retention_reason_sent", mapOf("reason" to picked.name.lowercase()))
                    asking = false
                }
            ) { Text(stringResource(R.string.resta_why_send), color = if (sendable) palette.accent else palette.textSecondary) }
        },
        dismissButton = {
            TextButton(onClick = { asking = false }) {
                Text(stringResource(R.string.resta_why_skip), color = palette.textSecondary)
            }
        }
    )
}

private fun sendReason(context: Context, title: String, note: String) {
    val subject = "Talky Pro ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}): $title"
    val body = "$note\n\n---\nAndroid ${Build.VERSION.RELEASE} · ${Build.MANUFACTURER} ${Build.MODEL} · " +
        Locale.getDefault().toLanguageTag()
    val uri = "mailto:$ADDRESS?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}".toUri()
    try {
        context.startActivity(Intent(Intent.ACTION_SENDTO, uri))
    } catch (e: ActivityNotFoundException) {
        // Nessuna app di posta: quello che ha scritto finisce negli appunti.
        context.getSystemService(ClipboardManager::class.java)
            ?.setPrimaryClip(ClipData.newPlainText("Talky", "$ADDRESS\n\n$body"))
        Toast.makeText(context, context.getString(R.string.ios_contact_no_mail_body, ADDRESS), Toast.LENGTH_LONG).show()
    }
}
