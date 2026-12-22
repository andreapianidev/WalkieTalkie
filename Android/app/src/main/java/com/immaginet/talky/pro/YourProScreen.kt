package com.immaginet.talky.pro

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/** Chi ha pagato deve vedere cosa ha comprato e dove trovarlo. */
@Composable
fun YourProScreen(onClose: () -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    val shop by ProStore.shop.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    BackHandler(onBack = onClose)

    Column(Modifier.fillMaxSize().background(palette.background).safeDrawingPadding().padding(horizontal = 20.dp)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(vertical = 24.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            Text(stringResource(R.string.tour_yourpro_title), color = palette.text, fontSize = 30.sp, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.tour_yourpro_subtitle), color = palette.textSecondary, fontSize = 15.sp)
            ProPerk.here.forEach { PerkRow(it.titleText(), it.detailText(), it.locationText()) }
            Text(stringResource(R.string.tour_yourpro_thanks), color = palette.textSecondary, fontSize = 13.sp)
            shop.subscription?.let { subscription ->
                // Comprato "per sempre" con l'abbonamento ancora acceso: Google
                // Play continuerebbe ad addebitare.
                if (ownership.hasLifetime && subscription.autoRenewing) {
                    Text(stringResource(R.string.pro_lifetime_cancel_subscription), color = palette.text, fontSize = 13.sp)
                }
                TextLink(stringResource(R.string.pro_manage_subscription)) {
                    openLink(context, manageSubscriptionUrl(context, subscription.offer.productId))
                }
            }
        }
        AccentButton(stringResource(R.string.tour_yourpro_done), enabled = true, onClick = onClose)
    }
}
