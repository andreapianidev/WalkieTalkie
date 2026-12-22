package com.immaginet.talky.pairing

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.SystemClock
import android.provider.Settings
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.produceState
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import com.immaginet.talky.R
import com.immaginet.talky.net.CrossPlatformWalkieManager
import com.immaginet.talky.net.Motivo
import com.immaginet.talky.ui.theme.LocalPalette
import kotlinx.coroutines.delay

/**
 * La scheda d'aiuto per Esplora (PairingHelpCard e PairingTroubleCard di iOS):
 * va mostrata finche' non c'e' nessuno collegato. Con [onClose] ha anche il
 * tasto per chiuderla.
 */
@Composable
fun PairingHelp(
    walkie: CrossPlatformWalkieManager,
    modifier: Modifier = Modifier,
    onClose: (() -> Unit)? = null,
    onRooms: (() -> Unit)? = null,
    onListenCB: (() -> Unit)? = null
) {
    val context = LocalContext.current
    val palette = LocalPalette.current
    var inviting by rememberSaveable { mutableStateOf(false) }
    // Il permesso e il tempo passato si rileggono mentre la scheda e' aperta.
    val advice by produceState(PairingAdvice.SEARCHING, walkie.searchStartedAt, walkie.onLocalNetwork) {
        while (true) {
            value = PairingAdvice.of(
                permitted = hasNearbyPermission(context),
                onLocalNetwork = walkie.onLocalNetwork,
                searchingMillis = SystemClock.elapsedRealtime() - walkie.searchStartedAt
            )
            delay(2_000)
        }
    }
    val failed = walkie.failedPeer

    Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        WalkieCard {
            if (failed != null) {
                val (peer, motivo) = failed
                Text(
                    stringResource(
                        if (motivo == Motivo.SCADUTO) R.string.ios_pairing_fail_timeout_title
                        else R.string.ios_pairing_fail_handshake_title,
                        peer.name
                    ),
                    color = palette.accent,
                    fontWeight = FontWeight.Bold
                )
                Text(stringResource(R.string.walkie_pairing_fail_body), color = palette.text)
                WalkieButton(stringResource(R.string.ios_pairing_try_again)) { walkie.searchAgain() }
                Checklist(onRooms)
            } else when (advice) {
                PairingAdvice.PERMISSION -> {
                    Text(
                        stringResource(R.string.ios_pairing_denied_title),
                        color = MaterialTheme.colorScheme.error,
                        fontWeight = FontWeight.Bold
                    )
                    Text(stringResource(R.string.walkie_pairing_denied_body), color = palette.text)
                    WalkieButton(stringResource(R.string.ios_pairing_open_settings)) { openAppSettings(context) }
                }
                PairingAdvice.NO_NETWORK -> {
                    Text(
                        stringResource(R.string.walkie_pairing_no_wifi_title),
                        color = MaterialTheme.colorScheme.error,
                        fontWeight = FontWeight.Bold
                    )
                    Text(stringResource(R.string.walkie_pairing_no_wifi_body), color = palette.text)
                    WalkieButton(stringResource(R.string.ios_pairing_open_settings)) {
                        context.startActivity(Intent(Settings.Panel.ACTION_WIFI))
                    }
                }
                PairingAdvice.SEARCHING, PairingAdvice.CHECKLIST -> {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        CircularProgressIndicator(Modifier.size(20.dp), color = palette.accent, strokeWidth = 2.dp)
                        Text(
                            stringResource(R.string.ios_no_devices_detected),
                            color = palette.text,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                    if (advice == PairingAdvice.CHECKLIST) {
                        Text(stringResource(R.string.ios_pairing_help_title), color = palette.text, fontWeight = FontWeight.Bold)
                        Checklist(onRooms)
                        WalkieButton(stringResource(R.string.ios_pairing_search_again)) { walkie.searchAgain() }
                        onListenCB?.let { listen ->
                            TextButton(onClick = listen) {
                                Text(stringResource(R.string.ios_pairing_listen_cb), color = palette.accent)
                            }
                        }
                    } else {
                        Text(
                            stringResource(R.string.walkie_pairing_ensure),
                            color = palette.textSecondary,
                            style = MaterialTheme.typography.bodySmall
                        )
                    }
                }
            }
        }
        WalkieButton(stringResource(R.string.ios_invite_button)) { inviting = true }
        Text(
            stringResource(R.string.ios_invite_hint),
            color = palette.textSecondary,
            style = MaterialTheme.typography.bodySmall
        )
        onClose?.let { close ->
            TextButton(onClick = close) {
                Text(stringResource(R.string.ios_paywall_close), color = palette.accent)
            }
        }
    }

    if (inviting) {
        Dialog(
            onDismissRequest = { inviting = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            InviteScreen(onClose = { inviting = false })
        }
    }
}

/** I controlli nell'ordine delle cause piu' frequenti, con la strada per chi e' lontano. */
@Composable
private fun Checklist(onRooms: (() -> Unit)?) {
    val palette = LocalPalette.current
    listOf(
        R.string.walkie_pairing_step_wifi,
        R.string.ios_pairing_help_step_open,
        R.string.ios_pairing_help_step_channel,
        R.string.walkie_pairing_step_permission,
        R.string.walkie_pairing_step_guest,
        R.string.walkie_pairing_step_version
    ).forEachIndexed { index, step ->
        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("${index + 1}", color = palette.accent, fontWeight = FontWeight.Bold)
            Text(stringResource(step), color = palette.text, style = MaterialTheme.typography.bodyMedium)
        }
    }
    Text(
        stringResource(R.string.walkie_pairing_range),
        color = palette.textSecondary,
        style = MaterialTheme.typography.bodySmall
    )
    onRooms?.let { rooms ->
        TextButton(onClick = rooms) {
            Text(stringResource(R.string.ios_pairing_open_rooms), color = palette.accent)
        }
    }
}

private fun hasNearbyPermission(context: Context): Boolean =
    ContextCompat.checkSelfPermission(context, Manifest.permission.NEARBY_WIFI_DEVICES) ==
        PackageManager.PERMISSION_GRANTED

private fun openAppSettings(context: Context) {
    context.startActivity(
        Intent(
            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
            Uri.fromParts("package", context.packageName, null)
        )
    )
}
