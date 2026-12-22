package com.immaginet.talky.service

import android.annotation.SuppressLint
import android.content.pm.ServiceInfo
import android.os.Build

object TalkyForegroundTypePolicy {
    @SuppressLint("InlinedApi")
    private const val MICROPHONE = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE

    /**
     * Ogni tipo solo per quello che il servizio sta davvero facendo. Con niente
     * di attivo resta connectedDevice: startForeground va chiamato comunque dopo
     * startForegroundService, e senza tipo Android 14 chiude il processo.
     */
    fun types(
        walkieListening: Boolean,
        playingAudio: Boolean,
        recording: Boolean,
        // Android 10 non conosce il tipo microfono e lo rifiuterebbe: li' il microfono non ha bisogno di dichiararsi.
        knowsMicrophone: Boolean = Build.VERSION.SDK_INT >= Build.VERSION_CODES.R
    ): Int {
        var types = 0
        if (walkieListening) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
        if (playingAudio) types = types or ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
        if (recording && knowsMicrophone) types = types or MICROPHONE
        return if (types == 0) ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE else types
    }

    /**
     * Il microfono si dichiara solo col permesso e partendo da app visibile
     * (Android 14 lancia SecurityException); una volta preso resta in background.
     */
    fun mayRecord(wanted: Boolean, granted: Boolean, appVisible: Boolean, alreadyRecording: Boolean): Boolean =
        wanted && granted && (appVisible || alreadyRecording)
}
