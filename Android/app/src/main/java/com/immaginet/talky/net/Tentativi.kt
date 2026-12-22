package com.immaginet.talky.net

/** Le stesse attese di WalkieTalkie/Pairing/Tentativi.swift per i collegamenti TALKY1. */
object Tentativi {
    /** Giri per ogni serie, compreso il primo. */
    const val MASSIMO = 3

    /** Attesa prima del giro [numero]: 2 s prima del secondo, 5 prima del terzo. */
    fun attesaMillis(numero: Int): Long = if (numero <= 2) 2_000 else 5_000
}

/** Perche' un telefono trovato non si e' collegato nemmeno dopo i giri automatici. */
enum class Motivo { SCADUTO, NEGOZIAZIONE }

/**
 * Quando far ripartire da capo la ricerca se non si trova nessuno: NSD, come il
 * browser Multipeer, a volte smette di vedere gli altri finche' non riparte.
 */
object RipartenzaRicerca {
    const val PRIMA_MILLIS = 15_000L
    const val POI_OGNI_MILLIS = 30_000L
    const val MASSIMO = 4

    fun tocca(inizio: Long, ultima: Long?, fatte: Int, ora: Long): Boolean = when {
        fatte >= MASSIMO -> false
        ultima == null -> ora - inizio >= PRIMA_MILLIS
        else -> ora - ultima >= POI_OGNI_MILLIS
    }
}
