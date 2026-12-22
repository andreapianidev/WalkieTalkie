package com.immaginet.talky.propagation

import android.content.Context
import com.immaginet.talky.R
import java.util.Locale
import java.util.TimeZone
import androidx.core.content.edit

/** L'ultima lettura NOAA salvata sul telefono, usata anche senza rete. */
object SpaceWeather {
    private const val PREFS = "talky_widget"
    private const val REPORT = "space_report"

    fun saved(context: Context): SpaceReport? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(REPORT, null)
            ?.let(SpaceReport::fromJson)

    /** Scarica solo se la lettura e' scaduta. Fuori dal thread principale. */
    fun refreshIfStale(context: Context) {
        if (saved(context)?.isStale(System.currentTimeMillis()) == false) return
        val fresh = SpaceReport.fetch() ?: return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit { putString(REPORT, fresh.toJson()) }
    }

    fun conditions(context: Context): BandConditions {
        val zone = TimeZone.getDefault()
        val spot = context.resources.openRawResource(R.raw.time_zone_spots).bufferedReader().useLines {
            ApproximatePlace.of(it, zone.id, zone.rawOffset, Locale.getDefault().country)
        }
        return BandConditions.at(System.currentTimeMillis(), spot, saved(context))
    }
}
