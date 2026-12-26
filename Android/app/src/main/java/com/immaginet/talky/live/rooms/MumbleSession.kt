package com.immaginet.talky.live.rooms

enum class LiveProblem { FULL, REFUSED, DOWN, CLOSED, TIMEOUT, NEEDS_CERTIFICATE }

sealed interface MumbleEvent {
    data object Online : MumbleEvent
    data class Refused(val problem: LiveProblem) : MumbleEvent
    data class Dropped(val problem: LiveProblem) : MumbleEvent
    data class Talker(val name: String?) : MumbleEvent
    data class Audience(val count: Int) : MumbleEvent
    data class Channel(val name: String) : MumbleEvent
    data class MayTalk(val allowed: Boolean) : MumbleEvent
    data class InRoom(val inside: Boolean) : MumbleEvent

    /** Un messaggio scritto da un altro nella stanza. */
    data class Note(val sender: String, val text: String) : MumbleEvent

    /** Un pacchetto Opus di chi ha la parola. */
    class Voice(val opus: ByteArray) : MumbleEvent
}

/**
 * Il protocollo, senza rete: entra nel canale o nella stanza, tiene chi parla e il muto.
 * Come su un canale PTT parla uno alla volta: la voce di altri si scarta finche' il passaggio in
 * corso non finisce. Si parla solo dove il server da' il permesso Speak a chi entra senza
 * registrarsi. Non e' thread safe: lo chiude a chiave [MumbleClient].
 */
class MumbleSession(
    private val server: MumbleServer,
    private val wantedChannel: String,
    var username: String,
    private val room: TalkyRoom?,
    private val osVersion: String,
    private val send: (ByteArray) -> Unit,
    private val emit: (MumbleEvent) -> Unit,
    /** Chiude il collegamento e ne apre un altro (nome rifiutato). */
    private val redial: () -> Unit,
    private val close: () -> Unit,
    private val isBlocked: (name: String) -> Boolean,
    private val now: () -> Long
) {
    private class ChannelInfo(val id: Int, var parent: Int? = null, var name: String = "")
    private class UserInfo(var name: String = "", var channel: Int = 0)

    private var linked = false
    private var serverVersion = 0L
    private var session: Int? = null
    private var synced = false
    private var renamed = false
    private var plainNamed = false
    private val channels = HashMap<Int, ChannelInfo>()
    private val users = HashMap<Int, UserInfo>()
    private var lastHeard = 0L
    private var lastPing = 0L
    private var maxBandwidth: Int? = null

    private var floor: Int? = null
    private var floorHeard = 0L

    private val permissions = HashMap<Int, Int>()
    /** Muto o soppresso da un amministratore. */
    private var silencedByServer = false
    private var mayTalk = false
    /** Il passaggio in corso, col numero dato da [beginTalking]: un passaggio chiuso non tocca il nuovo. */
    private var over: Int? = null
    private var overs = 0
    private var unmuted = false
    private var lastOverEnd: Long? = null
    /** In unita' da 10 ms, come il contatore dei client Mumble. */
    private var sequence = 0L

    private var roomSince: Long? = null
    private var keeperAsked = false
    private var roomChannel: String? = null
    private var inRoom = false

    private val usesProtobuf get() = serverVersion >= MumbleControl.PROTOBUF_VOICE

    /** Il collegamento TLS e' aperto. */
    fun opened() {
        linked = true
        lastHeard = now()
        lastPing = now()
        send(MumbleControl.version(osVersion))
        send(MumbleControl.authenticate(username, listOfNotNull(room?.token)))
    }

    /** Il collegamento non si e' aperto. */
    fun failed() {
        hangUp()
        emit(MumbleEvent.Dropped(LiveProblem.TIMEOUT))
    }

    /** Il server ha chiuso. */
    fun closed() {
        if (!linked) return
        hangUp()
        emit(MumbleEvent.Dropped(LiveProblem.CLOSED))
    }

    /** Ogni 200 ms. */
    fun tick() {
        val t = now()
        if (linked) {
            if (t - lastPing > PING_EVERY) {
                lastPing = t
                send(MumbleControl.ping(t))
            }
            if (t - lastHeard > SILENCE_LIMIT) {
                hangUp()
                emit(MumbleEvent.Dropped(LiveProblem.TIMEOUT))
                return
            }
            val end = lastOverEnd
            val me = session
            if (unmuted && over == null && end != null && t - end > UNMUTE_HOLD && me != null) {
                send(MumbleControl.selfMute(me, true))
                unmuted = false
            }
        }
        if (floor != null && t - floorHeard > OVER_GAP) endOfOver()
        val since = roomSince
        if (since != null && t - since > ROOM_PATIENCE) {
            hangUp()
            emit(MumbleEvent.Refused(LiveProblem.DOWN))
        }
    }

    fun receive(frame: MumbleFrame) {
        if (!linked) return
        lastHeard = now()
        if (frame.type == MumbleType.UDP_TUNNEL) {
            voice(frame.body)
            return
        }
        val f = ProtoFields.parse(frame.body) ?: return
        when (frame.type) {
            MumbleType.VERSION -> serverVersion = MumbleControl.serverVersion(f)
            MumbleType.REJECT -> rejected(f.int(1))
            MumbleType.SERVER_SYNC -> serverSync(f)
            MumbleType.PERMISSION_QUERY -> {
                if (f.bool(3) == true) permissions.clear()
                val channel = f.int(1)
                val mask = f.int(2)
                if (channel != null && mask != null) permissions[channel] = mask
                reportMayTalk()
            }
            MumbleType.PERMISSION_DENIED -> denied(f)
            MumbleType.TEXT_MESSAGE -> {
                keeperSaid(f)
                noteArrived(f)
            }
            MumbleType.CHANNEL_STATE -> {
                val id = f.int(1) ?: return
                val c = channels.getOrPut(id) { ChannelInfo(id) }
                f.int(2)?.let { c.parent = it }
                f.string(3)?.let { c.name = it }
                if (room != null && synced && roomChannel != null && c.name == roomChannel) enterChannel()
            }
            MumbleType.CHANNEL_REMOVE -> f.int(1)?.let { channels.remove(it) }
            MumbleType.USER_STATE -> userState(f)
            MumbleType.USER_REMOVE -> {
                val s = f.int(1) ?: return
                if (s == session) {
                    hangUp()
                    emit(MumbleEvent.Dropped(LiveProblem.REFUSED))
                    return
                }
                users.remove(s)
                if (floor == s) endOfOver()
                reportAudience()
            }
        }
    }

    private fun serverSync(f: ProtoFields) {
        session = f.int(1)
        synced = true
        f.int(2)?.takeIf { it > 0 }?.let { maxBandwidth = it }
        f.int(4)?.let { permissions[0] = it }
        session?.let { send(MumbleControl.selfMute(it, true)) }
        emit(MumbleEvent.Online)
        enterChannel()
    }

    private fun hangUp() {
        if (linked) close()
        linked = false
        reset()
    }

    private fun reset() {
        synced = false
        session = null
        channels.clear()
        users.clear()
        serverVersion = 0
        maxBandwidth = null
        endOfOver()
        permissions.clear()
        silencedByServer = false
        over = null
        unmuted = false
        lastOverEnd = null
        roomSince = null
        keeperAsked = false
        setInRoom(false)
        reportMayTalk()
    }

    private fun rejected(type: Int?) {
        if (type == REJECT_NAME_IN_USE && !renamed) {
            // Spesso e' una nostra sessione fantasma: un altro tentativo con un suffisso.
            renamed = true
            username += (10..99).random()
            linked = false
            reset()
            redial()
            return
        }
        if (type == REJECT_BAD_NAME && !plainNamed) {
            // Molti server pubblici accettano solo lettere latine.
            plainNamed = true
            username = MumbleManners.plainName(username)
            linked = false
            reset()
            redial()
            return
        }
        hangUp()
        emit(
            MumbleEvent.Refused(
                when (type) {
                    REJECT_FULL -> LiveProblem.FULL
                    REJECT_NO_CERTIFICATE -> LiveProblem.NEEDS_CERTIFICATE
                    else -> LiveProblem.REFUSED
                }
            )
        )
    }

    private fun userState(f: ProtoFields) {
        val s = f.int(1) ?: return
        val u = users.getOrPut(s) { UserInfo() }
        f.string(3)?.let { u.name = it }
        f.int(5)?.let { u.channel = it }
        if (s == session) {
            if (f.has(6) || f.has(8)) silencedByServer = f.bool(6) == true || f.bool(8) == true
            if (f.has(5)) {
                reportChannel()
                send(MumbleControl.permissionQuery(u.channel))
                updateInRoom()
            }
            reportMayTalk()
        }
        reportAudience()
    }

    /** Entra nel canale scelto, altrimenti in quello con piu' persone. In una stanza lo dice il custode. */
    private fun enterChannel() {
        val me = session ?: return
        if (!synced || !linked) return
        if (room != null) {
            enterRoom(room, me)
            return
        }
        val target = channels.values.firstOrNull { it.name.equals(wantedChannel, ignoreCase = true) } ?: busiest()
        if (target != null && users[me]?.channel != target.id) {
            send(MumbleControl.join(me, target.id))
        } else {
            users[me]?.let { send(MumbleControl.permissionQuery(it.channel)) }
        }
        reportChannel()
        reportAudience()
    }

    private fun enterRoom(room: TalkyRoom, me: Int) {
        if (roomSince == null && !inRoom) roomSince = now()
        val here = roomChannel?.let(::roomChannelId)
        if (here != null) {
            if (users[me]?.channel != here) send(MumbleControl.join(me, here))
            updateInRoom()
            reportChannel()
            reportAudience()
            return
        }
        // Nome ancora da sapere, o stanza tolta dal custode: lo dice lui.
        if (keeperAsked) return
        val keeper = keeperSession()
        if (keeper == null) {
            hangUp()
            emit(MumbleEvent.Refused(LiveProblem.DOWN))
            return
        }
        keeperAsked = true
        send(MumbleControl.text(keeper, "room ${room.token}"))
    }

    /** Le risposte del custode alla domanda "room". */
    private fun keeperSaid(f: ProtoFields) {
        if (room == null) return
        val actor = f.int(1) ?: return
        if (actor != keeperSession()) return
        val words = f.string(5)?.split(' ')?.filter { it.isNotEmpty() } ?: return
        when (words.firstOrNull()) {
            "ok" -> if (words.size == 2 && TalkyRoom.isChannelName(words[1])) {
                roomChannel = words[1]
                keeperAsked = false
                enterChannel()
            }
            "slow", "no" -> {
                hangUp()
                emit(MumbleEvent.Refused(LiveProblem.REFUSED))
            }
        }
    }

    /**
     * Un messaggio scritto a tutta la stanza da chi c'e' dentro. Quelli privati e quelli di chi si
     * e' silenziato non si mostrano.
     */
    private fun noteArrived(f: ProtoFields) {
        val here = users[session]?.channel ?: return
        if (!inRoom || f.int(3) != here) return
        val actor = f.int(1)?.takeIf { it != session } ?: return
        val from = users[actor]?.takeIf { it.channel == here } ?: return
        if (isBlocked(from.name)) return
        val text = f.string(5)?.let(RoomNote::fromWire).orEmpty()
        if (text.isNotEmpty()) emit(MumbleEvent.Note(from.name, text))
    }

    /** Falso se non si e' dentro o non c'e' nessuno a leggere: il server non conserva niente. */
    fun write(text: String): Boolean {
        val here = users[session]?.channel ?: return false
        if (!inRoom || !linked || users.none { it.key != session && it.value.channel == here }) return false
        send(MumbleControl.textToChannel(here, RoomNote.toWire(text)))
        return true
    }

    /**
     * Un no del server. Sui canali pubblici si resta dove si e'; nella stanza invece restare
     * nella radice vorrebbe dire sembrare in linea senza sentire niente.
     */
    private fun denied(f: ProtoFields) {
        if (room == null) return
        val full = f.int(5) == DENY_CHANNEL_FULL
        val inRoomChannel = f.int(2)?.let { it == roomChannel?.let(::roomChannelId) } ?: false
        val keeperUnreachable = f.int(1) == TEXT_PERMISSION
        if (!full && !inRoomChannel && !keeperUnreachable) return
        hangUp()
        emit(MumbleEvent.Refused(if (full) LiveProblem.FULL else LiveProblem.REFUSED))
    }

    private fun roomChannelId(name: String): Int? =
        channels.values.firstOrNull { it.name == name && (it.parent ?: 0) == 0 }?.id

    private fun keeperSession(): Int? = users.entries.firstOrNull { it.value.name == "SuperUser" }?.key

    private fun updateInRoom() {
        val here = roomChannel?.let(::roomChannelId)
        setInRoom(room != null && here != null && users[session]?.channel == here)
    }

    private fun setInRoom(inside: Boolean) {
        if (inside) roomSince = null
        if (inside == inRoom) return
        inRoom = inside
        emit(MumbleEvent.InRoom(inside))
    }

    private fun busiest(): ChannelInfo? {
        val counts = users.filterKeys { it != session }.values.groupingBy { it.channel }.eachCount()
        return counts.entries
            .filter { (id, _) -> channels[id]?.let { !isIdle(it.name) } ?: false }
            .maxByOrNull { it.value }
            ?.let { channels[it.key] }
    }

    private fun reportChannel() {
        val here = users[session]?.channel ?: return
        emit(MumbleEvent.Channel(channels[here]?.name ?: wantedChannel))
    }

    private fun reportAudience() {
        val here = users[session]?.channel ?: return
        emit(MumbleEvent.Audience(users.count { it.key != session && it.value.channel == here }))
    }

    private fun voice(packet: ByteArray) {
        if (over != null) return
        val v = VoicePacket.parse(packet, usesProtobuf) ?: return
        if (floor != null && floor != v.session) return
        val name = users[v.session]?.name
        if (name != null && isBlocked(name)) return
        if (floor == null) {
            // Un terminatore da solo non apre un passaggio.
            if (v.opus.isEmpty()) return
            floor = v.session
            emit(MumbleEvent.Talker(name ?: "#${v.session}"))
        }
        floorHeard = now()
        if (v.opus.isNotEmpty()) emit(MumbleEvent.Voice(v.opus))
        if (v.last) endOfOver()
    }

    private fun endOfOver() {
        if (floor == null) return
        floor = null
        emit(MumbleEvent.Talker(null))
    }

    /** Il permesso Speak vale nel canale dove siamo; finche' non si sa, vale quello della radice. */
    private fun reportMayTalk() {
        var ok = false
        val here = users[session]?.channel
        if (synced && here != null && !silencedByServer) {
            val mask = permissions[here] ?: permissions[0] ?: 0
            ok = mask and MumbleControl.SPEAK_PERMISSION != 0
        }
        if (ok == mayTalk) return
        mayTalk = ok
        emit(MumbleEvent.MayTalk(ok))
    }

    /** Il bitrate che sta nella banda del server: il server conta 32 byte in piu' per pacchetto, 50 al secondo. */
    fun voiceBitRate(): Int {
        val bandwidth = maxBandwidth ?: return MAX_BITRATE
        return ((bandwidth * 0.85).toInt() - 12_800).coerceIn(MIN_BITRATE, MAX_BITRATE)
    }

    /** Il numero del passaggio, null se qui non si puo' parlare. */
    fun beginTalking(): Int? {
        val me = session ?: return null
        if (!mayTalk || !linked) return null
        endOfOver()
        over = ++overs
        if (!unmuted) {
            send(MumbleControl.selfMute(me, false))
            unmuted = true
        }
        return overs
    }

    /** Un pacchetto Opus del passaggio [id]. */
    fun sendVoice(opus: ByteArray, id: Int) {
        if (over != id || !linked) return
        sequence += (OpusToc.samples(opus) ?: FRAME_SAMPLES) / SAMPLES_PER_SEQUENCE
        tunnel(opus, last = false)
    }

    /** Pacchetto di chiusura. Il muto torna dopo [UNMUTE_HOLD] senza passaggi. */
    fun endTalking(id: Int) {
        if (over != id) return
        over = null
        lastOverEnd = now()
        if (!linked) return
        sequence += FRAME_SAMPLES / SAMPLES_PER_SEQUENCE
        tunnel(ByteArray(0), last = true)
    }

    private fun tunnel(opus: ByteArray, last: Boolean) =
        send(MumbleFramer.frame(MumbleType.UDP_TUNNEL, VoicePacket.outgoing(opus, sequence, last, usesProtobuf)))

    /** Al custode: comincia un passaggio, avvisa chi della stanza non e' collegato. */
    fun keeperTalk() {
        if (room == null || !synced || !linked) return
        val keeper = keeperSession() ?: return
        send(MumbleControl.text(keeper, "talk ${room.token} $username"))
    }

    /** Al custode: il gettone Firebase con cui svegliare Talky quando qui si parla. */
    fun keeperRing(pushToken: String): Boolean {
        if (room == null || !inRoom || !linked) return false
        val keeper = keeperSession() ?: return false
        send(MumbleControl.text(keeper, "ptt ${room.token} $pushToken fcm $username"))
        return true
    }

    /** Il nome di chi parla adesso, chiudendo il suo passaggio; null se non parla nessuno. */
    fun cutTalker(): String? {
        val name = users[floor]?.name ?: return null
        endOfOver()
        return name
    }

    companion object {
        const val PING_EVERY = 15_000L
        const val SILENCE_LIMIT = 45_000L
        const val OVER_GAP = 500L
        /**
         * Quanto si resta senza muto dopo un passaggio. Il server pubblico conta i cambi di stato
         * nel limite di messaggi (1 al secondo): chi fa botta e risposta lo supererebbe.
         */
        const val UNMUTE_HOLD = 8_000L
        const val ROOM_PATIENCE = 15_000L
        const val MAX_BITRATE = 32_000
        private const val MIN_BITRATE = 8_000
        private const val FRAME_SAMPLES = 960
        private const val SAMPLES_PER_SEQUENCE = 480
        private const val REJECT_BAD_NAME = 2
        private const val REJECT_NAME_IN_USE = 5
        private const val REJECT_FULL = 6
        private const val REJECT_NO_CERTIFICATE = 7
        private const val DENY_CHANNEL_FULL = 9
        /** Il permesso negato quando non si puo' scrivere al custode (TextMessage). */
        private const val TEXT_PERMISSION = 0x200

        /** Canali da non scegliere da soli: chi c'e' dentro non parla. */
        fun isIdle(name: String): Boolean {
            val n = name.lowercase()
            return listOf("afk", "away", "idle", "abwesend", "sleep").any { it in n }
        }
    }
}
