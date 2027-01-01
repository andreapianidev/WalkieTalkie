package com.immaginet.talky.live.rooms

import android.content.SharedPreferences
import androidx.core.content.edit
import java.time.LocalDate

/**
 * Quello che serve a un'app dove si parla con sconosciuti: regole accettate prima di parlare, chi
 * disturba si silenzia, un server segnalato sparisce dalla lista di chi l'ha segnalato.
 */
class MumbleManners(private val prefs: SharedPreferences) {
    var rulesAccepted: Boolean
        get() = prefs.getBoolean(RULES, false)
        set(value) = prefs.edit { putBoolean(RULES, value) }

    /** Il nome nei canali. Il primo avvio ne inventa uno e lo tiene, cosi' chi ascolta lo riconosce. */
    var nickname: String
        get() = prefs.getString(NICK, null)?.takeIf { it.isNotEmpty() }
            ?: randomName().also { prefs.edit { putString(NICK, it) } }
        set(value) = prefs.edit { putString(NICK, clean(value)) }

    var lastRoom: TalkyRoom?
        get() = prefs.getString(LAST_ROOM, null)?.let(TalkyRoom::of)
        set(value) = prefs.edit { putString(LAST_ROOM, value?.code) }

    val hiddenServers: Set<String> get() = prefs.getStringSet(HIDDEN, null).orEmpty()

    fun hide(serverId: String) = prefs.edit { putStringSet(HIDDEN, hiddenServers + serverId) }

    /** Chiusi a chi non ha un certificato, dagli ultimi rifiuti. */
    val closedServers: Set<String> get() = ClosedDoors.closed(doors, LocalDate.now().toEpochDay())

    fun rememberClosed(serverId: String) =
        prefs.edit { putStringSet(CLOSED, ClosedDoors.adding(serverId, doors, LocalDate.now().toEpochDay())) }

    private val doors: Set<String> get() = prefs.getStringSet(CLOSED, null).orEmpty()

    fun isBlocked(name: String, serverId: String) = key(name, serverId) in blocked

    fun block(name: String, serverId: String) = prefs.edit { putStringSet(BLOCKED, blocked + key(name, serverId)) }

    private val blocked: Set<String> get() = prefs.getStringSet(BLOCKED, null).orEmpty()

    private fun key(name: String, serverId: String) = "$serverId|${name.lowercase()}"

    companion object {
        private const val RULES = "mumble_rules_accepted"
        private const val NICK = "mumble_nickname"
        private const val LAST_ROOM = "mumble_last_room"
        private const val BLOCKED = "mumble_blocked"
        private const val HIDDEN = "mumble_hidden_servers"
        private const val CLOSED = "mumble_closed_servers"
        const val REPORT_ADDRESS = "andreapiani.dev@gmail.com"

        private val MARKS = setOf(
            Character.NON_SPACING_MARK.toInt(),
            Character.COMBINING_SPACING_MARK.toInt(),
            Character.ENCLOSING_MARK.toInt()
        )

        private fun randomName() = "Talky-${(1000..9999).random()}"

        /** Lettere, cifre, trattino e trattino basso, al massimo 24: quello che accetta mumble-server. */
        fun clean(raw: String): String {
            val kept = StringBuilder()
            var count = 0
            raw.codePoints().forEach { c ->
                val ok = Character.isLetterOrDigit(c) || Character.getType(c) in MARKS || c == '-'.code || c == '_'.code
                if (ok && count < 24) {
                    kept.appendCodePoint(c)
                    count++
                }
            }
            return kept.toString().ifEmpty { randomName() }
        }

        /** Per i server che accettano solo nomi latini: stesso numero, cosi' si continua a riconoscerlo. */
        fun plainName(name: String): String {
            val digits = name.filter { it in '0'..'9' }.takeLast(4)
            return if (digits.length == 4) "Talky-$digits" else randomName()
        }
    }
}
