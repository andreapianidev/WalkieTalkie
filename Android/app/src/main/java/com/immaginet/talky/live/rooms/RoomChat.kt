package com.immaginet.talky.live.rooms

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.Lamp
import com.immaginet.talky.ui.theme.LocalPalette
import java.text.DateFormat
import java.util.Date

/** Sotto il tasto per parlare: apre i messaggi e fa leggere l'ultimo arrivato. Come RoomChat.swift. */
@Composable
internal fun RoomChatButton(state: RoomsState, onOpen: () -> Unit) {
    val palette = LocalPalette.current
    val title = stringResource(R.string.chat_title)
    val last = state.notes.lastOrNull { !it.mine }?.takeIf { state.unreadNotes > 0 }
    ReadingDirection {
        Row(
            Modifier
                .padding(vertical = 4.dp)
                .widthIn(max = 420.dp)
                .clip(CircleShape)
                .background(palette.text.copy(alpha = 0.08f))
                .clickable(role = Role.Button, onClickLabel = title, onClick = onOpen)
                .padding(horizontal = 14.dp, vertical = 10.dp),
            Arrangement.spacedBy(8.dp), Alignment.CenterVertically
        ) {
            Icon(painterResource(R.drawable.ic_ui_chat), null, Modifier.size(18.dp), palette.text)
            Text(
                if (last == null) title else "${last.sender}: ${last.text}", Modifier.weight(1f, fill = false),
                palette.text, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis
            )
            if (state.unreadNotes > 0) {
                Text(
                    "${state.unreadNotes}",
                    Modifier.background(palette.accent, CircleShape).padding(horizontal = 7.dp, vertical = 1.dp),
                    palette.background, fontSize = 11.sp, fontWeight = FontWeight.Bold
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun RoomChatSheet(rooms: Rooms, state: RoomsState, onClose: () -> Unit) {
    val palette = LocalPalette.current
    DisposableEffect(rooms) {
        rooms.readNotes(true)
        onDispose { rooms.readNotes(false) }
    }
    ModalBottomSheet(
        onDismissRequest = onClose, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = palette.background
    ) {
        ReadingDirection { RoomChat(state, rooms::writeNote, rooms::muteSender, onClose, Modifier.fillMaxHeight(0.9f).imePadding()) }
    }
}

@Composable
internal fun RoomChat(
    state: RoomsState,
    onWrite: (String) -> Boolean,
    onMute: (RoomNote) -> Unit,
    onClose: () -> Unit,
    modifier: Modifier = Modifier
) {
    val palette = LocalPalette.current
    val list = rememberLazyListState()
    LaunchedEffect(state.notes.lastOrNull()?.id) {
        if (state.notes.isNotEmpty()) list.animateScrollToItem(state.notes.lastIndex)
    }
    // La tastiera accorcia l'elenco e coprirebbe gli ultimi arrivati.
    val height by remember { derivedStateOf { list.layoutInfo.viewportSize.height } }
    LaunchedEffect(height) {
        if (state.notes.isNotEmpty()) list.scrollToItem(state.notes.lastIndex)
    }
    Column(modifier.fillMaxWidth()) {
        Row(Modifier.padding(start = 20.dp, end = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            Text(stringResource(R.string.chat_title), Modifier.weight(1f), palette.text, fontSize = 20.sp, fontWeight = FontWeight.Bold)
            TextButton(onClose) { Text(stringResource(R.string.chat_close), color = palette.accent) }
        }
        if (state.notes.isEmpty()) {
            Box(Modifier.weight(1f).fillMaxWidth().padding(32.dp), Alignment.Center) {
                Text(stringResource(R.string.chat_empty), color = palette.textSecondary, fontSize = 15.sp, textAlign = TextAlign.Center)
            }
        } else {
            LazyColumn(Modifier.weight(1f).fillMaxWidth().padding(horizontal = 16.dp), list, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                items(state.notes, key = { it.id }) { Bubble(it, onMute) }
            }
        }
        Composer(state, onWrite)
    }
}

@Composable
private fun Bubble(note: RoomNote, onMute: (RoomNote) -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    var menu by remember { mutableStateOf(false) }
    val time = remember(note.at) { DateFormat.getTimeInstance(DateFormat.SHORT).format(Date(note.at)) }
    Column(
        Modifier.fillMaxWidth().padding(start = if (note.mine) 40.dp else 0.dp, end = if (note.mine) 0.dp else 40.dp),
        horizontalAlignment = if (note.mine) Alignment.End else Alignment.Start,
        verticalArrangement = Arrangement.spacedBy(3.dp)
    ) {
        Text(if (note.mine) time else "${note.sender} · $time", color = palette.textSecondary, fontSize = 12.sp)
        SelectionContainer {
            Text(
                note.text,
                Modifier
                    .background(if (note.mine) palette.accent else palette.text.copy(alpha = 0.1f), RoundedCornerShape(14.dp))
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                if (note.mine) palette.background else palette.text, fontSize = 16.sp
            )
        }
        // Chi disturba si silenzia e si segnala dal suo messaggio, senza cercare.
        if (!note.mine) {
            Box {
                Text(
                    stringResource(R.string.ios_mumble_safety),
                    Modifier.clickable(role = Role.Button) { menu = true }.padding(vertical = 4.dp),
                    palette.textSecondary, fontSize = 12.sp
                )
                DropdownMenu(menu, onDismissRequest = { menu = false }) {
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.chat_mute, note.sender)) },
                        onClick = {
                            menu = false
                            onMute(note)
                        }
                    )
                    DropdownMenuItem(
                        text = { Text(stringResource(R.string.chat_report)) },
                        onClick = {
                            menu = false
                            mailReport(context, "private room", "message", "${note.sender}: ${note.text}")
                        }
                    )
                }
            }
        }
    }
}

@Composable
private fun Composer(state: RoomsState, onWrite: (String) -> Boolean) {
    val palette = LocalPalette.current
    var draft by rememberSaveable { mutableStateOf("") }
    var failed by remember { mutableStateOf(false) }
    // Mentre ci si ricollega non si sa chi c'e': non si dice "sei solo", e non si invia.
    val alone = state.inRoom && state.audience == 0
    val length = remember(draft) { RoomNote.oneLine(draft).length }
    val tooLong = length > RoomNote.MAX_LENGTH
    val canSend = state.inRoom && (state.audience ?: 0) > 0 && length > 0 && !tooLong
    fun send() {
        if (!canSend) return
        failed = !onWrite(draft)
        if (!failed) draft = ""
    }
    Column(Modifier.fillMaxWidth().padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        if (alone || failed) {
            Text(
                stringResource(if (alone) R.string.guide_title else R.string.chat_failed),
                color = if (alone) palette.textSecondary else Lamp.red, fontSize = 12.sp
            )
        }
        if (tooLong) Text("$length/${RoomNote.MAX_LENGTH}", color = Lamp.red, fontSize = 12.sp)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
            OutlinedTextField(
                draft, { draft = it }, Modifier.weight(1f), singleLine = true,
                placeholder = { Text(stringResource(R.string.chat_write), color = palette.textSecondary) },
                keyboardOptions = KeyboardOptions(capitalization = KeyboardCapitalization.Sentences, imeAction = ImeAction.Send),
                keyboardActions = KeyboardActions(onSend = { send() }),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedTextColor = palette.text, unfocusedTextColor = palette.text,
                    focusedBorderColor = palette.accent, cursorColor = palette.accent
                )
            )
            AccentButton(stringResource(R.string.chat_send), ::send, enabled = canSend)
        }
    }
}
