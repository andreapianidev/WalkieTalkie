package com.immaginet.talky.live.rooms

import android.content.Context
import android.content.Intent
import android.view.View
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.Lamp
import com.immaginet.talky.ui.theme.LocalPalette

/** Le stanze private in testa all'elenco del POC: aprirne una, entrare con un codice, rientrare, invitare. */
@Composable
internal fun RoomsSection(rooms: Rooms, state: RoomsState, onDone: () -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    var typed by rememberSaveable { mutableStateOf("") }
    var wrong by rememberSaveable { mutableStateOf(false) }

    fun join() {
        val room = TalkyRoom.of(typed)
        wrong = room == null
        if (room != null) {
            rooms.joinRoom(room)
            onDone()
        }
    }

    Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text(stringResource(R.string.ios_room_header), color = palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
        val room = state.room
        if (room != null) {
            Text(room.display, color = palette.text, fontSize = 28.sp, fontFamily = FontFamily.Monospace, fontWeight = FontWeight.Bold)
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                AccentButton(stringResource(R.string.ios_room_invite), { invite(context, room) })
                TextButton(rooms::leaveRoom) { Text(stringResource(R.string.ios_room_leave), color = Lamp.red) }
            }
        } else {
            AccentButton(stringResource(R.string.ios_room_create), {
                // Senza Pro si chiude l'elenco: la proposta compare sopra la schermata.
                rooms.createRoom()
                onDone()
            }, Modifier.fillMaxWidth())
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                OutlinedTextField(
                    typed, { typed = it }, Modifier.weight(1f), singleLine = true,
                    placeholder = { Text("K7P2-QX9A", color = palette.textSecondary) },
                    keyboardOptions = KeyboardOptions(
                        capitalization = KeyboardCapitalization.Characters,
                        autoCorrectEnabled = false, imeAction = ImeAction.Go
                    ),
                    keyboardActions = KeyboardActions(onGo = { join() }),
                    colors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = palette.text, unfocusedTextColor = palette.text,
                        focusedBorderColor = palette.accent
                    )
                )
                AccentButton(stringResource(R.string.ios_room_join), ::join, enabled = typed.isNotBlank())
            }
            state.lastRoom?.let { last ->
                TextButton({
                    rooms.joinRoom(last)
                    onDone()
                }) { Text(stringResource(R.string.ios_room_rejoin, last.display), color = palette.accent) }
            }
        }
        Text(
            stringResource(if (wrong) R.string.ios_room_code_wrong else R.string.ios_room_footer),
            color = if (wrong) Lamp.red else palette.textSecondary, fontSize = 12.sp
        )
    }
}

/**
 * Chi apre una stanza vedeva un codice e un tasto, e parlava da solo: finche' dentro non c'e'
 * nessun altro qui ci sono i passi, al posto delle letture. Gli stessi di RoomGuide.swift.
 */
@Composable
internal fun RoomGuide(room: TalkyRoom) = ReadingDirection {
    val palette = LocalPalette.current
    val context = LocalContext.current
    Column(
        Modifier.fillMaxWidth().background(palette.text.copy(alpha = 0.08f), RoundedCornerShape(14.dp)).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(stringResource(R.string.guide_title), color = palette.text, fontSize = 17.sp, fontWeight = FontWeight.Bold)
        GuideStep(1, stringResource(R.string.guide_invite))
        AccentButton(stringResource(R.string.guide_send), { invite(context, room) }, Modifier.fillMaxWidth())
        GuideStep(2, stringResource(R.string.guide_join))
        GuideStep(3, stringResource(R.string.guide_talk))
    }
}

/** Schermo e tasti della radio stanno sempre da sinistra a destra: le frasi seguono la lingua. */
@Composable
internal fun ReadingDirection(content: @Composable () -> Unit) {
    val rtl = LocalConfiguration.current.layoutDirection == View.LAYOUT_DIRECTION_RTL
    CompositionLocalProvider(LocalLayoutDirection provides if (rtl) LayoutDirection.Rtl else LayoutDirection.Ltr, content = content)
}

@Composable
private fun GuideStep(number: Int, text: String) {
    val palette = LocalPalette.current
    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("$number", color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        Text(text, color = palette.text, fontSize = 15.sp)
    }
}

/** La pagina web dell'invito apre la stanza, o porta al negozio giusto chi non ha ancora Talky. */
internal fun invite(context: Context, room: TalkyRoom) {
    val text = context.getString(R.string.guide_invite_text, room.page, room.display)
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    context.startActivity(Intent.createChooser(send, context.getString(R.string.ios_room_invite)))
}
