package com.immaginet.talky.settings

/** Le novita' della versione, a chi aggiorna, una volta sola. */
object WhatsNew {
    /** La versione di cui parla il foglio: cambia insieme ai testi delle novita'. */
    const val NOTES_VERSION = "1.6"

    /**
     * Vero sulla 1.6 (e sulle 1.6.x) finche' il foglio non e' stato visto. Chi
     * installa adesso lo segna come visto alla fine dell'onboarding.
     */
    fun isPending(appVersion: String, seen: String?): Boolean =
        (appVersion == NOTES_VERSION || appVersion.startsWith("$NOTES_VERSION.")) && seen != NOTES_VERSION
}
