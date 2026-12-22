package com.immaginet.talky.ui

import android.os.Build
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.net.CrossPlatformPeer
import com.immaginet.talky.ui.theme.LocalPalette

private const val LOG_LINES = 20

@Composable
fun ConnectionsScreen(
    peers: List<CrossPlatformPeer>,
    searching: Boolean,
    events: List<String>,
    onRestart: () -> Unit
) {
    val palette = LocalPalette.current
    SectionColumn {
        SectionHeader(R.drawable.ic_ui_antenna, stringResource(R.string.ios_connections), stringResource(R.string.ios_manage_connections))
        TalkyCard {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text("${stringResource(R.string.ios_device)}: ${Build.MODEL}", color = palette.text, fontWeight = FontWeight.Bold)
                    Text("${stringResource(R.string.ios_connected_devices)}: ${peers.size}", color = palette.textSecondary)
                }
                StateDot(peers.isNotEmpty(), stringResource(if (peers.isEmpty()) R.string.ios_offline else R.string.ios_online))
            }
        }
        TalkyCard {
            val onOff = stringResource(if (searching) R.string.ios_on else R.string.ios_off)
            StateDot(searching, "${stringResource(R.string.ios_advertising)}: $onOff")
            StateDot(searching, "${stringResource(R.string.ios_browsing)}: $onOff")
        }
        TalkyCard {
            SectionTitle("${stringResource(R.string.ios_connected_devices)} (${peers.size})")
            if (peers.isEmpty()) {
                Text(stringResource(R.string.ios_no_devices_connected), color = palette.text)
                Text(stringResource(R.string.peers_empty), color = palette.textSecondary, textAlign = TextAlign.Start)
            } else {
                peers.forEach { PeerRow(it) }
            }
        }
        Button(onClick = onRestart, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.ios_restart_discovery))
        }
        if (events.isNotEmpty()) {
            TalkyCard {
                SectionTitle(stringResource(R.string.log_title))
                events.takeLast(LOG_LINES).asReversed().forEach {
                    Text(it, color = palette.textSecondary, style = MaterialTheme.typography.bodySmall)
                }
            }
        }
    }
}

@Composable
private fun StateDot(on: Boolean, label: String) {
    val palette = LocalPalette.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Box(Modifier.size(10.dp).clip(CircleShape).background(if (on) palette.positive else palette.alert))
        Text(label, color = palette.text)
    }
}
