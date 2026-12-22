package com.immaginet.talky.contact

import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.widget.Toast
import androidx.annotation.StringRes
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import androidx.core.net.toUri
import com.immaginet.talky.BuildConfig
import com.immaginet.talky.R
import com.immaginet.talky.ui.LinkRow
import com.immaginet.talky.ui.SectionTitle
import com.immaginet.talky.ui.TalkyCard
import com.immaginet.talky.ui.openLink
import com.immaginet.talky.ui.theme.LocalPalette
import java.util.Locale

private enum class Topic(
    @param:StringRes val title: Int,
    @param:StringRes val subject: Int,
    @param:StringRes val prompt: Int
) {
    Bug(R.string.ios_contact_bug, R.string.ios_contact_subject_bug, R.string.ios_contact_note_bug),
    Idea(R.string.ios_contact_idea, R.string.ios_contact_subject_idea, R.string.ios_contact_note_idea),
    Chat(R.string.ios_contact_chat, R.string.ios_contact_subject_chat, R.string.ios_contact_note_chat)
}

/** Sotto questa lunghezza "Invia" resta spento: "Hey" non dice niente. */
private const val MINIMUM_NOTE = 10

private const val ADDRESS = "andreapiani.dev@gmail.com"

private val appVersion get() = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})"

private fun mailBody(note: String, isPro: Boolean): String =
    "${note.trim()}\n\n---\nTalky $appVersion · Android ${Build.VERSION.RELEASE} · " +
        "${Build.MANUFACTURER} ${Build.MODEL} · ${Locale.getDefault().toLanguageTag()} · " +
        if (isPro) "Pro" else "Free"

private fun writeMail(context: Context, topic: Topic, note: String, isPro: Boolean) {
    val subject = "Talky $appVersion: ${context.getString(topic.subject)}"
    val body = mailBody(note, isPro)
    val uri = "mailto:$ADDRESS?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}".toUri()
    try {
        context.startActivity(Intent(Intent.ACTION_SENDTO, uri))
    } catch (e: ActivityNotFoundException) {
        // Nessuna app di posta: negli appunti finiscono indirizzo e messaggio,
        // cosi' quello che ha scritto non va perso.
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        clipboard?.setPrimaryClip(ClipData.newPlainText("Talky", "$ADDRESS\n\n$body"))
        Toast.makeText(context, context.getString(R.string.ios_contact_no_mail_body, ADDRESS), Toast.LENGTH_LONG).show()
    }
}

// Fuori da Google Play la scheda non esiste e la voce porterebbe a una pagina
// "elemento non trovato": la si mostra solo a chi ha installato dallo Store.
private fun cameFromPlay(context: Context): Boolean =
    runCatching {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName
        } else {
            @Suppress("DEPRECATION")
            context.packageManager.getInstallerPackageName(context.packageName)
        }
    }.getOrNull() == "com.android.vending"

/**
 * "Scrivimi", come su iPhone: problema, idea o due righe verso la mail di
 * Andrea. Chi scrive invece di lasciare una stella e' un utente che si puo'
 * ancora aiutare. In fondo alla mail ci sono versione, Android e modello,
 * visibili prima dell'invio.
 *
 * Il messaggio si scrive nel dialogo e la mail si apre gia' con il testo:
 * aprendola vuota sembrava pronta e arrivavano mail con i soli dati tecnici.
 */
@Composable
fun ContactSection(isPro: Boolean) {
    val context = LocalContext.current
    var topic by rememberSaveable { mutableStateOf<Topic?>(null) }
    var note by rememberSaveable { mutableStateOf("") }

    TalkyCard {
        SectionTitle(stringResource(R.string.ios_contact_title))
        Text(stringResource(R.string.ios_contact_subtitle), color = LocalPalette.current.textSecondary)
        Column {
            Topic.entries.forEach { entry ->
                LinkRow(stringResource(entry.title), onClick = { topic = entry })
            }
            if (cameFromPlay(context)) {
                LinkRow(
                    stringResource(R.string.contact_rate),
                    onClick = { context.openLink("market://details?id=${context.packageName}") }
                )
            }
        }
    }

    val writing = topic ?: return
    val ready = note.trim().length >= MINIMUM_NOTE
    AlertDialog(
        onDismissRequest = { topic = null },
        title = { Text(stringResource(writing.title)) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = note,
                    onValueChange = { note = it },
                    placeholder = { Text(stringResource(writing.prompt)) },
                    minLines = 5,
                    modifier = Modifier.fillMaxWidth().heightIn(min = 140.dp)
                )
                if (!ready) Text(stringResource(R.string.ios_contact_note_short))
            }
        },
        confirmButton = {
            TextButton(
                onClick = {
                    writeMail(context, writing, note, isPro)
                    topic = null
                    note = ""
                },
                enabled = ready
            ) { Text(stringResource(R.string.ios_contact_send)) }
        },
        dismissButton = {
            TextButton(onClick = { topic = null }) { Text(stringResource(R.string.ios_cancel)) }
        }
    )
}
