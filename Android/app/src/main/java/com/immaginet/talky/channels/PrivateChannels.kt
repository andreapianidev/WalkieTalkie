package com.immaginet.talky.channels

import android.content.Context
import android.content.SharedPreferences
import androidx.core.content.edit
import com.immaginet.talky.protocol.PrivateChannelId
import com.immaginet.talky.protocol.TalkyProtocol

enum class JoinError { PRO_REQUIRED, EMPTY_NAME, SHORT_PASSWORD }

/** Le regole di PrivateChannelManager.swift: canali privati solo Pro, uscire sempre. */
object PrivateChannelRules {
    fun check(isPro: Boolean, name: String, password: String): JoinError? = when {
        !isPro -> JoinError.PRO_REQUIRED
        name.isBlank() -> JoinError.EMPTY_NAME
        password.length < PrivateChannelId.MIN_PASSWORD_LENGTH -> JoinError.SHORT_PASSWORD
        else -> null
    }
}

/** Il canale scelto, ricordato fra un avvio e l'altro come su iPhone. */
class PrivateChannels private constructor(private val prefs: SharedPreferences) {
    var channelId: String
        get() = prefs.getString("channelId", null) ?: TalkyProtocol.DEFAULT_CHANNEL
        set(value) = prefs.edit { putString("channelId", value) }

    var channelName: String
        get() = prefs.getString("channelName", null).orEmpty()
        set(value) = prefs.edit { putString("channelName", value) }

    companion object {
        fun of(context: Context) = PrivateChannels(
            context.applicationContext.getSharedPreferences("talky_channels", Context.MODE_PRIVATE)
        )
    }
}
