package com.immaginet.talky.service

import android.content.Context
import com.immaginet.talky.R

/** Un testo della notifica: scritto cosi' com'e' o preso dalle risorse. */
sealed interface NoticeText {
    fun read(context: Context): String

    data class Plain(val value: String) : NoticeText {
        override fun read(context: Context): String = value
    }

    data class Res(val id: Int, val args: List<Any> = emptyList()) : NoticeText {
        override fun read(context: Context): String = context.getString(
            id, *args.map { if (it is NoticeText) it.read(context) else it }.toTypedArray()
        )
    }
}

enum class NoticeChannel(val id: String) { WALKIE("talky_walkie"), RADIO("talky_radio") }

/** [STOP] spegne Talky; [STOP_PLAYBACK] ferma radio o ascolto e lascia il walkie. */
enum class NoticeAction { STOP, STOP_PLAYBACK, NEXT, MUTE, UNMUTE }

/** Cosa sta facendo il servizio in questo momento. */
data class ServiceState(
    val transmitting: Boolean = false,
    val receiving: Boolean = false,
    /** Null se la rete non dice chi parla. */
    val talker: String? = null,
    /** Null se il walkie non e' in ascolto. */
    val channel: NoticeText? = null,
    val peers: Int = 0,
    val station: String? = null,
    val dial: String = "",
    val buffering: Boolean = false,
    val work: Pair<String, String>? = null,
    val muted: Boolean = false
) {
    val keepsAlive: Boolean
        get() = transmitting || channel != null || station != null || work != null
}

data class ServiceNotice(
    val channel: NoticeChannel,
    val title: NoticeText,
    val text: NoticeText,
    val actions: List<NoticeAction>
) {
    companion object {
        fun of(state: ServiceState): ServiceNotice {
            val mute = if (state.muted) NoticeAction.UNMUTE else NoticeAction.MUTE
            val walkieTitle = state.channel?.let { NoticeText.Res(R.string.header_channel, listOf(it)) }
                ?: NoticeText.Res(R.string.notification_title)
            return when {
                state.transmitting -> ServiceNotice(
                    NoticeChannel.WALKIE, walkieTitle,
                    NoticeText.Res(R.string.notification_transmitting),
                    listOf(NoticeAction.STOP)
                )
                state.receiving -> ServiceNotice(
                    NoticeChannel.WALKIE, walkieTitle,
                    state.talker?.let { NoticeText.Res(R.string.ios_live_speaking, listOf(it)) }
                        ?: NoticeText.Res(R.string.ios_receiving_audio_message),
                    listOf(mute, NoticeAction.STOP)
                )
                state.work != null -> ServiceNotice(
                    NoticeChannel.RADIO,
                    NoticeText.Plain(state.work.first),
                    NoticeText.Plain(state.work.second),
                    listOf(NoticeAction.STOP_PLAYBACK, mute)
                )
                state.station != null -> ServiceNotice(
                    NoticeChannel.RADIO,
                    NoticeText.Plain(state.station),
                    if (state.buffering) NoticeText.Res(R.string.radio_buffering) else NoticeText.Plain(state.dial),
                    listOf(NoticeAction.STOP_PLAYBACK, NoticeAction.NEXT, mute)
                )
                state.channel != null -> ServiceNotice(
                    NoticeChannel.WALKIE, walkieTitle,
                    if (state.peers > 0) {
                        NoticeText.Res(R.string.ios_status_connected_count, listOf(state.peers))
                    } else {
                        NoticeText.Res(R.string.notification_walkie_ready, listOf(state.channel))
                    },
                    listOf(mute, NoticeAction.STOP)
                )
                else -> ServiceNotice(
                    NoticeChannel.RADIO,
                    NoticeText.Res(R.string.notification_title),
                    NoticeText.Res(R.string.notification_radio_ready),
                    listOf(NoticeAction.STOP)
                )
            }
        }
    }
}
