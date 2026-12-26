package com.immaginet.talky.live.rooms

import java.net.URI
import java.security.MessageDigest
import java.security.SecureRandom

data class MumbleServer(
    val name: String,
    val host: String,
    val port: Int,
    val country: String = "",
    val countryCode: String = "",
    /** SHA-256 in base64 delle chiavi ammesse; vuoto per i server pubblici, che si accettano come sono. */
    val keys: Set<String> = emptySet()
) {
    val id: String get() = "$host:$port"
}

/**
 * Una stanza privata sul server Mumble di Talky (scripts/server/talky_rooms.py). Dal codice si
 * ricava solo il token che apre la porta, e il token arriva solo al custode. Il nome del canale
 * lo sceglie il custode a caso: chi vede l'albero non risale al codice.
 */
class TalkyRoom private constructor(val code: String) {
    /** "K7P2-QX9A", come si mostra e si condivide. */
    val display: String get() = code.take(4) + "-" + code.takeLast(4)

    val token: String
        get() = MessageDigest.getInstance("SHA-256")
            .digest("talky-room-token:$code".encodeToByteArray())
            .joinToString("") { "%02x".format(it) }
            .take(32)

    /** L'impronta con cui il custode chiama la stanza nelle notifiche: il token non passa da Google. */
    val bellId: String
        get() = MessageDigest.getInstance("SHA-256")
            .digest(token.encodeToByteArray())
            .joinToString("") { "%02x".format(it) }
            .take(16)

    /** Lo stesso link di iPhone e Mac. */
    val link: String get() = "talky://room/$code"

    /** La pagina dell'invito, la stessa di iPhone e Mac. Il codice sta dopo il #: al server non arriva. */
    val page: String get() = "https://www.andreapiani.com/talky/room/#$code"

    override fun equals(other: Any?) = other is TalkyRoom && other.code == code
    override fun hashCode() = code.hashCode()

    companion object {
        /** Otto caratteri senza 0, 1, I, L, O: si dettano al telefono senza errori. */
        const val ALPHABET = "23456789ABCDEFGHJKMNPQRSTUVWXYZ"

        /** La 22 e' l'unica porta che la rete Oracle lascia passare; sulla VM va alla 64738. */
        val SERVER = MumbleServer(
            "Talky", "92.5.15.244", 22,
            // La chiave del server e quella di riserva, le stesse di iPhone e Mac (TalkyRoom.serverKeys).
            keys = setOf(
                "o1KaRlkR2sjJTd6pnU3omOhYJvvawTZF4gSH8SiaDgQ=",
                "DeEwJz9TpxpG/oSo5I0/YMVutqgWQ9hufsgAgsHs+eY="
            )
        )

        /** Il nome che il custode da' ai canali delle stanze. */
        fun isChannelName(s: String) =
            s.length == 21 && s.startsWith("room-") && s.drop(5).all { it in "0123456789abcdef" }

        fun of(raw: String): TalkyRoom? {
            val clean = raw.uppercase().filter { it in ALPHABET }
            return if (clean.length == 8) TalkyRoom(clean) else null
        }

        fun make(random: SecureRandom = SecureRandom()) =
            TalkyRoom(String(CharArray(8) { ALPHABET[random.nextInt(ALPHABET.length)] }))

        /** talky://room/K7P2QX9A, dal link d'invito. */
        fun fromLink(link: String): TalkyRoom? {
            val uri = runCatching { URI(link) }.getOrNull() ?: return null
            if (!uri.scheme.equals("talky", true) || !uri.host.equals("room", true)) return null
            return of(uri.path.orEmpty().substringAfterLast('/'))
        }
    }
}
