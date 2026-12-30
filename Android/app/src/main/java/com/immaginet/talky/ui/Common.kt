package com.immaginet.talky.ui

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings
import android.view.HapticFeedbackConstants
import android.view.View
import androidx.annotation.DrawableRes
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.CardStyle
import com.immaginet.talky.ui.theme.LocalPalette

fun View.haptic(enabled: Boolean, constant: Int = HapticFeedbackConstants.CLOCK_TICK) {
    if (enabled) performHapticFeedback(constant)
}

fun Context.openLink(url: String) {
    // Senza un browser o il Play Store non c'e' niente da aprire.
    runCatching { startActivity(Intent(Intent.ACTION_VIEW, url.toUri())) }
}

fun Context.openAppSettings() {
    runCatching {
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
    }
}

fun Context.openWifiPanel() {
    runCatching { startActivity(Intent(Settings.Panel.ACTION_WIFI)) }
}

fun Context.openNotificationSettings() {
    runCatching {
        startActivity(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        )
    }
}

@Composable
fun TalkyCard(
    modifier: Modifier = Modifier,
    padding: Dp = 16.dp,
    content: @Composable ColumnScope.() -> Unit
) {
    val palette = LocalPalette.current
    val shape = RoundedCornerShape(14.dp)
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(shape)
            .background(palette.surface)
            .then(
                if (palette.cardStyle == CardStyle.CYBER) {
                    Modifier.border(1.dp, palette.text.copy(alpha = 0.10f), shape)
                } else {
                    Modifier
                }
            )
            .padding(padding),
        verticalArrangement = Arrangement.spacedBy(10.dp),
        content = content
    )
}

@Composable
fun SectionTitle(title: String, modifier: Modifier = Modifier) {
    Text(
        text = title,
        modifier = modifier.semantics { heading() },
        color = LocalPalette.current.text,
        style = MaterialTheme.typography.titleMedium,
        fontWeight = FontWeight.Bold
    )
}

/** Una riga che porta altrove: titolo, spiegazione, eventuale etichetta PRO. */
@Composable
fun LinkRow(
    title: String,
    onClick: () -> Unit,
    subtitle: String? = null,
    @DrawableRes icon: Int? = null,
    pro: Boolean = false
) {
    val palette = LocalPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        if (icon != null) Icon(painterResource(icon), null, tint = palette.text, modifier = Modifier.size(22.dp))
        Column(Modifier.weight(1f)) {
            Text(title, color = palette.text, style = MaterialTheme.typography.bodyLarge)
            if (subtitle != null) {
                Text(subtitle, color = palette.textSecondary, style = MaterialTheme.typography.bodySmall)
            }
        }
        if (pro) ProBadge()
        Icon(painterResource(R.drawable.ic_ui_chevron), null, tint = palette.textSecondary)
    }
}

@Composable
fun ProBadge(modifier: Modifier = Modifier) {
    val palette = LocalPalette.current
    Text(
        text = stringResource(R.string.ios_pro_badge),
        modifier = modifier
            .clip(RoundedCornerShape(50))
            .background(palette.lcd)
            .padding(horizontal = 8.dp, vertical = 2.dp),
        color = palette.instrument,
        fontSize = 11.sp,
        fontWeight = FontWeight.Bold
    )
}

/** I tasti tondi dell'apparato: neri, o del colore dello stato. */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun RoundKey(
    @DrawableRes icon: Int,
    description: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    size: Dp = 52.dp,
    fill: Color = LocalPalette.current.instrument,
    tint: Color = LocalPalette.current.onInstrument,
    enabled: Boolean = true,
    onLongClick: (() -> Unit)? = null
) {
    Box(
        modifier = modifier
            .size(size)
            .alpha(if (enabled) 1f else 0.3f)
            .clip(CircleShape)
            .background(fill)
            .combinedClickable(enabled = enabled, role = Role.Button, onClick = onClick, onLongClick = onLongClick)
            .semantics { contentDescription = description },
        contentAlignment = Alignment.Center
    ) {
        Icon(painterResource(icon), null, tint = tint, modifier = Modifier.size(size * 0.5f))
    }
}

/** Una riga sola che si rimpicciolisce: in polacco o in tedesco le parole sono lunghe. */
@Composable
fun FitText(
    text: String,
    color: Color,
    modifier: Modifier = Modifier,
    maxSize: Int = 14,
    weight: FontWeight = FontWeight.SemiBold,
    style: TextStyle = MaterialTheme.typography.labelLarge,
    align: TextAlign = TextAlign.Center
) {
    BasicText(
        text = text,
        modifier = modifier,
        style = style.copy(color = color, fontWeight = weight, textAlign = align),
        maxLines = 1,
        overflow = TextOverflow.Ellipsis,
        autoSize = TextAutoSize.StepBased(minFontSize = 8.sp, maxFontSize = maxSize.sp, stepSize = 0.5.sp)
    )
}

/** La barra delle schermate a tutto schermo: titolo e chiusura. */
@Composable
fun ScreenBar(title: String, onClose: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 8.dp, top = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = title,
            modifier = Modifier.weight(1f).semantics { heading() },
            color = LocalPalette.current.text,
            style = MaterialTheme.typography.headlineSmall,
            fontWeight = FontWeight.Bold
        )
        val close = stringResource(R.string.ios_private_channels_close)
        IconButton(onClick = onClose) {
            Icon(painterResource(R.drawable.ic_ui_close), close, tint = LocalPalette.current.text)
        }
    }
}
