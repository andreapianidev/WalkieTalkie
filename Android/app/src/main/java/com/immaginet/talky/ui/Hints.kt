package com.immaginet.talky.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/** La guida al primo collegamento: sta sopra la schermata, non la sposta. */
@Composable
fun FirstRunCoach(connected: Boolean, onExplore: () -> Unit, onDismiss: () -> Unit, modifier: Modifier = Modifier) {
    val palette = LocalPalette.current
    Column(
        modifier
            .padding(12.dp)
            .widthIn(max = 480.dp)
            .shadow(8.dp)
            .background(palette.instrument)
            .padding(14.dp)
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f)) {
                Text(
                    stringResource(if (connected) R.string.ios_coach_press_ptt_title else R.string.ios_coach_no_peers_title),
                    color = palette.lcd,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    stringResource(if (connected) R.string.ios_coach_press_ptt_body else R.string.ios_coach_no_peers_body),
                    color = palette.onInstrument,
                    style = MaterialTheme.typography.bodyMedium
                )
            }
            val close = stringResource(R.string.ios_coach_dismiss)
            IconButton(onClick = onDismiss) {
                Icon(painterResource(R.drawable.ic_ui_close), close, tint = palette.onInstrument)
            }
        }
        if (!connected) {
            TextButton(onClick = onExplore) { Text(stringResource(R.string.ios_explore), color = palette.lcd) }
        }
    }
}

/**
 * Una volta sola: in alto si passa fra walkie e radio. A chi non ha nessuno
 * collegato offre subito la radio, cosi' con un tocco sente qualcosa.
 */
@Composable
fun ModeSwitchHint(onTryRadio: (() -> Unit)?, onDismiss: () -> Unit) {
    val palette = LocalPalette.current
    Box(
        Modifier
            .fillMaxSize()
            .background(palette.instrument.copy(alpha = 0.55f))
            .clickable(interactionSource = remember { MutableInteractionSource() }, indication = null, onClick = onDismiss),
        contentAlignment = Alignment.Center
    ) {
        Column(
            Modifier
                .padding(32.dp)
                .widthIn(max = 420.dp)
                .fillMaxWidth()
                .clip(MaterialTheme.shapes.large)
                .background(palette.surface.compositeOver(palette.background))
                .padding(20.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            Icon(painterResource(R.drawable.ic_ui_antenna), null, tint = palette.text)
            Text(stringResource(R.string.ios_mode_switch_hint), color = palette.text, textAlign = TextAlign.Center)
            if (onTryRadio != null) {
                Button(onClick = onTryRadio) { Text(stringResource(R.string.ios_mode_switch_try_radio)) }
                TextButton(onClick = onDismiss) { Text(stringResource(R.string.ios_got_it)) }
            } else {
                Button(onClick = onDismiss) { Text(stringResource(R.string.ios_got_it)) }
            }
        }
    }
}
