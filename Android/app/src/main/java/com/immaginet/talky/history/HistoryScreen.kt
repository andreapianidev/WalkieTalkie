package com.immaginet.talky.history

import android.text.format.DateUtils
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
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
import com.immaginet.talky.R
import com.immaginet.talky.pairing.ProLock
import com.immaginet.talky.pairing.WalkieCard
import com.immaginet.talky.pairing.WalkiePage
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette
import kotlin.math.roundToInt

/** "0:08": la durata come la scrive iOS. */
internal fun clock(seconds: Double): String {
    val total = seconds.roundToInt().coerceAtLeast(0)
    return "%d:%02d".format(total / 60, total % 60)
}

internal fun ago(timestamp: Long): String = DateUtils.getRelativeTimeSpanString(
    timestamp, System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS
).toString()

/** La cronologia si registra sempre; leggerla e' Pro, come su iOS. */
@Composable
fun HistoryScreen(onClose: () -> Unit, onNeedPro: (String) -> Unit) {
    val context = LocalContext.current
    val log = remember { TransmissionLog.of(context) }
    val entries by log.entries.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    val palette = LocalPalette.current
    var confirming by rememberSaveable { mutableStateOf(false) }

    WalkiePage(
        title = stringResource(R.string.ios_history_title),
        onClose = onClose,
        action = {
            if (ownership.isPro && entries.isNotEmpty()) {
                TextButton(onClick = { confirming = true }) {
                    Text(stringResource(R.string.ios_history_delete), color = palette.accent)
                }
            }
        }
    ) {
        when {
            !ownership.isPro -> ProLock(
                stringResource(R.string.ios_history_paywall_message),
                stringResource(R.string.ios_history_unlock_pro)
            ) { onNeedPro("history_locked") }
            entries.isEmpty() -> Text(stringResource(R.string.ios_history_empty), color = palette.textSecondary)
            else -> LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(entries) { entry ->
                    WalkieCard {
                        Text(entry.talker, color = palette.text, fontWeight = FontWeight.Bold)
                        Text("${ago(entry.timestamp)} · ${clock(entry.seconds)}", color = palette.textSecondary)
                    }
                }
            }
        }
    }

    if (confirming) {
        AlertDialog(
            onDismissRequest = { confirming = false },
            title = { Text(stringResource(R.string.ios_history_clear_confirm_title)) },
            confirmButton = {
                TextButton(onClick = {
                    log.clear()
                    confirming = false
                }) { Text(stringResource(R.string.ios_history_clear_all)) }
            },
            dismissButton = {
                TextButton(onClick = { confirming = false }) { Text(stringResource(R.string.ios_history_cancel)) }
            }
        )
    }
}
