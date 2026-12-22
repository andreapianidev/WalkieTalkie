package com.immaginet.talky.service

import android.content.pm.ServiceInfo

object TalkyForegroundTypePolicy {
    /**
     * Ogni tipo solo per quello che il servizio sta davvero facendo. Con niente
     * di attivo resta connectedDevice: startForeground va chiamato comunque dopo
     * startForegroundService, e senza tipo Android 14 chiude il processo.
     */
    fun types(walkieListening: Boolean, playingAudio: Boolean, recording: Boolean): Int {
        var types = 0
        if (walkieListening) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
        if (playingAudio) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        if (recording) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
        return if (types == 0) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else types
    }

    /**
     * Il microfono si dichiara solo col permesso e partendo da app visibile
     * (Android 14 lancia SecurityException); una volta preso resta in background.
     */
    fun mayRecord(wanted: Boolean, granted: Boolean, appVisible: Boolean, alreadyRecording: Boolean): Boolean =
        wanted && granted && (appVisible || alreadyRecording)
}
