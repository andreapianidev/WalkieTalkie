package com.immaginet.talky.widget

import android.content.Context
import android.content.Intent
import android.text.format.DateFormat
import android.text.format.DateUtils
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.net.toUri
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.action.Action
import androidx.glance.action.clickable
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.cornerRadius
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.ColumnScope
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import androidx.glance.text.FontFamily
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.immaginet.talky.MainActivity
import com.immaginet.talky.R
import com.immaginet.talky.propagation.BandOutlook
import com.immaginet.talky.ui.theme.DefaultPalette
import java.util.Date

// I widget di iOS sono sempre neri e ambra, qualunque tema abbia l'app.
internal val Amber = DefaultPalette.accent
internal val Ink = DefaultPalette.text
internal val Faded = DefaultPalette.textSecondary
internal val Dial = DefaultPalette.background
internal val Raised = DefaultPalette.surface

internal fun outlookColor(outlook: BandOutlook?): Color = when (outlook) {
    BandOutlook.OPEN -> Color(0.25f, 0.85f, 0.35f)
    BandOutlook.WEAK -> Color(1.0f, 0.62f, 0.1f)
    BandOutlook.CLOSED -> Color(0.9f, 0.25f, 0.2f)
    null -> Color.Gray
}

internal fun outlookText(context: Context, outlook: BandOutlook?): String = when (outlook) {
    BandOutlook.OPEN -> context.getString(R.string.wid_w_open)
    BandOutlook.WEAK -> context.getString(R.string.wid_w_weak)
    BandOutlook.CLOSED -> context.getString(R.string.wid_w_closed)
    null -> "--"
}

internal fun clock(context: Context, millis: Long?): String =
    millis?.let { DateFormat.getTimeFormat(context).format(Date(it)) } ?: "--"

/** L'ora della lettura; se non e' di oggi, anche il giorno. */
internal fun readingTime(context: Context, millis: Long): String =
    if (DateUtils.isToday(millis)) {
        clock(context, millis)
    } else {
        DateUtils.formatDateTime(
            context, millis,
            DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_ABBREV_ALL
        )
    }

internal fun openLink(context: Context, link: String): Action = actionStartActivity(
    Intent(context, MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(link.toUri())
        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
)

@Composable
internal fun Label(
    text: String,
    modifier: GlanceModifier = GlanceModifier,
    color: Color = Ink,
    size: Int = 12,
    bold: Boolean = false,
    mono: Boolean = false,
    lines: Int = 1
) {
    Text(
        text = text,
        modifier = modifier,
        maxLines = lines,
        style = TextStyle(
            color = ColorProvider(color),
            fontSize = size.sp,
            fontWeight = if (bold) FontWeight.Bold else FontWeight.Normal,
            fontFamily = if (mono) FontFamily.Monospace else null
        )
    )
}

@Composable
internal fun Dot(color: Color) {
    Box(GlanceModifier.size(8.dp).cornerRadius(4.dp).background(color)) {}
}

@Composable
internal fun BandLine(name: String, outlook: BandOutlook?) {
    val context = LocalContext.current
    Row(verticalAlignment = Alignment.CenterVertically) {
        Dot(outlookColor(outlook))
        Spacer(GlanceModifier.width(5.dp))
        Label(name, size = 11, bold = true, mono = true)
        Spacer(GlanceModifier.width(5.dp))
        Label(outlookText(context, outlook), color = outlookColor(outlook), size = 11)
    }
}

/** Il fondo nero comune; un tocco fuori dai tasti segue [onTap]. */
@Composable
internal fun WidgetFrame(onTap: Action, content: @Composable ColumnScope.() -> Unit) {
    Column(
        GlanceModifier.fillMaxSize().cornerRadius(20.dp).background(Dial).padding(12.dp).clickable(onTap)
    ) { content() }
}

/** Widget Pro senza Pro: dice cos'e' e porta alla paywall. */
@Composable
internal fun ProLock(title: String) {
    val context = LocalContext.current
    WidgetFrame(openLink(context, TalkyLink.PAYWALL)) {
        Column(
            GlanceModifier.fillMaxSize(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Label(title, color = Amber, size = 12, bold = true, lines = 2)
            Spacer(GlanceModifier.size(8.dp))
            Box(GlanceModifier.cornerRadius(12.dp).background(Amber).padding(horizontal = 12.dp, vertical = 6.dp)) {
                Label("\uD83D\uDD12 Talky Pro", color = Dial, bold = true)
            }
        }
    }
}
