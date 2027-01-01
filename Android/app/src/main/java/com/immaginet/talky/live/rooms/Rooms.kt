package com.immaginet.talky.live.rooms

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioManager
import android.os.Build
import android.os.SystemClock
import androidx.core.content.edit
import com.immaginet.talky.firebase.Fault
import com.immaginet.talky.firebase.Faults
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.radio.SoundBands
import java.io.File
import java.time.LocalDate
import java.util.Locale
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.cancel
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.runInterruptible
import kotlinx.coroutines.withContext

enum class LinkState { IDLE, CONNECTING, ONLINE, FAILED }

data class PocServer(val server: MumbleServer, val users: Int)

data class RoomsState(
    /** La banda e' accesa: stanza o POC pubblico. */
    val active: Boolean = false,
    val room: TalkyRoom? = null,
    val lastRoom: TalkyRoom? = null,
    val inRoom: Boolean = false,
    /** I messaggi scritti nella stanza da quando ci si e' entrati. */
    val notes: List<RoomNote> = emptyList(),
    val unreadNotes: Int = 0,
    /** La finestra dei messaggi e' davanti: quelli che arrivano sono gia' letti. */
    val readingNotes: Boolean = false,
    val link: LinkState = LinkState.IDLE,
    val problem: LiveProblem? = null,
    val servers: List<PocServer> = emptyList(),
    /** Il server pubblico scelto da chi usa Talky: ci si collega solo dopo una scelta. */
    val chosen: MumbleServer? = null,
    val scouting: Boolean = false,
    val channelName: String = "",
    val talker: String? = null,
    val audience: Int? = null,
    val level: Float = 0f,
    val canTalk: Boolean = false,
    val talking: Boolean = false,
    val micDenied: Boolean = false,
    /** null con Pro e nelle stanze, dove non si conta. */
    val freeSecondsLeft: Int? = null,
    val outOfFreeTime: Boolean = false,
    /** Fermato perche' l'app e' andata in background senza Pro. */
    val suspended: Boolean = false,
    /** Perche' proporre Pro: "room", "free_time" o "background". Si consuma con [Rooms.proShown]. */
    val proPrompt: String? = null
)

/**
 * Stanze private e canali POC pubblici (la parte POC di LiveRadio.swift). Si usa dal thread
 * principale. Il servizio in primo piano la tiene viva e la chiude con [close].
 */
class Rooms(
    context: Context,
    private val isPro: () -> Boolean = { ProStore.isPro },
    /** Segnalazione di un server: id e motivo, per le statistiche. */
    private val onReport: (server: String, reason: String) -> Unit = { _, _ -> }
) {
    private val appContext = context.applicationContext
    private val prefs = appContext.getSharedPreferences("talky_rooms", Context.MODE_PRIVATE)
    val manners = MumbleManners(prefs)
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val bell = RoomBell(appContext)
    /** Il custode ha il gettone: si puo' lasciare la stanza in silenzio, sara' lui a chiamare. */
    var bellHung = false
        private set
    private val directoryCache = File(appContext.cacheDir, "mumble.xml")

    private val current = MutableStateFlow(RoomsState(lastRoom = manners.lastRoom))
    val state: StateFlow<RoomsState> = current.asStateFlow()

    private var client: MumbleClient? = null
    private var player: VoicePlayer? = null
    private var mic: MumbleMic? = null
    /** Cambia a ogni collegamento: gli eventi di quello vecchio si ignorano. */
    @Volatile private var generation = 0
    private var wasOnline = false
    private var tries = 0
    private var onlineAt = 0L
    /** Nella stanza ci si era gia' entrati: se cade la rete si insiste per rientrarci. */
    private var wasInRoom = false
    private var listening: Job? = null
    private var scout: Job? = null
    private var scoutedAt = 0L
    /** Server che non hanno risposto: non tornano in lista finche' non si aggiorna. */
    private val badServers = mutableSetOf<String>()

    init {
        scope.launch { ProStore.ownership.collect { entitlementsChanged() } }
        scope.launch { RoomBell.renewed.collect { hangBell() } }
    }

    private val value get() = current.value

    /** I messaggi sono di una stanza sola: cambiando stanza, o uscendo, spariscono. */
    private fun change(edit: RoomsState.() -> RoomsState) = current.update { old ->
        val new = old.edit()
        if (new.room == old.room) new else new.copy(notes = emptyList(), unreadNotes = 0)
    }

    private var noteIds = 0L

    fun readNotes(reading: Boolean) = change { copy(readingNotes = reading, unreadNotes = if (reading) 0 else unreadNotes) }

    /** Scrive a chi e' nella stanza. Falso se non e' partito, e il testo resta a chi scrive. */
    fun writeNote(raw: String): Boolean {
        val text = RoomNote.tidy(raw)
        if (text.isEmpty() || value.room == null || !manners.rulesAccepted || client?.write(text) != true) return false
        keep(manners.nickname, text, mine = true)
        return true
    }

    private fun keep(sender: String, text: String, mine: Boolean) {
        val note = RoomNote(noteIds++, sender, text, mine, System.currentTimeMillis())
        change {
            copy(
                notes = (notes + note).takeLast(RoomNote.KEPT),
                unreadNotes = if (mine || readingNotes) unreadNotes else unreadNotes + 1
            )
        }
    }

    /** Chi ha scritto quel messaggio non si legge e non si sente piu'. */
    fun muteSender(note: RoomNote) {
        if (value.room == null || note.mine) return
        manners.block(note.sender, TalkyRoom.SERVER.id)
        if (value.talker == note.sender) muteTalker()
        change {
            val rest = notes.filterNot { !it.mine && it.sender == note.sender }
            copy(notes = rest, unreadNotes = minOf(unreadNotes, rest.count { !it.mine }))
        }
    }

    /** Si entra nella schermata POC: si torna sul server scelto, o si legge la lista senza entrare. */
    val soundBands = SoundBands()

    fun openPoc() {
        if (value.active) {
            // Puo' essere cominciato un giorno nuovo con i minuti di ieri finiti.
            entitlementsChanged()
            if (value.room == null && value.chosen == null && stale()) scoutPoc()
            return
        }
        change { copy(active = true, suspended = false) }
        refreshFreeTime()
        if (value.outOfFreeTime && value.room == null) {
            change { copy(proPrompt = "free_time") }
            return
        }
        if (value.room != null || value.chosen != null) connect()
        if (value.room == null && (value.servers.isEmpty() || stale())) scoutPoc()
    }

    /** Spegne la banda: si passa a un'altra banda o si scollega. */
    fun stop() {
        forgetBell()
        halt()
    }

    private fun halt() {
        scout?.cancel()
        disconnect()
        change { copy(active = false, room = null, suspended = false, scouting = false, link = LinkState.IDLE, problem = null) }
    }

    /** Via dal server pubblico scelto, restando sulla lista. */
    fun leaveServer() {
        disconnect()
        change { copy(chosen = null, link = LinkState.IDLE, problem = null) }
    }

    /** Il servizio si chiude: la stanza resta quella, e il custode puo' ancora chiamare. */
    fun close() {
        halt()
        scope.cancel()
    }

    /** Stanza in silenzio con Talky chiusa: ci si scollega e si aspetta il custode. */
    fun doze() {
        if (!value.active || value.suspended || value.room == null || value.talking) return
        disconnect()
        change { copy(suspended = true, link = LinkState.IDLE) }
    }

    /** Il custode ha chiamato: di nuovo nella stanza, anche in un processo appena nato. */
    fun wake() {
        val room = value.room ?: manners.lastRoom ?: return
        if (value.active && !value.suspended && value.room == room && value.link != LinkState.FAILED) return
        joinRoom(room)
    }

    private fun forgetBell() {
        bellHung = false
        bell.forget()
    }

    private fun hangBell() {
        val room = value.room ?: return
        if (!value.inRoom || !isPro()) return
        val gen = generation
        bell.hang(room) { token -> if (gen == generation) bellHung = client?.keeperRing(token) == true }
    }

    fun select(server: MumbleServer) {
        forgetBell()
        change { copy(chosen = server, room = null) }
        refreshFreeTime()
        if (value.outOfFreeTime) {
            disconnect()
            change { copy(link = LinkState.IDLE, proPrompt = "free_time") }
            return
        }
        change { copy(active = true, suspended = false) }
        tries = 0
        connect()
    }

    /** Il server pubblico accanto nell'elenco. */
    fun step(delta: Int) {
        val servers = value.servers
        if (servers.isEmpty()) return
        val at = servers.indexOfFirst { it.server == value.chosen }
        val from = if (at >= 0) at else if (delta > 0) -1 else 0
        select(servers[(from + delta).mod(servers.size)].server)
    }

    fun rescan() {
        forgetBell()
        disconnect()
        badServers.clear()
        change { copy(active = true, room = null, chosen = null, servers = emptyList(), link = LinkState.IDLE, problem = null) }
        scoutPoc()
    }

    /** Aprire una stanza e' di Talky Pro; entrarci con un invito no. */
    fun createRoom() {
        if (!isPro()) {
            change { copy(proPrompt = "room") }
            return
        }
        joinRoom(TalkyRoom.make())
    }

    fun joinRoom(room: TalkyRoom) {
        scout?.cancel()
        if (manners.lastRoom != room) forgetBell()
        manners.lastRoom = room
        change { copy(active = true, room = room, lastRoom = room, suspended = false, scouting = false) }
        refreshFreeTime()
        tries = 0
        wasInRoom = false
        connect()
    }

    /** Fuori dalla stanza, di nuovo sui canali pubblici, dove i minuti si contano. */
    fun leaveRoom() {
        if (value.room == null) return
        forgetBell()
        disconnect()
        change { copy(room = null, link = LinkState.IDLE, problem = null) }
        refreshFreeTime()
        if (value.outOfFreeTime) {
            change { copy(proPrompt = "free_time") }
            return
        }
        resume()
    }

    fun proShown() = change { copy(proPrompt = null) }

    /** L'app va in background senza Pro: l'ascolto si ferma, la scelta resta. */
    fun suspendForBackground() {
        if (!value.active || value.suspended || isPro()) return
        scout?.cancel()
        disconnect()
        change { copy(suspended = true, scouting = false, link = LinkState.IDLE) }
    }

    fun resumeFromBackground() {
        if (!value.suspended) return
        refreshFreeTime()
        if (value.outOfFreeTime && value.room == null) return
        change { copy(suspended = false, proPrompt = if (isPro()) proPrompt else "background") }
        resume()
    }

    /** Pro comprato o scaduto, o giorno nuovo: se l'ascolto era fermo per i minuti, riparte. */
    fun entitlementsChanged() {
        if (isPro()) hangBell() else if (ProStore.ownership.value.known) forgetBell()
        val wasOut = value.outOfFreeTime
        refreshFreeTime()
        if (wasOut && !value.outOfFreeTime && value.active) {
            if (value.proPrompt == "free_time") proShown()
            resume()
        }
    }

    fun hasMicPermission() =
        appContext.checkSelfPermission(Manifest.permission.RECORD_AUDIO) == PackageManager.PERMISSION_GRANTED

    fun micRefused() = change { copy(micDenied = true) }

    /** Tasto premuto: microfono acceso finche' non si rilascia. */
    fun startTalking() {
        val from = client ?: return
        if (!value.canTalk || value.talking || !manners.rulesAccepted) return
        if (!hasMicPermission()) {
            micRefused()
            return
        }
        val over = from.beginTalking() ?: return
        player?.muted = true
        change { copy(talking = true, micDenied = false) }
        if (value.room != null) from.keeperTalk()
        mic = MumbleMic(
            from.voiceBitRate(),
            onPacket = { from.sendVoice(it, over) },
            onEnd = { failed ->
                from.endTalking(over)
                if (failed) scope.launch { stopTalking() }
            }
        )
    }

    /** Rilascio, gesto annullato, app in background o parola tolta dal server. */
    fun stopTalking() {
        if (!value.talking) return
        mic?.stop()
        mic = null
        player?.muted = false
        change { copy(talking = false) }
    }

    /** Chi parla adesso non si sente piu', qui e nei collegamenti futuri. */
    fun muteTalker() {
        val server = currentServer() ?: return
        val name = client?.cutTalker() ?: return
        manners.block(name, server.id)
        change { copy(talker = null) }
    }

    /** Silenzia chi parla, registra la segnalazione e il server non compare piu' fra i canali. */
    fun report(reason: String) {
        val server = value.chosen ?: return
        muteTalker()
        onReport(server.id, reason)
        manners.hide(server.id)
        disconnect()
        change {
            val rest = servers.filterNot { it.server == server }
            copy(
                servers = rest, chosen = null, link = if (rest.isEmpty()) LinkState.FAILED else LinkState.IDLE,
                problem = if (rest.isEmpty()) LiveProblem.DOWN else null
            )
        }
    }

    private fun currentServer() = if (value.room != null) TalkyRoom.SERVER else value.chosen

    private fun resume() {
        when {
            value.room != null || value.chosen != null -> connect()
            value.servers.isEmpty() -> scoutPoc()
        }
    }

    private fun connect() {
        disconnect()
        val room = value.room
        val server = currentServer() ?: return
        if (!value.active || value.suspended) return
        val gen = generation
        wasOnline = false
        onlineAt = 0
        change {
            copy(link = LinkState.CONNECTING, problem = null, audience = null, channelName = room?.display.orEmpty())
        }
        val voice = VoicePlayer(appContext.getSystemService(AudioManager::class.java), soundBands) { level -> current.update { it.copy(level = level) } }.also { player = it }
        client = MumbleClient(
            server, "", manners.nickname, room, Build.VERSION.RELEASE,
            isBlocked = { manners.isBlocked(it, server.id) },
            onEvent = { event ->
                if (event is MumbleEvent.Voice) {
                    if (gen == generation) voice.feed(event.opus)
                } else {
                    scope.launch(Dispatchers.Main) { if (gen == generation) handle(event) }
                }
            }
        ).also { it.connect() }
    }

    private fun handle(event: MumbleEvent) {
        when (event) {
            MumbleEvent.Online -> {
                wasOnline = true
                onlineAt = SystemClock.elapsedRealtime()
                change { copy(link = LinkState.ONLINE, problem = null) }
                countListening()
            }
            is MumbleEvent.Refused -> failed(event.problem, refused = true)
            is MumbleEvent.Dropped -> failed(event.problem, refused = false)
            is MumbleEvent.Talker -> change { copy(talker = event.name, level = if (event.name == null) 0f else level) }
            is MumbleEvent.Audience -> change { copy(audience = event.count) }
            is MumbleEvent.Channel -> change { copy(channelName = room?.display ?: event.name) }
            is MumbleEvent.MayTalk -> {
                change { copy(canTalk = event.allowed) }
                if (!event.allowed) stopTalking()
            }
            is MumbleEvent.InRoom -> {
                change { copy(inRoom = event.inside) }
                if (event.inside) wasInRoom = true
                hangBell()
            }
            is MumbleEvent.Note -> keep(event.sender, event.text, mine = false)
            is MumbleEvent.Voice -> Unit
        }
    }

    private fun failed(problem: LiveProblem, refused: Boolean) {
        val inRoom = value.room != null
        if (onlineAt > 0 && SystemClock.elapsedRealtime() - onlineAt > Reconnect.HELD_MS) tries = 0
        // Messi fuori dal server si riprova una volta, senza insistere.
        val insist = wasInRoom && problem != LiveProblem.REFUSED
        val pause = Reconnect.pause(tries, inRoom, insist, refused, wasOnline)
        if (pause != null) {
            tries++
            disconnect()
            change { copy(link = LinkState.CONNECTING) }
            val gen = generation
            scope.launch {
                delay(pause * 1000L)
                if (gen == generation) connect()
            }
            return
        }
        tries = 0
        disconnect()
        val reason = problem.name.lowercase()
        if (inRoom) Faults.report(Fault.ROOM_FAILED, reason)
        // Chi vuole un certificato ha detto no per regola sua: non e' un guasto.
        else if (problem != LiveProblem.NEEDS_CERTIFICATE) Faults.report(Fault.LIVE_FAILED, "poc $reason")
        if (inRoom) {
            // La stanza non si sostituisce con un canale pubblico.
            change { copy(link = LinkState.FAILED, problem = LiveProblem.DOWN) }
            return
        }
        // Il server esce dalla lista; su un altro si va solo se lo sceglie chi usa Talky.
        val bad = value.chosen ?: return
        badServers += bad.id
        if (problem == LiveProblem.NEEDS_CERTIFICATE) {
            manners.rememberClosed(bad.id)
            FirebaseManager.trackEvent("poc_needs_certificate")
        }
        change {
            copy(servers = servers.filterNot { it.server == bad }, chosen = null, link = LinkState.FAILED, problem = problem)
        }
    }

    private fun disconnect() {
        stopTalking()
        generation++
        listening?.cancel()
        listening = null
        client?.disconnect()
        client = null
        // Un decoder nuovo a ogni collegamento: uno andato in errore non resta muto per sempre.
        player?.release()
        player = null
        change { copy(canTalk = false, inRoom = false, talker = null, level = 0f, audience = null) }
    }

    /** Conta solo l'ascolto vero, collegati e in linea. Nelle stanze non si conta. */
    private fun countListening() {
        if (listening != null) return
        listening = scope.launch {
            while (true) {
                delay(CLOCK_STEP * 1000L)
                if (value.link != LinkState.ONLINE || value.room != null || isPro()) continue
                val today = LocalDate.now().toString()
                val day = listeningDay().spend(today, CLOCK_STEP)
                prefs.edit {
                    putString(ListeningDay.DAY_KEY, day.day)
                    putInt(ListeningDay.USED_KEY, day.used)
                }
                val left = day.secondsLeft(today)
                change { copy(freeSecondsLeft = left) }
                if (left == 0) {
                    disconnect()
                    change { copy(link = LinkState.IDLE, outOfFreeTime = true, proPrompt = "free_time") }
                }
            }
        }
    }

    private fun listeningDay() = ListeningDay(
        prefs.getString(ListeningDay.DAY_KEY, "").orEmpty(),
        prefs.getInt(ListeningDay.USED_KEY, 0)
    )

    private fun refreshFreeTime() {
        val left = if (isPro() || value.room != null) null else listeningDay().secondsLeft(LocalDate.now().toString())
        change { copy(freeSecondsLeft = left, outOfFreeTime = left == 0) }
    }

    private fun stale() = System.currentTimeMillis() - scoutedAt > SCOUT_TTL

    /** Server con qualcuno collegato, col ping senza connessione. Qui non si entra da nessuna parte. */
    private fun scoutPoc() {
        scout?.cancel()
        change { copy(scouting = true, link = if (client == null) LinkState.CONNECTING else link, problem = null) }
        scout = scope.launch {
            val ordered = withContext(Dispatchers.IO) {
                val hidden = manners.hiddenServers + manners.closedServers
                MumbleDirectory.order(
                    MumbleDirectory.fetch(directoryCache).filter { it.id !in hidden },
                    Locale.getDefault().country
                )
            }
            val found = mutableListOf<PocServer>()
            for (batch in ordered.take(MAX_PINGED).chunked(PING_BATCH)) {
                found += withContext(Dispatchers.IO) {
                    coroutineScope {
                        batch.map { server ->
                            async {
                                runInterruptible { MumbleDirectory.users(server) }
                                    ?.takeIf { it > 0 }
                                    ?.let { PocServer(server, it) }
                            }
                        }.awaitAll().filterNotNull()
                    }
                }
                publish(found)
                if (found.size >= ENOUGH) break
            }
            scoutedAt = System.currentTimeMillis()
            change {
                copy(
                    scouting = false,
                    link = if (client != null) link else if (servers.isEmpty()) LinkState.FAILED else LinkState.IDLE,
                    problem = if (client == null && servers.isEmpty()) LiveProblem.DOWN else problem
                )
            }
        }
    }

    /** Il server scelto resta in lista anche se il ping non lo ritrova. */
    private fun publish(found: List<PocServer>) = change {
        var list = found.filter { it.server.id !in badServers }.sortedByDescending { it.users }
        val kept = servers.firstOrNull { it.server == chosen }
        if (kept != null && list.none { it.server == kept.server }) list = list + kept
        copy(servers = list)
    }

    private companion object {
        const val CLOCK_STEP = 5
        const val SCOUT_TTL = 600_000L
        const val PING_BATCH = 12
        const val MAX_PINGED = 96
        const val ENOUGH = 20
    }
}
