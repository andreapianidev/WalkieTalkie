package com.immaginet.talky.propagation

import java.util.Calendar

/** Le condizioni delle bande in un istante, da dove si trova chi guarda. */
data class BandConditions(
    /** Null se la NOAA non ha mai risposto: si dice invece di inventare. */
    val report: SpaceReport?,
    val sunUp: Boolean,
    val month: Int,
    val southern: Boolean,
    val sunrise: Long?,
    val sunset: Long?
) {
    fun outlook(band: ShortwaveBand): BandOutlook? = report?.let { band.outlook(it, sunUp, month, southern) }

    /** La stessa banda dopo il prossimo cambio fra giorno e notte. */
    fun outlookAfterSwitch(band: ShortwaveBand): BandOutlook? =
        report?.let { band.outlook(it, !sunUp, month, southern) }

    /** La banda piu' alta aperta adesso: quella dove si sente piu' lontano. */
    val bestBand: ShortwaveBand?
        get() = ShortwaveBand.entries.firstOrNull { outlook(it) == BandOutlook.OPEN }
            ?: ShortwaveBand.entries.firstOrNull { outlook(it) == BandOutlook.WEAK }

    companion object {
        fun at(now: Long, spot: Spot, report: SpaceReport?): BandConditions {
            val (rise, set) = SunPosition.nextEvents(spot, now)
            val month = Calendar.getInstance().apply { timeInMillis = now }.get(Calendar.MONTH) + 1
            return BandConditions(
                report = report,
                sunUp = SunPosition.elevation(spot, now) > -3,
                month = month,
                southern = spot.latitude < 0,
                sunrise = rise,
                sunset = set
            )
        }
    }
}
