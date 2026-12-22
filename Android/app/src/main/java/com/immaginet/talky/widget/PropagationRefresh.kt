package com.immaginet.talky.widget

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import com.immaginet.talky.propagation.SpaceWeather
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.util.concurrent.TimeUnit

/**
 * Ogni ora, come la timeline di iOS: ridisegna alba e tramonto e scarica da
 * NOAA solo se la lettura e' scaduta. Senza rete resta quella salvata.
 */
class PropagationRefresh(context: Context, parameters: WorkerParameters) :
    CoroutineWorker(context, parameters) {

    override suspend fun doWork(): Result {
        val context = applicationContext
        // I widget Pro di chi non ha Pro mostrano il lucchetto: niente rete per loro.
        val wantsData = placed(context, ChannelWidgetReceiver::class.java) ||
            (TalkyWidgets.hasPro(context) && PRO_WIDGETS.any { placed(context, it) })
        if (wantsData) withContext(Dispatchers.IO) { SpaceWeather.refreshIfStale(context) }
        TalkyWidgets.redraw(context)
        return Result.success()
    }

    companion object {
        private const val PERIODIC = "talky_space_weather"
        private const val ONCE = "talky_space_weather_now"
        private val PRO_WIDGETS = listOf(PropagationWidgetReceiver::class.java, SunWidgetReceiver::class.java)

        private fun placed(context: Context, receiver: Class<*>): Boolean =
            AppWidgetManager.getInstance(context)
                .getAppWidgetIds(ComponentName(context, receiver)).isNotEmpty()

        fun schedule(context: Context) {
            WorkManager.getInstance(context).enqueueUniquePeriodicWork(
                PERIODIC,
                ExistingPeriodicWorkPolicy.KEEP,
                PeriodicWorkRequestBuilder<PropagationRefresh>(1, TimeUnit.HOURS).build()
            )
        }

        /** Appena comprato Pro: i numeri non aspettano il prossimo giro. */
        fun now(context: Context) {
            WorkManager.getInstance(context).enqueueUniqueWork(
                ONCE, ExistingWorkPolicy.KEEP, OneTimeWorkRequestBuilder<PropagationRefresh>().build()
            )
        }

        fun cancelIfUnused(context: Context) {
            val receivers = PRO_WIDGETS + ChannelWidgetReceiver::class.java
            if (receivers.none { placed(context, it) }) {
                WorkManager.getInstance(context).cancelUniqueWork(PERIODIC)
            }
        }
    }
}
