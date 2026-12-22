package com.immaginet.talky.live.rooms

import android.content.Context
import android.content.Intent
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.Lamp
import com.immaginet.talky.ui.theme.LocalPalette

private const val PLAY_PAGE = "https://play.google.com/store/apps/details?id=com.immaginet.talky.android"
private const val APP_STORE_PAGE = "https://apps.apple.com/app/id6748584483"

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

/** Il testo di iOS, con entrambi i negozi: chi e' invitato puo' avere un iPhone o un Android. */
internal fun invite(context: Context, room: TalkyRoom) {
    val text = context.getString(R.string.ios_room_invite_text, room.display, room.link, "$PLAY_PAGE $APP_STORE_PAGE")
    val send = Intent(Intent.ACTION_SEND).setType("text/plain").putExtra(Intent.EXTRA_TEXT, text)
    context.startActivity(Intent.createChooser(send, context.getString(R.string.ios_room_invite)))
}
