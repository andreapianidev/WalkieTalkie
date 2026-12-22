package com.immaginet.talky.pro

import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette
import java.util.Locale

/** Scritta leggibile sopra l'accento, che nei temi va dal giallo al blu scuro. */
internal fun onAccent(accent: Color): Color = if (accent.luminance() > 0.35f) Color.Black else Color.White

internal fun openLink(context: Context, url: String) {
    try {
        context.startActivity(Intent(Intent.ACTION_VIEW, url.toUri()).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    } catch (e: ActivityNotFoundException) {
        android.util.Log.w("ProUi", "Nessuna app apre $url", e)
    }
}

/** Privacy e termini su andreapiani.com: in inglese, italiano e spagnolo come su iPhone. */
internal fun legalUrl(page: String, language: String = Locale.getDefault().language): String {
    val folder = if (language == "it" || language == "es") "$language/" else ""
    return "https://www.andreapiani.com/talky/$folder$page/"
}

internal fun manageSubscriptionUrl(context: Context, productId: String) =
    "https://play.google.com/store/account/subscriptions?sku=$productId&package=${context.packageName}"

@Composable
internal fun AccentButton(text: String, enabled: Boolean, busy: Boolean = false, onClick: () -> Unit) {
    val palette = LocalPalette.current
    Button(
        onClick = onClick,
        enabled = enabled && !busy,
        colors = ButtonDefaults.buttonColors(
            containerColor = palette.accent,
            contentColor = onAccent(palette.accent),
            disabledContainerColor = palette.accent.copy(alpha = 0.35f),
            disabledContentColor = onAccent(palette.accent).copy(alpha = 0.7f)
        ),
        modifier = Modifier.fillMaxWidth().heightIn(min = 56.dp)
    ) {
        if (busy) {
            CircularProgressIndicator(Modifier.size(22.dp), color = onAccent(palette.accent), strokeWidth = 2.dp)
        } else {
            Text(text, fontSize = 17.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        }
    }
}

@Composable
internal fun TextLink(text: String, onClick: () -> Unit) {
    TextButton(onClick = onClick) {
        Text(text, color = LocalPalette.current.textSecondary, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
internal fun LegalLinks(onRestore: () -> Unit) {
    val context = LocalContext.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
        TextLink(stringResource(R.string.ios_paywall_link_restore), onRestore)
        TextLink(stringResource(R.string.ios_paywall_link_terms)) { openLink(context, legalUrl("terms")) }
        TextLink(stringResource(R.string.ios_paywall_link_privacy)) { openLink(context, legalUrl("privacy")) }
    }
}

@Composable
internal fun PerkRow(title: String, detail: String? = null, location: String? = null) {
    val palette = LocalPalette.current
    Row(verticalAlignment = Alignment.Top) {
        Box(Modifier.padding(top = 7.dp).size(8.dp).clip(CircleShape).background(palette.accent))
        Spacer(Modifier.width(12.dp))
        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.SemiBold)
            detail?.let { Text(it, color = palette.textSecondary, fontSize = 13.sp) }
            location?.let { Text(it, color = palette.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
        }
    }
}
