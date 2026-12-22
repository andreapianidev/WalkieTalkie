package com.immaginet.talky.pro

import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.ui.theme.LocalPalette

/**
 * Il pacchetto temi, un acquisto solo. [theme] e' l'id del tema che si e'
 * provato a scegliere: torna in [onUnlocked] perche' chi ha aperto il foglio
 * lo applichi subito.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ThemesPackSheet(theme: String?, onClose: () -> Unit, onUnlocked: (String?) -> Unit = {}) {
    val palette = LocalPalette.current
    val activity = LocalActivity.current
    val shop by ProStore.shop.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    val notice by ProStore.notice.collectAsState()
    val price = shop.prices[Offer.THEMES]

    LaunchedEffect(Unit) {
        ProStore.consumeNotice()
        ProStore.refresh()
        FirebaseManager.trackEvent("themes_pack_sheet_shown", mapOf("trigger_theme" to theme.orEmpty()))
    }
    DisposableEffect(Unit) {
        AdManager.paywallVisible = true
        onDispose { AdManager.paywallVisible = false }
    }
    LaunchedEffect(ownership.hasThemes) {
        if (ownership.hasThemes) {
            ProStore.consumeNotice()
            onUnlocked(theme)
            onClose()
        }
    }
    NoticeDialog(notice)

    ModalBottomSheet(
        onDismissRequest = onClose,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = MaterialTheme.colorScheme.surface
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(horizontal = 20.dp).padding(bottom = 24.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(stringResource(R.string.ios_themes_pack_title), color = palette.text, fontSize = 26.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
            Text(stringResource(R.string.ios_themes_pack_subtitle), color = palette.textSecondary, textAlign = TextAlign.Center)
            Column(Modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                PerkRow(stringResource(R.string.ios_themes_pack_prop_all_themes))
                PerkRow(stringResource(R.string.ios_themes_pack_prop_forever))
                PerkRow(stringResource(R.string.ios_themes_pack_prop_one_time))
            }
            if (shop.status == ShopStatus.UNAVAILABLE) {
                Text(stringResource(R.string.pro_store_unavailable_body), color = palette.text, fontSize = 13.sp, textAlign = TextAlign.Center)
            } else {
                val label = stringResource(R.string.ios_themes_pack_cta_buy)
                AccentButton(
                    text = price?.let { "$label · ${it.formatted}" } ?: label,
                    enabled = price != null && Offer.THEMES !in shop.pending,
                    busy = shop.status == ShopStatus.CONNECTING
                ) {
                    activity?.let { ProStore.buy(it, Offer.THEMES) }
                }
                if (Offer.THEMES in shop.pending) {
                    Text(stringResource(R.string.pro_pending), color = palette.accent, fontSize = 13.sp)
                }
            }
            Text(stringResource(R.string.ios_theme_purchase_or), color = palette.textSecondary, fontSize = 12.sp)
            OutlinedButton(
                onClick = {
                    FirebaseManager.trackEvent("themes_pack_subscribe_tap", mapOf("trigger_theme" to theme.orEmpty()))
                    onClose()
                    PaywallGate.ask("theme_${theme.orEmpty()}")
                },
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(stringResource(R.string.ios_theme_purchase_subscribe_title), color = palette.text, fontWeight = FontWeight.Bold)
                    Text(stringResource(R.string.ios_theme_purchase_subscribe_subtitle), color = palette.textSecondary, fontSize = 12.sp)
                }
            }
            Text(stringResource(R.string.ios_paywall_support_compact), color = palette.textSecondary, fontSize = 11.sp, textAlign = TextAlign.Center)
            Text(stringResource(R.string.pro_themes_footer), color = palette.textSecondary, fontSize = 11.sp, textAlign = TextAlign.Center)
            LegalLinks(ProStore::restore)
        }
    }
}
