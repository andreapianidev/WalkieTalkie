package com.immaginet.talky.widget

import android.appwidget.AppWidgetManager
import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.unit.DpSize
import androidx.compose.ui.unit.dp
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.LocalContext
import androidx.glance.LocalSize
import androidx.glance.action.ActionParameters
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.glance.background
import androidx.glance.currentState
import androidx.glance.layout.Alignment
import androidx.glance.layout.Box
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxHeight
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.padding
import androidx.glance.layout.width
import com.immaginet.talky.R
import com.immaginet.talky.propagation.BandConditions
import com.immaginet.talky.propagation.ShortwaveBand
import com.immaginet.talky.propagation.SpaceWeather

/** I canali che si possono mettere sul widget, come FavoriteChannel su iOS. */
enum class DialChannel(
    val bandName: String,
    val dial: String,
    val detail: String,
    val shortwave: ShortwaveBand,
    val link: String
) {
    CB19("CB", "CH 19", "27.185 AM", ShortwaveBand.M11, "talky://live/cb?hz=27185000"),
    CB9("CB", "CH 9", "27.065 AM", ShortwaveBand.M11, "talky://live/cb?hz=27065000"),
    DX27555("CB", "27.555", "MHz USB · DX", ShortwaveBand.M11, "talky://live/cb?hz=27555000"),
    // VOLMET a 5,5 MHz e WWV a 10 MHz si comportano come le bande vicine.
    SHANNON("HF", "5.505", "MHz USB · VOLMET", ShortwaveBand.M80, "talky://live/hf?id=shannon-volmet"),
    HAM40("HF", "7.150", "MHz LSB", ShortwaveBand.M40, "talky://live/hf?id=ham-40"),
    HAM20("HF", "14.250", "MHz USB", ShortwaveBand.M20, "talky://live/hf?id=ham-20"),
    WWV10("HF", "10.000", "MHz AM · WWV", ShortwaveBand.M40, "talky://live/hf?id=wwv-10")
}

private val CHANNEL = intPreferencesKey("channel")

/** Android non ha la configurazione di WidgetKit: il canale si gira dal widget. */
class NextDialChannel : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        updateAppWidgetState(context, glanceId) {
            it[CHANNEL] = ((it[CHANNEL] ?: 0) + 1) % DialChannel.entries.size
        }
        ChannelWidget().update(context, glanceId)
    }
}

class ChannelWidget : GlanceAppWidget() {
    override val sizeMode = SizeMode.Responsive(setOf(DpSize(120.dp, 110.dp), DpSize(250.dp, 110.dp)))

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        provideContent {
            val revision by TalkyWidgets.revision.collectAsState()
            val conditions = remember(revision) { SpaceWeather.conditions(context) }
            val index = currentState<Preferences>()[CHANNEL] ?: 0
            ChannelFace(DialChannel.entries[index % DialChannel.entries.size], conditions)
        }
    }
}

@Composable
private fun ChannelFace(channel: DialChannel, conditions: BandConditions) {
    val context = LocalContext.current
    val wide = LocalSize.current.width >= 250.dp
    WidgetFrame(openLink(context, channel.link)) {
        Row(GlanceModifier.fillMaxWidth().fillMaxHeight()) {
            Column(GlanceModifier.defaultWeight().fillMaxHeight()) {
                Row(GlanceModifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Label(channel.bandName, GlanceModifier.defaultWeight(), Amber, 11, bold = true, mono = true)
                    Box(
                        GlanceModifier.cornerRadius(12.dp).background(Raised)
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                            .clickable(actionRunCallback<NextDialChannel>())
                    ) { Label("▶ CH", color = Amber, size = 11, bold = true, mono = true) }
                }
                Spacer(GlanceModifier.defaultWeight())
                Label(channel.dial, color = Amber, size = 28, bold = true, mono = true)
                Label(channel.detail, color = Amber, size = 10, mono = true)
                Spacer(GlanceModifier.defaultWeight())
                BandLine(channel.shortwave.label, conditions.outlook(channel.shortwave))
                conditions.report?.let {
                    Label(
                        context.getString(R.string.wid_w_source, readingTime(context, it.issued)),
                        color = Faded, size = 9
                    )
                }
            }
            if (wide) {
                Spacer(GlanceModifier.width(12.dp))
                Column(GlanceModifier.defaultWeight().fillMaxHeight()) {
                    val up = conditions.sunUp
                    Label(
                        context.getString(if (up) R.string.wid_w_sunset else R.string.wid_w_sunrise),
                        color = Amber, size = 10, bold = true, mono = true
                    )
                    Label(
                        clock(context, if (up) conditions.sunset else conditions.sunrise),
                        size = 22, bold = true, mono = true
                    )
                    Spacer(GlanceModifier.defaultWeight())
                    Label(
                        context.getString(if (up) R.string.wid_w_after_sunset else R.string.wid_w_after_sunrise),
                        color = Faded, size = 10
                    )
                    BandLine(channel.shortwave.label, conditions.outlookAfterSwitch(channel.shortwave))
                }
            }
        }
    }
}

class ChannelWidgetReceiver : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget = ChannelWidget()

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        PropagationRefresh.schedule(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        PropagationRefresh.cancelIfUnused(context)
    }
}
