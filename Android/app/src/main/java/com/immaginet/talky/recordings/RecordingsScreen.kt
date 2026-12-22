package com.immaginet.talky.recordings

import android.content.ClipData
import android.content.Context
import android.content.Intent
import android.media.MediaPlayer
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.immaginet.talky.R
import com.immaginet.talky.history.ago
import com.immaginet.talky.history.clock
import com.immaginet.talky.pairing.ProLock
import com.immaginet.talky.pairing.WalkieCard
import com.immaginet.talky.pairing.WalkiePage
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette

@Composable
fun RecordingsScreen(onClose: () -> Unit, onNeedPro: (String) -> Unit) {
    val context = LocalContext.current
    val shelf = remember { RecordingShelf.of(context) }
    val recordings by shelf.recordings.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    val palette = LocalPalette.current
    var confirming by rememberSaveable { mutableStateOf(false) }
    var playing by remember { mutableStateOf<Recording?>(null) }

    // Un player per volta, rilasciato quando si cambia o si esce.
    DisposableEffect(playing) {
        val player = playing?.let { recording ->
            runCatching {
                MediaPlayer().apply {
                    setDataSource(recording.file.path)
                    setOnCompletionListener { playing = null }
                    prepare()
                    start()
                }
            }.getOrNull()
        }
        onDispose { player?.release() }
    }

    WalkiePage(
        title = stringResource(R.string.ios_recordings_title),
        onClose = onClose,
        action = {
            if (ownership.isPro && recordings.isNotEmpty()) {
                TextButton(onClick = { confirming = true }) {
                    Text(stringResource(R.string.ios_recordings_delete_all), color = palette.accent)
                }
            }
        }
    ) {
        when {
            !ownership.isPro -> ProLock(
                stringResource(R.string.walkie_recordings_paywall),
                stringResource(R.string.ios_recordings_unlock_pro)
            ) { onNeedPro("recording_attempt") }
            recordings.isEmpty() -> Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(stringResource(R.string.ios_recordings_empty_title), color = palette.text, fontWeight = FontWeight.Bold)
                Text(stringResource(R.string.walkie_recordings_empty), color = palette.textSecondary)
            }
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(recordings, key = { it.timestamp }) { recording ->
                    WalkieCard {
                        Text(
                            stringResource(R.string.ios_recordings_own_transmission),
                            color = palette.text,
                            fontWeight = FontWeight.Bold
                        )
                        Text("${ago(recording.timestamp)} · ${clock(recording.seconds)}", color = palette.textSecondary)
                        Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                            val isPlaying = playing == recording
                            TextButton(onClick = { playing = if (isPlaying) null else recording }) {
                                Text(
                                    stringResource(if (isPlaying) R.string.walkie_stop else R.string.walkie_play),
                                    color = palette.accent
                                )
                            }
                            TextButton(onClick = { share(context, recording) }) {
                                Text(stringResource(R.string.walkie_share), color = palette.accent)
                            }
                            TextButton(onClick = {
                                if (isPlaying) playing = null
                                shelf.delete(recording)
                            }) {
                                Text(stringResource(R.string.ios_history_delete), color = MaterialTheme.colorScheme.error)
                            }
                        }
                    }
                }
                item {
                    Text(
                        stringResource(R.string.ios_recordings_privacy_notice),
                        color = palette.textSecondary,
                        style = MaterialTheme.typography.bodySmall
                    )
                }
            }
        }
    }

    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text(stringResource(R.string.ios_recordings_delete_all_title)) },
            text = { Text(stringResource(R.string.ios_recordings_delete_all_message)) },
            confirmButton = {
                TextButton(onClick = {
                    playing = null
                    shelf.deleteAll()
                    confirming = false
                }) { Text(stringResource(R.string.ios_recordings_delete_all)) }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text(stringResource(R.string.ios_recordings_cancel)) }
            }
        )
    }
}

private fun share(context: Context, recording: Recording) {
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.recordings", recording.file)
    val send = Intent(Intent.ACTION_SEND)
        .setType("audio/wav")
        .putExtra(Intent.EXTRA_STREAM, uri)
        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    // Senza ClipData il permesso di lettura non arriva al pannello di condivisione.
    send.clipData = ClipData.newRawUri(null, uri)
    context.startActivity(Intent.createChooser(send, null))
}
