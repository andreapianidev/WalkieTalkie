package com.immaginet.talky.pairing

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.FilterChip
import androidx.compose.material3.FilterChipDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/** Dove si scarica Talky: i due codici QR sono disegnati da `scripts/genera_qr.swift`. */
object StoreLinks {
    const val GOOGLE_PLAY = "https://play.google.com/store/apps/details?id=com.immaginet.talky.android"
    const val APP_STORE = "https://apps.apple.com/app/id6748584483"
}

/** Il walkie serve solo se anche l'altro ha Talky: qui lo si porta allo Store giusto. */
@Composable
fun InviteScreen(onClose: () -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    var forIphone by rememberSaveable { mutableStateOf(false) }

    WalkiePage(stringResource(R.string.ios_invite_title), onClose) {
        Column(
            modifier = Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(false to "Android", true to "iPhone").forEach { (iphone, label) ->
                    FilterChip(
                        selected = forIphone == iphone,
                        onClick = { forIphone = iphone },
                        label = { Text(label) },
                        colors = FilterChipDefaults.filterChipColors(
                            labelColor = palette.text,
                            selectedContainerColor = palette.accent,
                            selectedLabelColor = Color.Black
                        )
                    )
                }
            }
            val caption = stringResource(
                if (forIphone) R.string.walkie_invite_qr_iphone else R.string.walkie_invite_qr_android
            )
            // Sempre nero su bianco: le fotocamere non leggono un codice a tema scuro.
            Image(
                painter = painterResource(if (forIphone) R.drawable.qr_app_store else R.drawable.qr_google_play),
                contentDescription = caption,
                modifier = Modifier
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color.White)
                    .padding(14.dp)
                    .size(220.dp)
            )
            Text(caption, color = palette.text, textAlign = TextAlign.Center)
            Text(
                stringResource(R.string.walkie_invite_same_wifi),
                color = palette.accent,
                textAlign = TextAlign.Center,
                style = MaterialTheme.typography.bodyMedium
            )
            WalkieButton(stringResource(R.string.ios_invite_share)) { shareInvite(context) }
            Text(
                stringResource(R.string.walkie_invite_then),
                color = palette.textSecondary,
                textAlign = TextAlign.Center,
                style = MaterialTheme.typography.bodySmall
            )
        }
    }
}

private fun shareInvite(context: Context) {
    val message = context.getString(R.string.walkie_invite_message, StoreLinks.GOOGLE_PLAY, StoreLinks.APP_STORE)
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, message)
    context.startActivity(Intent.createChooser(send, null))
}
