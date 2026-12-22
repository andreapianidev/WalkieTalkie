package com.immaginet.talky.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.size
import androidx.glance.layout.width
import com.immaginet.talky.R
import com.immaginet.talky.propagation.BandConditions
import com.immaginet.talky.propagation.ShortwaveBand
import com.immaginet.talky.propagation.SpaceReport
import com.immaginet.talky.propagation.SpaceWeather

/** Propagazione (Talky Pro): tutte le bande, i numeri del sole e il Kp. */
class PropagationWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(
        setOf(DpSize(120.dp, 110.dp), DpSize(250.dp, 110.dp), DpSize(250.dp, 250.dp))
    )

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by TalkyWidgets.revision.collectAsState()
            val hasPro = remember(revision) { TalkyWidgets.hasPro(context) }
            if (hasPro) {
                Propagation(remember(revision) { SpaceWeather.conditions(context) })
            } else {
                ProLock(context.getString(R.string.wid_w_prop_title))
            }
        }
    }
}

@Composable
private fun Propagation(conditions: BandConditions) {
    val context = LocalContext.current
    val size = LocalSize.current
    val wide = size.width >= 250.dp
    val tall = size.height >= 250.dp
    val report = conditions.report
    WidgetFrame(openLink(context, TalkyLink.HF)) {
        Row(GlanceModifier.fillMaxWidth()) {
            Label(context.getString(R.string.wid_w_prop_title), GlanceModifier.defaultWeight(), Amber, 11, true, true)
            if (wide) {
                Label(context.getString(if (conditions.sunUp) R.string.wid_w_day else R.string.wid_w_night), size = 11)
            }
        }
        Figures(report, wide, tall)
        Spacer(GlanceModifier.height(4.dp))
        Column {
            ShortwaveBand.entries.forEach { BandLine(it.label, conditions.outlook(it)) }
        }
        if (tall && report != null) KpChart(report)
        if (report != null) {
            Spacer(GlanceModifier.defaultWeight())
            Label(
                context.getString(R.string.wid_w_source, readingTime(context, report.issued)),
                color = Faded, size = 9
            )
        }
    }
}

@Composable
private fun Figures(report: SpaceReport?, wide: Boolean, tall: Boolean) {
    val figures = buildList {
        add(Triple("Kp", report?.let { "%.1f".format(it.kp) }, (report?.kp ?: 0.0) >= 5))
        add(Triple("SFI", report?.solarFlux?.toString(), false))
        if (wide) {
            add(Triple("R", report?.blackout?.toString(), (report?.blackout ?: 0) >= 2))
            add(Triple("G", report?.storm?.toString(), (report?.storm ?: 0) >= 2))
        }
        if (tall) add(Triple("X", report?.flareClass, (report?.xray ?: 0.0) >= 1e-5))
    }
    Row(verticalAlignment = Alignment.Bottom) {
        figures.forEach { (name, value, alarm) ->
            Row(GlanceModifier.padding(end = 10.dp), verticalAlignment = Alignment.Bottom) {
                Label(name, color = Faded, size = 10, mono = true)
                Spacer(GlanceModifier.width(3.dp))
                Label(
                    value ?: "--",
                    color = if (alarm) outlookColor(com.immaginet.talky.propagation.BandOutlook.CLOSED) else Ink,
                    size = 16, bold = true, mono = true
                )
            }
        }
    }
}

/** Il Kp a tre ore delle 24 passate e, piu' tenue, delle 24 previste. */
@Composable
private fun KpChart(report: SpaceReport) {
    val context = LocalContext.current
    Spacer(GlanceModifier.height(8.dp))
    Row(GlanceModifier.fillMaxWidth()) {
        Label(context.getString(R.string.wid_w_kp_day), GlanceModifier.defaultWeight(), Faded, 9)
        Label(context.getString(R.string.wid_w_kp_next), color = Faded, size = 9)
    }
    // Glance ammette dieci figli per riga: passato e previsione stanno in due righe.
    Row(GlanceModifier.fillMaxWidth().height(46.dp), verticalAlignment = Alignment.Bottom) {
        KpBars(report.kpDay, 1f, GlanceModifier.defaultWeight())
        Spacer(GlanceModifier.width(6.dp))
        KpBars(report.kpNext, 0.45f, GlanceModifier.defaultWeight())
    }
}

@Composable
private fun KpBars(values: List<Double>, alpha: Float, modifier: GlanceModifier) {
    Row(modifier.fillMaxHeight(), verticalAlignment = Alignment.Bottom) {
        values.forEach { kp ->
            val outlook = when {
                kp >= 5 -> com.immaginet.talky.propagation.BandOutlook.CLOSED
                kp >= 4 -> com.immaginet.talky.propagation.BandOutlook.WEAK
                else -> com.immaginet.talky.propagation.BandOutlook.OPEN
            }
            Box(GlanceModifier.defaultWeight().padding(horizontal = 1.dp)) {
                Box(
                    GlanceModifier.fillMaxWidth().height(maxOf(3.0, kp / 9 * 46).dp)
                        .cornerRadius(2.dp).background(outlookColor(outlook).copy(alpha = alpha))
                ) {}
            }
        }
    }
}

/** Sole e bande (Talky Pro): il prossimo cambio e la banda migliore. */
class SunWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(DpSize(120.dp, 110.dp), DpSize(250.dp, 110.dp)))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by TalkyWidgets.revision.collectAsState()
            val hasPro = remember(revision) { TalkyWidgets.hasPro(context) }
            if (hasPro) {
                Sun(remember(revision) { SpaceWeather.conditions(context) })
            } else {
                ProLock(context.getString(R.string.wid_w_sun_name))
            }
        }
    }
}

@Composable
private fun Sun(conditions: BandConditions) {
    val context = LocalContext.current
    val wide = LocalSize.current.width >= 250.dp
    val up = conditions.sunUp
    WidgetFrame(openLink(context, TalkyLink.HF)) {
        Row(GlanceModifier.fillMaxWidth().defaultWeight()) {
            Column(GlanceModifier.defaultWeight()) {
                Label(
                    context.getString(if (up) R.string.wid_w_sunset else R.string.wid_w_sunrise),
                    color = Amber, size = 11, bold = true, mono = true
                )
                Label(
                    clock(context, if (up) conditions.sunset else conditions.sunrise),
                    size = 26, bold = true, mono = true
                )
                Spacer(GlanceModifier.size(4.dp))
                Label(context.getString(R.string.wid_w_best_now), color = Faded, size = 10)
                BandLine(
                    conditions.bestBand?.label ?: "--",
                    conditions.bestBand?.let(conditions::outlook)
                )
            }
            if (wide) {
                Column(GlanceModifier.defaultWeight()) {
                    Label(
                        context.getString(if (up) R.string.wid_w_after_sunset else R.string.wid_w_after_sunrise),
                        color = Faded, size = 10
                    )
                    ShortwaveBand.entries.forEach { BandLine(it.label, conditions.outlookAfterSwitch(it)) }
                }
            }
        }
        conditions.report?.let {
            Label(context.getString(R.string.wid_w_source, readingTime(context, it.issued)), color = Faded, size = 9)
        }
    }
}

class PropagationWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = PropagationWidget()

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        PropagationRefresh.schedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        PropagationRefresh.cancelIfUnused(context)
    }
}

class SunWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = SunWidget()

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        PropagationRefresh.schedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        PropagationRefresh.cancelIfUnused(context)
    }
}
