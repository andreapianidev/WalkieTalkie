package com.immaginet.talky.live

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import kotlin.random.Random
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** LiteRT esiste solo per Android: che il modello si apra e risponda si vede solo su un apparecchio. */
@RunWith(AndroidJUnit4::class)
class YamnetTest {
    @Test
    fun hissIsNotSpeech() {
        val yamnet = Yamnet(InstrumentationRegistry.getInstrumentation().targetContext)
        val random = Random(1)
        val hiss = FloatArray(SpeechEar.WINDOW) { random.nextFloat() * 0.2f - 0.1f }
        yamnet.speech(hiss)
        val start = System.nanoTime()
        val score = yamnet.speech(hiss)
        println("yamnet: hiss $score in ${(System.nanoTime() - start) / 1_000_000} ms")
        assertTrue("$score", score in 0f..SpeechEar.NOT_SPEAKING.toFloat())
    }
}
