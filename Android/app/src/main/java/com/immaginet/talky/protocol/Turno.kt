package com.immaginet.talky.protocol

/**
 * Una voce alla volta. Android manda la voce a pezzi mentre parla: con due che parlano insieme i pezzi si
 * alternavano nella stessa coda e non si capiva nessuno dei due. Si sente dal vivo il primo, l'altro si suona
 * intero appena il primo ha finito. Gemello di `Shared/Walkie/Turno.swift`.
 */
class Turno<Voce>(private val adesso: () -> Long = System::nanoTime) {
    private var inOnda: Any? = null
    private var visto = 0L
    private val inAttesa = ArrayList<Voce>()

    val aspettaQualcuno: Boolean get() = inAttesa.isNotEmpty()

    private val libero: Boolean get() = inOnda == null || adesso() - visto >= PAZIENZA_NANOS

    /** Al primo pezzo di un messaggio: vero se si puo' sentire dal vivo. */
    fun prende(chi: Any): Boolean {
        if (inOnda !== chi && !libero) return false
        inOnda = chi
        visto = adesso()
        return true
    }

    fun parla(chi: Any) {
        if (inOnda === chi) visto = adesso()
    }

    fun lascia(chi: Any) {
        if (inOnda === chi) inOnda = null
    }

    fun aspetta(voce: Voce) {
        inAttesa.add(voce)
    }

    /** Le voci intere che adesso si possono suonare, nell'ordine in cui sono finite. */
    fun pronte(): List<Voce> {
        if (!libero) return emptyList()
        return inAttesa.toList().also { inAttesa.clear() }
    }

    companion object {
        /** Chi tace da tanto senza aver chiuso il messaggio lascia il turno. */
        const val PAZIENZA_NANOS = 2_000_000_000L
    }
}
