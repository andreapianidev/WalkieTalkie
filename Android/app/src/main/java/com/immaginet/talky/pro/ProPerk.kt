package com.immaginet.talky.pro

import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdConfig
import com.immaginet.talky.radio.RadioManager

/**
 * Cosa da' Talky Pro, letto dalla paywall e da "il tuo Talky Pro". Rispetto a
 * iPhone manca "iPhone, iPad e Mac": gli acquisti Apple non passano su Android.
 */
enum class ProPerk(private val title: Int, private val detail: Int, private val location: Int? = null) {
    LIVE(R.string.tour_perk_live_title, R.string.tour_perk_live_detail),
    WIDGETS(R.string.tour_perk_widgets_title, R.string.pro_perk_widgets_detail, R.string.pro_perk_widgets_where),
    NO_ADS(R.string.tour_perk_noads_title, R.string.tour_perk_noads_detail),
    STATIONS(R.string.tour_perk_stations_title, R.string.tour_perk_stations_detail),
    PRIVATE_CHANNELS(R.string.tour_perk_private_title, R.string.tour_perk_private_detail, R.string.tour_where_settings),
    RECORDINGS(R.string.tour_perk_recordings_title, R.string.tour_perk_recordings_detail, R.string.tour_where_settings),
    HISTORY(R.string.tour_perk_history_title, R.string.tour_perk_history_detail, R.string.tour_where_settings),
    THEMES(R.string.tour_perk_themes_title, R.string.pro_perk_themes_detail, R.string.tour_where_settings),
    SLEEP_TIMER(R.string.tour_perk_sleep_title, R.string.tour_perk_sleep_detail, R.string.tour_where_settings),
    EQUALIZER(R.string.tour_perk_eq_title, R.string.tour_perk_eq_detail, R.string.tour_where_settings);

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
