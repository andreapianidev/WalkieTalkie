package com.immaginet.talky.live

import android.content.Context
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel
import org.tensorflow.lite.Interpreter

/**
 * Il classificatore di suoni di Google (Apache 2.0, licenza accanto al modello): gira sul telefono, senza
 * permessi e senza mandare niente fuori. Di 521 suoni qui interessa solo la voce.
 */
class Yamnet(context: Context) {
    private val interpreter = context.assets.openFd("yamnet.tflite").use { file ->
        file.createInputStream().channel.use { it.map(FileChannel.MapMode.READ_ONLY, file.startOffset, file.length) }
    }.let { Interpreter(it, Interpreter.Options().setNumThreads(1)) }
    private val input = ByteBuffer.allocateDirect(SpeechEar.WINDOW * Float.SIZE_BYTES).order(ByteOrder.nativeOrder())
    private val scores = Array(1) { FloatArray(SOUNDS) }

    /** Un ricevitore alla volta: durante la ricerca chiedono in tanti e l'interprete e' uno solo. */
    @Synchronized
    fun speech(window: FloatArray): Float {
        input.rewind()
        input.asFloatBuffer().put(window)
        interpreter.run(input, scores)
        return scores[0][SPEECH]
    }

    private companion object {
        const val SOUNDS = 521
        const val SPEECH = 0
    }
}
