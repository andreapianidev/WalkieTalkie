package com.immaginet.talky.propagation

/** Come si sente una banda adesso, dalla peggiore alla migliore. */
enum class BandOutlook {
    CLOSED, WEAK, OPEN;

    val lower: BandOutlook get() = entries[maxOf(0, ordinal - 1)]
}

/** Le bande che Talky ascolta, dalla piu' alta: la CB sta a 11 m. */
enum class ShortwaveBand(val label: String) {
    M11("11 m CB"), M20("20 m"), M40("40 m"), M80("80 m");

    /**
     * Regole da manuale del radioascolto, non una previsione: lo strato F2 regge
     * le bande alte solo di giorno e con il sole attivo, le basse si aprono la
     * notte quando lo strato D sparisce. Tempesta e blackout abbassano tutto.
     */
    fun outlook(report: SpaceReport, sunUp: Boolean, month: Int, southern: Boolean): BandOutlook {
        val sfi = report.solarFlux
        var state = when (this) {
            M11 -> {
                // Strato E sporadico d'estate: aperture brevi anche col sole quieto.
                val esSeason = if (southern) month in listOf(11, 12, 1, 2) else month in 5..8
                when {
                    !sunUp -> BandOutlook.CLOSED
                    sfi >= 120 -> BandOutlook.OPEN
                    sfi >= 95 || esSeason -> BandOutlook.WEAK
                    else -> BandOutlook.CLOSED
                }
            }
            M20 -> when {
                sunUp -> if (sfi >= 75) BandOutlook.OPEN else BandOutlook.WEAK
                sfi >= 130 -> BandOutlook.WEAK
                else -> BandOutlook.CLOSED
            }
            // Di giorno si sente vicino, di notte arriva da lontano.
            M40 -> if (sunUp) BandOutlook.WEAK else BandOutlook.OPEN
            M80 -> if (sunUp) BandOutlook.CLOSED else BandOutlook.OPEN
        }
        if (report.kp >= 7) return BandOutlook.CLOSED
        if (report.kp >= 5) state = state.lower
        if (report.blackout >= 2 && sunUp && this != M80) state = state.lower
        return state
    }
}
