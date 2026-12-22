package com.immaginet.talky.ui.theme

import android.content.Context
import android.media.AudioManager
import android.media.ToneGenerator

enum class ThemeSound { TRANSMIT_START, CHANNEL_CHANGE, RECEPTION_START }

/**
 * I suoni dei temi, con gli stessi abbinamenti di iOS. Li' sono suoni di sistema,
 * qui toni brevi: con il telefono in silenzioso tacciono, come su iPhone.
 */
object ThemeSounds {
    private var tones: ToneGenerator? = null

    fun tone(pack: SoundPack?, sound: ThemeSound): Int? = when (pack to sound) {
        SoundPack.MORSE to ThemeSound.TRANSMIT_START -> ToneGenerator.TONE_PROP_BEEP
        SoundPack.SONAR to ThemeSound.CHANNEL_CHANGE -> ToneGenerator.TONE_PROP_PROMPT
        SoundPack.SONAR to ThemeSound.RECEPTION_START -> ToneGenerator.TONE_PROP_BEEP
        SoundPack.RADIO to ThemeSound.CHANNEL_CHANGE -> ToneGenerator.TONE_DTMF_D
        SoundPack.GLITCH to ThemeSound.TRANSMIT_START -> ToneGenerator.TONE_PROP_NACK
        SoundPack.SYNTH to ThemeSound.CHANNEL_CHANGE -> ToneGenerator.TONE_PROP_ACK
        else -> null
    }

    fun play(context: Context, theme: TalkyTheme, sound: ThemeSound) {
        val tone = tone(theme.soundPack, sound) ?: return
        val ringer = context.getSystemService(AudioManager::class.java)?.ringerMode
        if (ringer != AudioManager.RINGER_MODE_NORMAL) return
        // ToneGenerator puo' rifiutarsi se il sistema ha finito le tracce audio.
        val generator = tones ?: runCatching { ToneGenerator(AudioManager.STREAM_SYSTEM, 60) }.getOrNull()
            ?.also { tones = it } ?: return
        generator.startTone(tone, 90)
    }
}
