// creato da Andrea Piani - 10/11/26 - https://www.andreapiani.com - ContactDialog.kt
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
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import com.immaginet.talky.BuildConfig
import com.immaginet.talky.R
import java.util.Locale

/**
 * "Scrivimi", come su iPhone: problema, idea o due righe verso la mail di
 * Andrea. Chi scrive invece di lasciare una stella e' un utente che si puo'
 * ancora aiutare. In fondo alla mail ci sono versione, Android e modello,
 * visibili prima dell'invio, cosi' non serve chiederli dopo.
 *
 * Il messaggio si scrive nel dialogo e la mail si apre gia' con il testo:
 * aprendola vuota, con oggetto e destinatario messi, sembrava pronta e
 * arrivavano mail con i soli dati tecnici.
 */
private enum class Topic(
    @param:StringRes val title: Int,
    @param:StringRes val subject: Int,
    @param:StringRes val prompt: Int
) {
    Bug(R.string.contact_bug, R.string.contact_subject_bug, R.string.contact_note_bug),
    Idea(R.string.contact_idea, R.string.contact_subject_idea, R.string.contact_note_idea),
    Chat(R.string.contact_chat, R.string.contact_subject_chat, R.string.contact_note_chat)
}

/** Sotto questa lunghezza "Invia" resta spento: "Hey" non dice niente. */
private const val MINIMUM_NOTE = 10

private const val ADDRESS = "andreapiani.dev@gmail.com"

private val appVersion get() = "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})"

private fun mailBody(note: String): String =
    "${note.trim()}\n\n---\nTalky $appVersion · Android ${Build.VERSION.RELEASE} · " +
        "${Build.MANUFACTURER} ${Build.MODEL} · ${Locale.getDefault().toLanguageTag()}"

private fun writeMail(context: Context, topic: Topic, note: String) {
    val subject = "Talky $appVersion: ${context.getString(topic.subject)}"
    val body = mailBody(note)
    val uri = Uri.parse("mailto:$ADDRESS?subject=${Uri.encode(subject)}&body=${Uri.encode(body)}")
    try {
        context.startActivity(Intent(Intent.ACTION_SENDTO, uri))
    } catch (e: ActivityNotFoundException) {
        // Nessuna app di posta: negli appunti finiscono indirizzo e messaggio,
        // cosi' quello che ha scritto non va perso.
        val clipboard = context.getSystemService(ClipboardManager::class.java)
        clipboard?.setPrimaryClip(ClipData.newPlainText("Talky", "$ADDRESS\n\n$body"))
        Toast.makeText(context, context.getString(R.string.contact_no_mail_body, ADDRESS), Toast.LENGTH_LONG).show()
    }
}

// Fuori da Google Play la scheda non esiste e la voce porterebbe a una pagina
// "elemento non trovato": la si mostra solo a chi ha installato dallo Store.
private fun cameFromPlay(context: Context): Boolean =
    runCatching { context.packageManager.getInstallSourceInfo(context.packageName).installingPackageName }
        .getOrNull() == "com.android.vending"

internal fun openStorePage(context: Context) {
    val id = context.packageName
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=$id")))
    } catch (e: ActivityNotFoundException) {
        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/apps/details?id=$id")))
    }
}

@Composable
fun ContactDialog(onDismiss: () -> Unit) {
    val context = LocalContext.current
    var topic by rememberSaveable { mutableStateOf<Topic?>(null) }
    var note by rememberSaveable { mutableStateOf("") }
    val ready = note.trim().length >= MINIMUM_NOTE
    val accent = Color(0xFF6CFF7A)
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor = Color(0xFF0D1216),
        titleContentColor = Color(0xFFEAF4D3),
        textContentColor = Color(0xFF8FA889),
        title = { Text(stringResource(topic?.title ?: R.string.contact_title)) },
        text = {
            val writing = topic
            if (writing == null) {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(R.string.contact_subtitle))
                    Topic.entries.forEach { entry ->
                        TextButton(onClick = { topic = entry }, modifier = Modifier.fillMaxWidth()) {
                            Text(stringResource(entry.title), color = accent)
                        }
                    }
                    if (cameFromPlay(context)) {
                        TextButton(onClick = { openStorePage(context) }, modifier = Modifier.fillMaxWidth()) {
                            Text(stringResource(R.string.contact_rate), color = accent)
                        }
                    }
                }
            } else {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OutlinedTextField(
                        value = note,
                        onValueChange = { note = it },
                        placeholder = { Text(stringResource(writing.prompt)) },
                        minLines = 5,
                        modifier = Modifier.fillMaxWidth().heightIn(min = 140.dp),
                        colors = OutlinedTextFieldDefaults.colors(
                            focusedTextColor = Color(0xFFEAF4D3),
                            unfocusedTextColor = Color(0xFFEAF4D3),
                            focusedBorderColor = accent,
                            cursorColor = accent
                        )
                    )
                    if (!ready) Text(stringResource(R.string.contact_note_short))
                }
            }
        },
        confirmButton = {
            val writing = topic
            if (writing == null) {
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.contact_close)) }
            } else {
                TextButton(
                    onClick = {
                        writeMail(context, writing, note)
                        onDismiss()
                    },
                    enabled = ready
                ) { Text(stringResource(R.string.contact_send), color = if (ready) accent else Color.Gray) }
            }
        },
        dismissButton = {
            if (topic != null) {
                TextButton(onClick = { topic = null }) { Text(stringResource(R.string.contact_cancel)) }
            }
        }
    )
}
