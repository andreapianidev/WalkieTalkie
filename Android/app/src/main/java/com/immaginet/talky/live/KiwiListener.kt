package com.immaginet.talky.live

import java.io.IOException
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.RejectedExecutionException
import java.util.concurrent.ScheduledExecutorService
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import kotlin.math.pow
import kotlin.math.sqrt

/** Livello RMS di un blocco di audio, 0...1. */
fun rms(samples: ShortArray): Float {
    if (samples.isEmpty()) return 0f
    var sum = 0.0
    for (s in samples) sum += (s / 32768.0).pow(2)
    return sqrt(sum / samples.size).toFloat()
}

/**
 * Ascolto da un KiwiSDR, come kiwirecorder: un WebSocket audio e uno per la cascata con lo stesso
 * timestamp. Le callback arrivano dai thread di lettura. Un oggetto vale un solo collegamento.
 */
class KiwiListener(
    private val receiver: KiwiReceiver,
    tuning: Tuning,
    /** Solo per la CB: decide pacchetto per pacchetto se l'audio passa. */
    private val squelch: Squelch?,
    /** Zoom della cascata (30 MHz / 2^zoom in vista). */
    spectrumZoom: Int,
    private val onAudio: (samples: ShortArray, rate: Int) -> Unit,
    private val onEvent: (LiveEvent) -> Unit
) {
    /** Scritture, keepalive e scadenze su un thread solo. */
    private val writer: ScheduledExecutorService = Executors.newSingleThreadScheduledExecutor { r ->
        Thread(r, "kiwi writer").apply { isDaemon = true }
    }

    @Volatile private var closed = false
    @Volatile private var tuning = tuning
    @Volatile private var spectrumZoom = spectrumZoom
    @Volatile private var snd: KiwiSocket? = null
    @Volatile private var wf: KiwiSocket? = null
    @Volatile private var ready = false
    @Volatile private var wfReady = false
    @Volatile private var heard = 0L
    private var failed = false
    private var spectrumTold = false
    private var tunePending = false
    private var stamp = 0L
    private var sampleRate = 12_000
    private val adpcm = ImaAdpcm()

    // Scritti dal thread della cascata, l'unico che li legge.
    private var bandwidthHz = 30_000_000.0
    private var fftSize = 1024.0
    private var zoomMax = 14.0

    fun connect() {
        emit(LiveEvent.Link(LinkState.Connecting))
        stamp = System.currentTimeMillis() / 1000
        thread(name = "kiwi snd", isDaemon = true) { runSound() }
    }

    fun disconnect() {
        if (closed) return
        closed = true
        post {
            snd?.close()
            wf?.close()
        }
        writer.shutdown()
    }

    fun tune(t: Tuning, zoom: Int = spectrumZoom) {
        tuning = t
        spectrumZoom = zoom
        // Raggruppa i giri veloci della manopola in ~25 comandi al secondo.
        synchronized(this) {
            if (tunePending) return
            tunePending = true
        }
        post(delayMs = 40) {
            synchronized(this) { tunePending = false }
            sendTune()
            sendZoom()
        }
    }

    private fun post(delayMs: Long = 0, block: () -> Unit) {
        try {
            writer.schedule({ block() }, delayMs, TimeUnit.MILLISECONDS)
        } catch (_: RejectedExecutionException) {
            // Scollegato nel frattempo: non c'e' piu' niente da mandare.
        }
    }

    private fun send(socket: KiwiSocket?, vararg commands: String) {
        if (socket == null) return
        post {
            try {
                commands.forEach(socket::send)
            } catch (_: IOException) {
                // Il thread di lettura vede la stessa caduta e la segnala.
            }
        }
    }

    private fun emit(event: LiveEvent) {
        if (!closed) onEvent(event)
    }

    @Synchronized
    private fun fail(problem: LiveProblem, refused: Boolean) {
        if (failed) return
        failed = true
        emit(LiveEvent.Link(LinkState.Failed(problem, refused)))
    }

    private fun runSound() {
        val socket = try {
            KiwiSocket.open(receiver.host, receiver.port, "/$stamp/SND")
        } catch (_: IOException) {
            fail(LiveProblem.TIMEOUT, refused = false)
            return
        }
        snd = socket
        if (closed) {
            socket.close()
            return
        }
        heard = System.nanoTime()
        send(socket, "SET auth t=kiwi p=")
        try {
            writer.scheduleWithFixedDelay(::keepAlive, 1, 1, TimeUnit.SECONDS)
        } catch (_: RejectedExecutionException) {
            socket.close()
            return
        }
        try {
            while (!closed) {
                val data = socket.read() ?: break
                heard = System.nanoTime()
                when (val frame = KiwiFrame.parse(data)) {
                    is KiwiFrame.Message -> onMessage(frame.params)
                    is KiwiFrame.Sound -> onSound(frame)
                    else -> Unit
                }
            }
        } catch (_: IOException) {
        }
        fail(LiveProblem.CLOSED, refused = false)
        socket.close()
    }

    private fun keepAlive() {
        // Alcuni accettano il collegamento e poi tacciono: senza un limite si resta in "Connessione".
        if (System.nanoTime() - heard > SILENCE_NANOS) {
            fail(LiveProblem.TIMEOUT, refused = false)
            return
        }
        runCatching { snd?.send("SET keepalive") }
        if (wfReady) runCatching { wf?.send("SET keepalive") }
    }

    private fun onMessage(p: Map<String, String?>) {
        val badPassword = p["badp"]
        when {
            "too_busy" in p -> return fail(LiveProblem.FULL, refused = true)
            badPassword != null && badPassword != "0" ->
                return fail(if (badPassword == "1") LiveProblem.FULL else LiveProblem.REFUSED, refused = true)
            "down" in p -> return fail(LiveProblem.DOWN, refused = true)
            "redirect" in p -> return fail(LiveProblem.REFUSED, refused = true)
        }
        KiwiFrame.number(p, "audio_rate", KiwiFrame.RATES)?.let { send(snd, "SET AR OK in=${it.toInt()} out=44100") }
        if ("sample_rate" !in p) return
        val rate = KiwiFrame.number(p, "sample_rate", KiwiFrame.RATES)
            ?: return fail(LiveProblem.REFUSED, refused = true)
        sampleRate = Math.round(rate).toInt()
        adpcm.reset()
        ready = true
        send(snd, "SET squelch=0 max=0", "SET genattn=0", "SET gen=0 mix=-1", "SET ident_user=Talky")
        post { sendTune() }
        // AGC lento: la voce resta stabile fra un passaggio e l'altro.
        send(snd, "SET agc=1 hang=0 thresh=-100 slope=6 decay=1000 manGain=50", "SET compression=1", "SET keepalive")
        emit(LiveEvent.Link(LinkState.Online))
        openWaterfall()
    }

    private fun onSound(frame: KiwiFrame.Sound) {
        emit(LiveEvent.Signal(frame.dBm))
        val data = frame.packet
        val pcm = if (frame.compressed) {
            adpcm.decode(data, KiwiFrame.SOUND_HEADER)
        } else {
            ShortArray((data.size - KiwiFrame.SOUND_HEADER) / 2) {
                val at = KiwiFrame.SOUND_HEADER + it * 2
                ((data[at].toInt() shl 8) or (data[at + 1].toInt() and 0xFF)).toShort()
            }
        }
        if (pcm.isEmpty()) return
        val level = rms(pcm)
        if (squelch != null) {
            val gate = squelch.feed(frame.dBm, level)
            if (gate.changed) emit(LiveEvent.SquelchChanged(gate.open))
            if (!gate.pass) {
                emit(LiveEvent.Level(0f))
                return
            }
        }
        if (closed) return
        onAudio(pcm, sampleRate)
        emit(LiveEvent.Level(minOf(1f, level * 2.2f)))
    }

    /** Si apre dopo l'audio: chi accende vuole sentire subito. */
    private fun openWaterfall() {
        if (closed) return
        val host = snd?.host ?: return
        val port = snd?.port ?: return
        // Molti Kiwi danno l'audio a otto persone e la cascata solo a tre, e non sempre lo dicono.
        post(delayMs = 6_000) { if (!spectrumTold()) dropWaterfall() }
        thread(name = "kiwi wf", isDaemon = true) {
            try {
                val socket = KiwiSocket.open(host, port, "/$stamp/W/F")
                wf = socket
                if (!closed && !spectrumTold()) {
                    send(socket, "SET auth t=kiwi p=")
                    while (!closed) {
                        when (val frame = KiwiFrame.parse(socket.read() ?: break)) {
                            is KiwiFrame.Message -> onWaterfallMessage(frame.params)
                            is KiwiFrame.Waterfall -> onWaterfall(frame)
                            else -> Unit
                        }
                    }
                }
                socket.close()
            } catch (_: IOException) {
            }
            dropWaterfall()
        }
    }

    private fun onWaterfallMessage(p: Map<String, String?>) {
        val badPassword = p["badp"]
        if ("too_busy" in p || (badPassword != null && badPassword != "0") || "down" in p) {
            dropWaterfall()
            return
        }
        KiwiFrame.number(p, "bandwidth", 1e6..1e8)?.let { bandwidthHz = it }
        KiwiFrame.number(p, "wf_fft_size", 256.0..65_536.0)?.let { fftSize = it }
        KiwiFrame.number(p, "zoom_max", 0.0..KiwiFrame.DEEPEST_ZOOM.toDouble())?.let { zoomMax = it }
        if ("wf_setup" in p && !wfReady) {
            wfReady = true
            send(wf, "SET ident_user=Talky")
            post { sendZoom() }
            // Velocita' 3 di 4: circa nove righe al secondo, senza consumare il traffico di un video.
            send(wf, "SET maxdb=-10 mindb=-110", "SET wf_speed=3", "SET wf_comp=0", "SET interp=13", "SET keepalive")
        }
    }

    private fun onWaterfall(frame: KiwiFrame.Waterfall) {
        // xBin e' contato in fette dello zoom massimo, dal bordo a 0 Hz.
        val startHz = frame.xBin * bandwidthHz / (fftSize * 2.0.pow(zoomMax))
        if (frame.zoom > KiwiFrame.DEEPEST_ZOOM || startHz > bandwidthHz) return
        synchronized(this) {
            if (!spectrumTold) {
                spectrumTold = true
                emit(LiveEvent.Spectrum(true))
            }
        }
        val binHz = bandwidthHz / (fftSize * 2.0.pow(frame.zoom))
        emit(LiveEvent.Sweep(SpectrumSweep(startHz, binHz, frame.dBm)))
    }

    @Synchronized
    private fun spectrumTold() = spectrumTold

    private fun dropWaterfall() {
        val socket = wf
        wf = null
        wfReady = false
        post { socket?.close() }
        synchronized(this) {
            if (!spectrumTold) {
                spectrumTold = true
                emit(LiveEvent.Spectrum(false))
            }
        }
    }

    private fun sendZoom() {
        if (!wfReady) return
        runCatching { wf?.send(String.format(Locale.US, "SET zoom=%d cf=%.3f", spectrumZoom, tuning.hz / 1000.0)) }
    }

    private fun sendTune() {
        if (!ready) return
        val t = tuning
        val pass = KiwiFrame.passband(t)
        val khz = String.format(Locale.US, "%.3f", t.hz / 1000.0)
        runCatching {
            snd?.send("SET mod=${KiwiFrame.modName(t.emission)} low_cut=${pass.first} high_cut=${pass.last} freq=$khz")
        }
    }

    private companion object {
        const val SILENCE_NANOS = 12_000_000_000L
    }
}
