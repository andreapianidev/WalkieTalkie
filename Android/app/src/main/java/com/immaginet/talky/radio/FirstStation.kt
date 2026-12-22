package com.immaginet.talky.radio

/** Quale radio parte a chi non ne ha mai ascoltata una (FirstStation.swift). */
object FirstStation {
    /** Musica senza confini, su server che rispondono da tutto il mondo. */
    private val anywhere = listOf(332, 330, 213)

    /** Paesi senza una radio gratuita loro, ma con una nella loro lingua o di casa loro. */
    private val kindred = mapOf("Brasile" to listOf(226)) +
        listOf("Messico", "Colombia", "Cile", "Perù", "Uruguay", "Cuba", "Venezuela")
            .associateWith { listOf(27, 225) }

    /**
     * Le stazioni da provare in ordine: due del Paese, quelle affini, quelle buone ovunque. Solo fra
     * le gratuite: la prima radio non puo' finire sulla pagina di Talky Pro.
     */
    fun candidates(country: String, free: List<RadioStation>): List<RadioStation> {
        val home = free.filter { it.country == country }.map { it.id }.take(2)
        return (home + kindred[country].orEmpty() + anywhere).distinct()
            .mapNotNull { id -> free.firstOrNull { it.id == id } }
    }
}
