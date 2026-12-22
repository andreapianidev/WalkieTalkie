package com.immaginet.talky.pro

import androidx.annotation.DrawableRes
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdConfig
import com.immaginet.talky.radio.RadioManager

/**
 * Cosa da' Talky Pro, letto dalla paywall e da "il tuo Talky Pro". Rispetto a
 * iPhone manca "iPhone, iPad e Mac": gli acquisti Apple non passano su Android.
 */
enum class ProPerk(@param:DrawableRes val icon: Int, private val title: Int, private val detail: Int, private val location: Int? = null) {
    LIVE(R.drawable.ic_ui_poc, R.string.tour_perk_live_title, R.string.tour_perk_live_detail),
    WIDGETS(R.drawable.ic_ui_widgets, R.string.tour_perk_widgets_title, R.string.pro_perk_widgets_detail, R.string.pro_perk_widgets_where),
    NO_ADS(R.drawable.ic_ui_close, R.string.tour_perk_noads_title, R.string.tour_perk_noads_detail),
    STATIONS(R.drawable.ic_ui_globe, R.string.tour_perk_stations_title, R.string.tour_perk_stations_detail),
    PRIVATE_CHANNELS(R.drawable.ic_radio_lock, R.string.tour_perk_private_title, R.string.tour_perk_private_detail, R.string.tour_where_settings),
    RECORDINGS(R.drawable.ic_ui_mic, R.string.tour_perk_recordings_title, R.string.tour_perk_recordings_detail, R.string.tour_where_settings),
    HISTORY(R.drawable.ic_ui_history, R.string.tour_perk_history_title, R.string.tour_perk_history_detail, R.string.tour_where_settings),
    THEMES(R.drawable.ic_ui_palette, R.string.tour_perk_themes_title, R.string.pro_perk_themes_detail, R.string.tour_where_settings),
    SLEEP_TIMER(R.drawable.ic_radio_moon, R.string.tour_perk_sleep_title, R.string.tour_perk_sleep_detail, R.string.tour_where_settings),
    EQUALIZER(R.drawable.ic_ui_sliders, R.string.tour_perk_eq_title, R.string.tour_perk_eq_detail, R.string.tour_where_settings);

    @Composable
    fun titleText(): String =
        if (this == STATIONS) stringResource(title, RadioManager.stations.size) else stringResource(title)

    @Composable
    fun detailText(): String = stringResource(detail)

    @Composable
    fun locationText(): String? = location?.let { stringResource(it) }

    companion object {
        /** Senza pubblicita' in questa build, "niente pubblicita'" non e' un vantaggio. */
        val here: List<ProPerk> get() = entries.filter { it != NO_ADS || AdConfig.isConfigured }
    }
}
