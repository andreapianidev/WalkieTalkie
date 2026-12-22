package com.immaginet.talky.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.runtime.Composable
import androidx.compose.ui.res.stringResource
import com.immaginet.talky.R
import com.immaginet.talky.settings.TalkySettings
import java.io.Serializable

/**
 * Tutte le schermate che si aprono sopra o dentro le sezioni. Serializable:
 * cosi' quella aperta sopravvive alla rotazione.
 */
sealed interface Screen : Serializable {
    data object Themes : Screen
    data object WhatsNew : Screen
    data class Paywall(val source: String) : Screen
    data class ThemesPack(val themeId: String?) : Screen
    data object YourPro : Screen
    /** "hf" o "cb", dentro la schermata del walkie. */
    data class LiveBand(val band: String) : Screen
    data object Poc : Screen
    data object Rooms : Screen
    data object StationBrowser : Screen
    data object RadioDial : Screen
    data object SleepTimer : Screen
    data object Equalizer : Screen
    data object PrivateChannels : Screen
    data object History : Screen
    data object Recordings : Screen
    data class Invite(val source: String) : Screen
    data object PairingHelp : Screen
}

/** Il punto unico in cui si montano le schermate delle altre parti dell'app. */
@Composable
fun ScreenHost(
    screen: Screen,
    settings: TalkySettings,
    onClose: () -> Unit,
    onOpen: (Screen) -> Unit,
    onTryPoc: () -> Unit = {}
) {
    val onNeedPro: (String) -> Unit = { onOpen(Screen.Paywall(it)) }
    when (screen) {
        Screen.Themes -> ThemesScreen(
            settings = settings,
            onClose = onClose,
            onNeedThemes = { onOpen(Screen.ThemesPack(it)) }
        )
        Screen.WhatsNew -> WhatsNewScreen(onTry = onTryPoc, onClose = onClose)
        is Screen.Paywall -> Placeholder(R.string.ios_paywall_title, onClose) // MONTARE: PaywallScreen(screen.source, onClose)
        is Screen.ThemesPack -> Placeholder(R.string.ios_themes_pack_title, onClose) // MONTARE: ThemesPackSheet(screen.themeId, onClose)
        Screen.YourPro -> Placeholder(R.string.ios_settings_pro_title, onClose) // MONTARE: YourProScreen(onClose)
        is Screen.LiveBand -> Placeholder(R.string.ios_live_channels) // MONTARE: LiveBandScreen(screen.band, onNeedPro)
        Screen.Poc -> Placeholder(R.string.ios_live_channels) // MONTARE: PocScreen(rooms, onNeedPro)
        Screen.Rooms -> Placeholder(R.string.ios_pairing_open_rooms, onClose) // MONTARE: RoomsScreen(rooms, onNeedPro)
        Screen.StationBrowser -> Placeholder(R.string.ios_browse_stations, onClose) // MONTARE: StationBrowser
        Screen.RadioDial -> Placeholder(R.string.ios_radio_fm) // MONTARE: RadioDial
        Screen.SleepTimer -> Placeholder(R.string.ios_sleep_timer_title, onClose) // MONTARE: SleepTimerSheet
        Screen.Equalizer -> Placeholder(R.string.ios_settings_personalization_equalizer_title, onClose) // MONTARE: EqualizerScreen
        Screen.PrivateChannels -> Placeholder(R.string.ios_private_channels_title, onClose) // MONTARE: PrivateChannelsScreen
        Screen.History -> Placeholder(R.string.ios_settings_personalization_history_title, onClose) // MONTARE: HistoryScreen
        Screen.Recordings -> Placeholder(R.string.ios_settings_personalization_recordings_title, onClose) // MONTARE: RecordingsScreen
        is Screen.Invite -> Placeholder(R.string.ios_invite_title, onClose) // MONTARE: InviteScreen
        Screen.PairingHelp -> Placeholder(R.string.ios_pairing_help_title) // MONTARE: PairingHelp
    }
}

/** Finche' la schermata vera non c'e': titolo, e chiusura se e' a tutto schermo. */
@Composable
private fun Placeholder(title: Int, onClose: (() -> Unit)? = null) {
    Column {
        if (onClose != null) ScreenBar(stringResource(title), onClose) else SectionTitle(stringResource(title))
    }
}
