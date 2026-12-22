package com.immaginet.talky.pro

import android.app.Activity
import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow

/** Cosa ha comprato chi usa l'app. [known] e' false finche' Google Play non ha risposto. */
data class Ownership(
    val isPro: Boolean = false,
    val hasThemes: Boolean = false,
    val known: Boolean = false
)

/** Le offerte della paywall, come su iPhone. Gli ID sono quelli di Play Console. */
enum class Offer(val productId: String) {
    WEEKLY("talky_pro_weekly"),
    YEARLY("talky_pro_annual"),
    LIFETIME("talky_pro_lifetime"),
    THEMES("talky_themes_allpack")
}

object ProStore {
    private val owned = MutableStateFlow(Ownership())
    val ownership: StateFlow<Ownership> = owned

    val isPro: Boolean get() = owned.value.isPro
    val hasThemes: Boolean get() = owned.value.isPro || owned.value.hasThemes

    fun start(context: Context) = Unit

    fun buy(activity: Activity, offer: Offer) = Unit

    fun restore() = Unit
}
