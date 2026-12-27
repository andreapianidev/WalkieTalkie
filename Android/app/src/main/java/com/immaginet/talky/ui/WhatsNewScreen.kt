package com.immaginet.talky.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.settings.WhatsNew
import com.immaginet.talky.ui.theme.LocalPalette

/** Chi aggiorna non rivede l'onboarding: senza questo foglio le cose nuove le trovava per caso. */
@Composable
fun WhatsNewScreen(onTry: () -> Unit, onClose: () -> Unit) {
    val palette = LocalPalette.current
    val version = mapOf("version" to WhatsNew.NOTES_VERSION)
    LaunchedEffect(Unit) { FirebaseManager.trackEvent("whats_new_shown", version) }
    val rows = listOf(
        R.drawable.ic_ui_people to R.string.hunt_news,
        R.drawable.ic_ui_replay to R.string.hear_news,
        R.drawable.ic_ui_chat to R.string.chat_news,
        R.drawable.ic_ui_list to R.string.guide_news,
        R.drawable.ic_ui_talk to R.string.family_body,
        R.drawable.ic_ui_check to R.string.family_free,
        R.drawable.ic_ui_search to R.string.ios_whats_new_pairing
    )
    Column(Modifier.fillMaxSize().padding(24.dp)) {
        Column(
            Modifier.weight(1f).verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(22.dp)
        ) {
            Text(
                stringResource(R.string.ios_whats_new_title, WhatsNew.NOTES_VERSION),
                color = palette.text,
                style = MaterialTheme.typography.headlineMedium,
                fontWeight = FontWeight.Bold
            )
            rows.forEach { (icon, text) ->
                Row(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
                    Box(
                        Modifier.size(40.dp).clip(RoundedCornerShape(8.dp)).background(palette.instrument),
                        contentAlignment = Alignment.Center
                    ) { Icon(painterResource(icon), null, tint = palette.lcd) }
                    Text(stringResource(text), color = palette.text)
                }
            }
        }
        Button(
            onClick = {
                FirebaseManager.trackEvent("whats_new_tried", version)
                onTry()
            },
            modifier = Modifier.fillMaxWidth()
        ) { Text(stringResource(R.string.voice_someone), fontWeight = FontWeight.SemiBold) }
        TextButton(onClick = onClose, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.ios_got_it))
        }
    }
}
