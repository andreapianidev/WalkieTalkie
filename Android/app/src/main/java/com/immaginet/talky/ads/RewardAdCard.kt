package com.immaginet.talky.ads

import android.widget.Toast
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette
import kotlinx.coroutines.delay

/**
 * "Guarda un video, un'ora senza pubblicita'". Si nasconde da sola per i Pro e
 * senza annunci configurati; a premio attivo dice quanto manca.
 */
@Composable
fun RewardAdCard(source: String, modifier: Modifier = Modifier) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    val activity = LocalActivity.current
    val ownership by ProStore.ownership.collectAsState()
    val until by Passes.removeAdsUntil.collectAsState()
    var now by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(until) {
        do {
            now = System.currentTimeMillis()
            delay(30_000)
        } while (now < until)
    }
    if (ownership.isPro || !AdManager.canRequestAds) return
    LaunchedEffect(Unit) { FirebaseManager.trackEvent("rewarded_cta_shown", mapOf("source" to source)) }

    val removed = until > now
    val unavailable = stringResource(R.string.ads_reward_unavailable)
    Row(
        modifier
            .fillMaxWidth()
            .background(palette.surface, RoundedCornerShape(12.dp))
            .clickable(enabled = !removed && !AdManager.rewardLoading) {
                activity?.let {
                    AdManager.watchForNoAds(it, source) {
                        Toast.makeText(context, unavailable, Toast.LENGTH_SHORT).show()
                    }
                }
            }
            .padding(horizontal = 14.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                stringResource(if (removed) R.string.ios_ads_removed_active else R.string.ios_watch_ad_remove_ads),
                color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold
            )
            Text(
                if (removed) {
                    stringResource(R.string.ios_ads_removed_remaining, ((until - now) / 60_000 + 1).toInt())
                } else {
                    stringResource(R.string.ios_watch_ad_remove_ads_subtitle)
                },
                color = palette.textSecondary, fontSize = 12.sp
            )
        }
        if (AdManager.rewardLoading) {
            CircularProgressIndicator(Modifier.size(20.dp), color = palette.accent, strokeWidth = 2.dp)
        }
    }
}

/** L'offerta del video subito dopo un interstitial: da sovrapporre in fondo alla schermata principale. */
@Composable
fun RewardPill(modifier: Modifier = Modifier) {
    if (AdManager.rewardPillVisible) RewardAdCard("post_interstitial", modifier.padding(horizontal = 20.dp))
}
