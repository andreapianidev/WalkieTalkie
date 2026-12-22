package com.immaginet.talky.ads

import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.viewinterop.AndroidView
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.AdSize
import com.google.android.gms.ads.AdView
import com.immaginet.talky.pro.ProStore

@Composable
fun AdBanner(modifier: Modifier = Modifier) {
    // Doppia guardia voluta: `AdManager` non alza mai `canRequestAds` senza ID
    // reali, ma il banner è la sola pubblicità che l'utente vede sempre a
    // schermo, e un giorno che qualcuno tocchi quel percorso qui non deve
    // ricomparire la striscia "Test Ad".
    if (!AdConfig.isConfigured) return
    val ownership by ProStore.ownership.collectAsState()
    val noAdsUntil by Passes.removeAdsUntil.collectAsState()
    if (ownership.isPro) return
    val context = LocalContext.current

    Column(
        modifier = modifier.fillMaxWidth(),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        if (AdManager.canRequestAds && noAdsUntil <= System.currentTimeMillis()) {
            // La larghezza e' quella del contenitore: su pieghevoli e tablet cambia.
            BoxWithConstraints(Modifier.fillMaxWidth()) {
                val width = maxWidth.value.toInt()
                val adView = remember(context, width) {
                    AdView(context).apply {
                        setAdSize(AdSize.getLargeAnchoredAdaptiveBannerAdSize(context, width))
                        adUnitId = AdConfig.bannerId
                        loadAd(AdRequest.Builder().build())
                    }
                }
                DisposableEffect(adView) {
                    onDispose { adView.destroy() }
                }
                key(adView) {
                    AndroidView(modifier = Modifier.fillMaxWidth(), factory = { adView })
                }
            }
        }
    }
}
