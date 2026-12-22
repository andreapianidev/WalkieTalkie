package com.immaginet.talky.ui

import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Column
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.channels.PrivateChannelsScreen
import com.immaginet.talky.history.HistoryScreen
import com.immaginet.talky.live.LiveBand
import com.immaginet.talky.live.LiveBandScreen
import com.immaginet.talky.live.rooms.PocScreen
import com.immaginet.talky.live.rooms.Rooms
import com.immaginet.talky.live.rooms.RoomsScreen
import com.immaginet.talky.pairing.InviteScreen
import com.immaginet.talky.pairing.PairingHelp
import com.immaginet.talky.pro.PaywallScreen
import com.immaginet.talky.pro.ThemesPackSheet
import com.immaginet.talky.pro.YourProScreen
import com.immaginet.talky.radio.EqualizerScreen
import com.immaginet.talky.radio.RadioDial
import com.immaginet.talky.radio.RadioStation
import com.immaginet.talky.radio.SleepTimerSheet
import com.immaginet.talky.radio.StationBrowser
import com.immaginet.talky.recordings.RecordingsScreen
import com.immaginet.talky.service.TalkyForegroundService
import com.immaginet.talky.settings.TalkySettings
import com.immaginet.talky.ui.theme.LocalPalette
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

/** Fogli dal basso: sotto si continua a vedere la schermata che li ha aperti. */
val Screen.isSheet: Boolean get() = this is Screen.SleepTimer || this is Screen.ThemesPack

/** Quello che le schermate chiedono alla casa: cambiare banda, sentire una stazione. */
class HomeActions(
    val openRooms: () -> Unit,
    val listenCB: () -> Unit,
    val tryPoc: () -> Unit,
    val play: (RadioStation) -> Unit
)

/** Il punto unico in cui si montano le schermate delle altre parti dell'app. */
@Composable
fun ScreenHost(
    screen: Screen,
    service: TalkyForegroundService,
    settings: TalkySettings,
    home: HomeActions,
    onClose: () -> Unit,
    onOpen: (Screen) -> Unit
) {
    val activity = LocalActivity.current
    val radio = service.radioManager
    val onNeedPro: (String) -> Unit = { onOpen(Screen.Paywall(it)) }
    when (screen) {
        Screen.Themes -> ThemesScreen(
            settings = settings,
            onClose = onClose,
            onNeedThemes = { onOpen(Screen.ThemesPack(it)) }
        )
        Screen.WhatsNew -> WhatsNewScreen(onTry = home.tryPoc, onClose = onClose)
        is Screen.Paywall -> PaywallScreen(screen.source, onClose)
        is Screen.ThemesPack -> ThemesPackSheet(screen.themeId, onClose)
        Screen.YourPro -> YourProScreen(onClose)
        is Screen.LiveBand -> LiveBandScreen(if (screen.band == "hf") LiveBand.HF else LiveBand.CB, onNeedPro)
        Screen.Poc -> PocBand(service.rooms, home.openRooms, onNeedPro)
        Screen.Rooms -> Column {
            ScreenBar(stringResource(R.string.ios_pairing_open_rooms), onClose)
            RoomsScreen(service.rooms, onNeedPro)
        }
        Screen.StationBrowser -> StationBrowser(
            radio, onClose, onNeedPro,
            onPlay = home.play,
            onWatchVideo = activity?.let {
                { station, granted, unavailable -> AdManager.watchForStation(it, station.id, granted, unavailable) }
            }
        )
        Screen.RadioDial -> RadioDial(
            radio,
            onBrowse = { onOpen(Screen.StationBrowser) },
            onSleepTimer = { onOpen(Screen.SleepTimer) },
            onEqualizer = { onOpen(Screen.Equalizer) },
            onNeedPro = onNeedPro,
            onPlay = home.play
        )
        Screen.SleepTimer -> SleepTimerSheet(onClose, onNeedPro)
        Screen.Equalizer -> EqualizerScreen(onClose, onNeedPro)
        Screen.PrivateChannels -> PrivateChannelsScreen(
            service.walkieManager.currentChannel, service::setChannel, onClose, onNeedPro
        )
        Screen.History -> HistoryScreen(onClose, onNeedPro)
        Screen.Recordings -> RecordingsScreen(onClose, onNeedPro)
        is Screen.Invite -> InviteScreen(onClose)
        Screen.PairingHelp -> PairingHelp(
            service.walkieManager, onRooms = home.openRooms, onListenCB = home.listenCB
        )
    }
}

/** La banda POC: i canali pubblici, o la stanza se si e' dentro una. */
@Composable
private fun PocBand(rooms: Rooms, onRooms: () -> Unit, onNeedPro: (String) -> Unit) {
    val state by rooms.state.collectAsState()
    if (state.room != null) {
        RoomsScreen(rooms, onNeedPro)
        return
    }
    Column {
        TextButton(onClick = onRooms) {
            Text(stringResource(R.string.ios_pairing_open_rooms), color = LocalPalette.current.accent)
        }
        PocScreen(rooms, onNeedPro, Modifier.weight(1f))
    }
}
