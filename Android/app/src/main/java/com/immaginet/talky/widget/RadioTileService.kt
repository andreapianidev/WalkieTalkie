package com.immaginet.talky.widget

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import androidx.core.content.ContextCompat
import androidx.core.net.toUri
import com.immaginet.talky.MainActivity
import com.immaginet.talky.R
import com.immaginet.talky.service.TalkyForegroundService

/** Tile delle Impostazioni rapide: play e stop dell'ultima stazione. */
class RadioTileService : TileService() {
    override fun onStartListening() {
        val tile = qsTile ?: return
        val shelf = RadioShelf.read(this)
        tile.state = if (shelf.playing) Tile.STATE_ACTIVE else Tile.STATE_INACTIVE
        tile.label = getString(R.string.header_radio_idle)
        tile.subtitle = shelf.last?.name
        tile.updateTile()
    }

    override fun onClick() {
        val shelf = RadioShelf.read(this)
        val station = shelf.last
        val locked = station != null &&
            shelf.locked(station, TalkyWidgets.hasPro(this), System.currentTimeMillis())
        when {
            shelf.playing -> send(TalkyForegroundService.stopRadioIntent(this))
            station == null -> open(TalkyLink.RADIO)
            locked -> open(TalkyLink.PAYWALL)
            else -> send(TalkyForegroundService.playIntent(this, station.id))
        }
    }

    private fun send(command: Intent) {
        // Alcune versioni negano l'avvio di un servizio in primo piano da un tile.
        runCatching { ContextCompat.startForegroundService(this, command) }
            .onFailure { open(TalkyLink.RADIO) }
    }

    private fun open(link: String) {
        val intent = Intent(this, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(link.toUri())
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startActivityAndCollapse(PendingIntent.getActivity(this, 0, intent, PendingIntent.FLAG_IMMUTABLE))
        } else {
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(intent)
        }
    }
}
