package com.immaginet.talky.firebase

import android.content.Context
import android.os.Build
import android.os.Bundle
import androidx.core.content.edit
import com.google.firebase.FirebaseApp
import com.google.firebase.analytics.FirebaseAnalytics
import com.google.firebase.crashlytics.FirebaseCrashlytics
import com.immaginet.talky.BuildConfig

/**
 * Gli eventi hanno i nomi di iOS. Nei parametri mai nomi di dispositivi o di
 * persone, ne' canali privati.
 */
object FirebaseManager {

    private val EMULATORS = setOf("ranchu", "goldfish")
    private var analytics: FirebaseAnalytics? = null

    fun init(app: FirebaseApp) {
        analytics = FirebaseAnalytics.getInstance(app.applicationContext)
        // Le nostre prove non sono clienti: ne' le build di prova ne' gli emulatori.
        analytics?.setAnalyticsCollectionEnabled(!BuildConfig.DEBUG && Build.HARDWARE !in EMULATORS)
        FirebaseCrashlytics.getInstance().setCrashlyticsCollectionEnabled(true)
    }

    fun trackEvent(eventName: String, params: Map<String, Any> = emptyMap()) {
        val bundle = Bundle().apply {
            params.forEach { (key, value) ->
                if (value is Int) putLong(key, value.toLong()) else putString(key, value.toString())
            }
        }
        analytics?.logEvent(eventName, bundle)
    }

    /** Gli eventi "first_" partono una volta per installazione. */
    fun once(context: Context, eventName: String, params: Map<String, Any> = emptyMap()) {
        val prefs = context.getSharedPreferences("talky_first_events", Context.MODE_PRIVATE)
        if (prefs.getBoolean(eventName, false)) return
        prefs.edit { putBoolean(eventName, true) }
        trackEvent(eventName, params)
    }

    fun recordNonFatal(error: Throwable) {
        FirebaseCrashlytics.getInstance().recordException(error)
    }
}
