package com.immaginet.talky.widget

import java.net.URI

/** Dove porta un collegamento talky:// di widget, tile e scorciatoie. */
sealed interface TalkyLink {
    data object Walkie : TalkyLink
    data object Radio : TalkyLink
    data object Paywall : TalkyLink

    /** Ascolto CB (con [hz]) o onde corte (con [channelId]). */
    data class Live(val cb: Boolean, val hz: Int?, val channelId: String?) : TalkyLink

    companion object {
        const val WALKIE = "talky://walkie/channel"
        const val RADIO = "talky://radio"
        const val PAYWALL = "talky://pro"
        const val HF = "talky://live/hf"

        fun parse(link: String?): TalkyLink? {
            val uri = link?.let { runCatching { URI(it) }.getOrNull() } ?: return null
            if (!"talky".equals(uri.scheme, ignoreCase = true)) return null
            val query = uri.query.orEmpty().split('&').associate {
                it.substringBefore('=') to it.substringAfter('=', "")
            }
            return when (uri.host?.lowercase()) {
                "walkie" -> Walkie
                "radio" -> Radio
                "pro" -> Paywall
                "live" -> Live(
                    cb = uri.path.startsWith("/cb"),
                    hz = query["hz"]?.toIntOrNull(),
                    channelId = query["id"]
                )
                else -> null
            }
        }
    }
}
