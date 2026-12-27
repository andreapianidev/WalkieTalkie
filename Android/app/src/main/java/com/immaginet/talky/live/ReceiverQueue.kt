package com.immaginet.talky.live

/** Quali ricevitori non hanno mandato lo spettro, ricordato fra un avvio e l'altro. */
interface SpectrumMemory {
    fun lacksSpectrum(id: String): Boolean
    fun note(id: String, sends: Boolean)
}

/** La fila dei ricevitori da provare, dal piu' adatto in giu'. I tempi sono in millisecondi. */
class ReceiverQueue(private val memory: SpectrumMemory, private val clock: () -> Long = System::currentTimeMillis) {
    var candidates: List<KiwiReceiver> = emptyList()
        private set
    private var index = 0
    private var spectrumHops = 0
    private val benched = HashMap<String, Long>()

    val current: KiwiReceiver? get() = candidates.getOrNull(index)

    /** I ricevitori con posti liberi, dal piu' vicino a [target]. */
    fun rank(all: List<KiwiReceiver>, target: Place) {
        candidates = around(all, target)
        index = 0
        spectrumHops = 0
    }

    /** Come [rank], senza toccare la fila. */
    fun around(all: List<KiwiReceiver>, target: Place): List<KiwiReceiver> {
        val now = clock()
        return all
            .filter { r -> r.freeSlots > 0 && benched[r.id].let { it == null || it < now } }
            // Chi di recente non ha mandato lo spettro scivola in fondo, come se fosse 5000 km piu' lontano.
            .sortedBy { it.distanceKm(target) + if (memory.lacksSpectrum(it.id)) 5000 else 0 }
            .take(10)
    }

    /** Ricevitore scelto a mano: si parte da quello, gli altri restano di riserva. */
    fun choose(id: String): Boolean {
        val at = candidates.indexOfFirst { it.id == id }
        if (at < 0) return false
        index = at
        spectrumHops = 0
        return true
    }

    /** Il ricevitore di una voce trovata passa in testa: se cade o si cambia canale si continua da qui. */
    fun adopt(receiver: KiwiReceiver) {
        candidates = listOf(receiver) + candidates.filter { it.id != receiver.id }
        index = 0
    }

    /** Durante una ricerca non ha risposto: per un po' si provano altri. */
    fun bench(receiver: KiwiReceiver) {
        benched[receiver.id] = clock() + 150_000
    }

    /** Il ricevitore corrente non va: in panchina (di piu' se ha rifiutato), si passa al successivo. */
    fun fail(refused: Boolean): Boolean {
        current?.let { benched[it.id] = clock() + if (refused) 600_000 else 150_000 }
        index++
        return current != null
    }

    /**
     * Lo spettro fa parte di quello che si promette su HF e CB: se il ricevitore non lo manda si prova il
     * successivo, fino a tre volte. Vero se si e' passati a un altro.
     */
    fun spectrum(available: Boolean): Boolean {
        val receiver = current ?: return false
        memory.note(receiver.id, available)
        if (available || spectrumHops >= 3 || index + 1 >= candidates.size) return false
        spectrumHops++
        index++
        return true
    }
}
