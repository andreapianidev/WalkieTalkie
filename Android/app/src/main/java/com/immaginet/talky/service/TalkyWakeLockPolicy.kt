package com.immaginet.talky.service

object TalkyWakeLockPolicy {
    /** Nelle stanze la voce arriva dalla rete: a processore fermo il collegamento cade. */
    fun shouldHold(isTransmitting: Boolean, roomOpen: Boolean = false): Boolean = isTransmitting || roomOpen
}
