package com.immaginet.talky.live.rooms

/**
 * Un messaggio scritto in una stanza privata. Il server lo passa a chi c'e' in quel momento e non
 * lo conserva: vive finche' si resta nella stanza. Come RoomNote in LiveTypes.swift.
 */
data class RoomNote(val id: Long, val sender: String, val text: String, val mine: Boolean, val at: Long) {
    companion object {
        const val MAX_LENGTH = 500
        /** Quanti se ne tengono in memoria, i piu' recenti. */
        const val KEPT = 200

        private val SPACES = Regex("\\s+")

        /** Una riga sola, che il server altrimenti accorcerebbe da se', senza spezzare una faccina a meta'. */
        fun tidy(raw: String): String {
            val line = oneLine(raw)
            if (line.length <= MAX_LENGTH) return line
            val end = if (line[MAX_LENGTH - 1].isHighSurrogate()) MAX_LENGTH - 1 else MAX_LENGTH
            return line.substring(0, end)
        }

        fun oneLine(raw: String) = raw.trim().replace(SPACES, " ")

        /** Per Mumble il testo e' HTML: < > & viaggiano come entita'. */
        fun toWire(text: String) = text.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

        fun fromWire(text: String) =
            tidy(text.replace("&lt;", "<").replace("&gt;", ">").replace("&quot;", "\"").replace("&amp;", "&"))
    }
}
