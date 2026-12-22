package com.immaginet.talky.ui

import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdBanner
import com.immaginet.talky.ads.RewardAdCard
import com.immaginet.talky.net.CrossPlatformPeer
import com.immaginet.talky.pro.ProBanner
import com.immaginet.talky.ui.theme.LocalPalette

/** Quanto si allarga una pagina: su tablet resta una colonna al centro. */
val PAGE_WIDTH = 720.dp

/** La colonna delle sezioni: su tablet resta stretta e centrata. */
@Composable
fun SectionColumn(content: @Composable () -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Column(
            Modifier.widthIn(max = PAGE_WIDTH).fillMaxWidth().padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) { content() }
    }
}

@Composable
fun SectionHeader(icon: Int, title: String, subtitle: String, action: @Composable () -> Unit = {}) {
    val palette = LocalPalette.current
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(icon), null, tint = palette.text, modifier = Modifier.size(28.dp))
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            SectionTitle(title)
            Text(subtitle, color = palette.textSecondary, style = MaterialTheme.typography.bodySmall)
        }
        action()
    }
}

@Composable
fun PeerRow(peer: CrossPlatformPeer) {
    val palette = LocalPalette.current
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
        Icon(painterResource(R.drawable.ic_ui_phone), null, tint = palette.text)
        Column(Modifier.weight(1f)) {
            Text(peer.name, color = palette.text, style = MaterialTheme.typography.bodyLarge, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(stringResource(if (peer.linked) R.string.ios_connected else R.string.ios_live_connecting), color = palette.textSecondary, style = MaterialTheme.typography.bodySmall)
        }
        Box(Modifier.size(10.dp).clip(CircleShape).background(if (peer.linked) palette.positive else palette.textSecondary))
    }
}

@Composable
fun ExploreScreen(
    peers: List<CrossPlatformPeer>,
    searching: Boolean,
    onSearchAgain: () -> Unit,
    onInvite: () -> Unit,
    onNeedPro: (String) -> Unit,
    pairingHelp: @Composable () -> Unit
) {
    val palette = LocalPalette.current
    SectionColumn {
        SectionHeader(R.drawable.ic_ui_search, stringResource(R.string.ios_explore), stringResource(R.string.ios_scan_nearby_devices)) {
            RoundKey(R.drawable.ic_ui_refresh, stringResource(R.string.ios_restart_discovery), onSearchAgain, size = 44.dp)
        }
        ProBanner("explore") { onNeedPro("explore_banner") }
        RewardAdCard("explore_banner")
        AdBanner()
        TalkyCard {
            Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(12.dp)) {
                SearchRadar(searching && peers.isEmpty())
                Text(
                    when {
                        peers.isNotEmpty() -> stringResource(R.string.ui_explore_found, peers.size)
                        searching -> stringResource(R.string.ios_explore_searching)
                        else -> stringResource(R.string.ios_explore_search_stopped)
                    },
                    color = palette.text,
                    textAlign = TextAlign.Center
                )
                Button(onClick = onInvite) { Text(stringResource(R.string.ios_invite_button), fontWeight = FontWeight.Bold) }
            }
        }
        TalkyCard {
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                SectionTitle(stringResource(R.string.ios_detected_devices))
                Text("${peers.size}", color = palette.text)
            }
            if (peers.isEmpty()) pairingHelp() else peers.forEach { PeerRow(it) }
        }
    }
}

@Composable
private fun SearchRadar(searching: Boolean) {
    val palette = LocalPalette.current
    Box(Modifier.size(120.dp), contentAlignment = Alignment.Center) {
        if (searching) {
            val wave = rememberInfiniteTransition(label = "search")
            val progress by wave.animateFloat(0f, 1f, infiniteRepeatable(tween(2200)), label = "wave")
            Box(
                Modifier
                    .size(120.dp)
                    .graphicsLayer {
                        scaleX = 0.35f + 0.65f * progress
                        scaleY = 0.35f + 0.65f * progress
                        alpha = 1f - progress
                    }
                    .border(2.dp, palette.positive, CircleShape)
            )
        }
        Box(Modifier.size(64.dp).clip(CircleShape).background(palette.instrument), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_ui_antenna), null, tint = palette.lcd, modifier = Modifier.size(32.dp))
        }
    }
}
