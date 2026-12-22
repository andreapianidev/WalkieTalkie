package com.immaginet.talky.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.focusable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/**
 * Il tasto per parlare: anello nero (rosso in trasmissione) e cerchio bianco,
 * come su iPhone. Non cambia mai misura, cosi' sotto il dito resta fermo.
 */
@Composable
fun PttButton(
    size: Dp,
    transmitting: Boolean,
    ready: Boolean,
    poweredOn: Boolean,
    onPress: () -> Unit,
    onRelease: () -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalPalette.current
    val press by rememberUpdatedState(onPress)
    val release by rememberUpdatedState(onRelease)
    val talking by rememberUpdatedState(transmitting)
    val description = stringResource(R.string.ui_ptt_description)
    val state = stringResource(
        when {
            transmitting -> R.string.ios_transmission_in_progress
            ready -> R.string.ptt_hint_ready
            else -> R.string.ios_no_connection
        }
    )
    val action = stringResource(if (transmitting) R.string.ui_ptt_stop else R.string.ui_ptt_start)

    Box(
        modifier = modifier
            .size(size)
            .alpha(if (poweredOn) 1f else 0.3f)
            .clip(CircleShape)
            .background(if (transmitting) Lamp.red else palette.instrument)
            .holdToTalk({ press() }, { release() })
            .focusable()
            .clearAndSetSemantics {
                contentDescription = description
                stateDescription = state
                role = Role.Button
                // Con TalkBack non si tiene premuto: un doppio tocco apre, il successivo chiude.
                onClick(label = action) {
                    if (talking) release() else press()
                    true
                }
            },
        contentAlignment = Alignment.Center
    ) {
        Column(
            modifier = Modifier
                .size(size * 0.86f)
                .clip(CircleShape)
                .background(palette.onInstrument)
                .padding(horizontal = size * 0.08f),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically)
        ) {
            FitText(
                stringResource(if (transmitting) R.string.ios_release else R.string.ios_hold),
                palette.instrument, maxSize = 16, weight = FontWeight.Bold
            )
            FitText(
                stringResource(if (transmitting) R.string.ios_to_send else R.string.ios_pressed),
                palette.instrument, maxSize = 12, weight = FontWeight.Medium
            )
            if (!transmitting) FitText(stringResource(R.string.ios_to_talk), palette.instrument, maxSize = 12, weight = FontWeight.Medium)
        }
    }
}

/** Il dito tenuto giu': si parla finche' non si alza, dovunque sia finito intanto. */
fun Modifier.holdToTalk(onPress: () -> Unit, onRelease: () -> Unit): Modifier = pointerInput(Unit) {
    awaitEachGesture {
        awaitFirstDown().consume()
        onPress()
        try {
            do {
                val event = awaitPointerEvent()
                event.changes.forEach { it.consume() }
            } while (event.changes.any { it.pressed })
        } finally {
            onRelease()
        }
    }
}
