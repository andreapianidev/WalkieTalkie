package com.immaginet.talky.live.rooms

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/** I canali POC pubblici: il server collegato in alto, sotto quelli con qualcuno dentro. */
@Composable
fun PocScreen(rooms: Rooms, onNeedPro: (String) -> Unit, modifier: Modifier = Modifier) {
    val state by rooms.state.collectAsState()
    val palette = LocalPalette.current
    LaunchedEffect(rooms) { rooms.openPoc() }
    ProPromptEffect(rooms, state.proPrompt, onNeedPro)

    Column(
        modifier.fillMaxSize().background(palette.background).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("POC", Modifier.weight(1f), color = palette.text, fontSize = 22.sp, fontWeight = FontWeight.Bold)
            TextButton(rooms::rescan, enabled = !state.scouting) {
                Text(stringResource(R.string.ios_live_refresh), color = palette.accent)
            }
        }
        // Fuori dalla lista che scorre: scorrendo non si deve perdere il dito sul tasto.
        if (state.room == null) TalkPanel(rooms, state)
        if (state.outOfFreeTime && state.room == null) {
            AccentButton(stringResource(R.string.ios_live_pro_discover), { onNeedPro("free_time") })
        }
        LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (state.scouting) item { CircularProgressIndicator(Modifier.size(24.dp), color = palette.accent) }
            items(state.servers, key = { it.server.id }) { entry ->
                val selected = state.room == null && entry.server == state.chosen
                Column(
                    Modifier
                        .fillMaxWidth()
                        .background(palette.surface, RoundedCornerShape(12.dp))
                        .border(1.dp, if (selected) palette.accent else palette.surface, RoundedCornerShape(12.dp))
                        .clickable { rooms.select(entry.server) }
                        .padding(12.dp)
                ) {
                    Text(entry.server.name, color = palette.text, fontWeight = FontWeight.SemiBold)
                    val people = stringResource(R.string.ios_live_people_online, entry.users)
                    Text(
                        listOf(entry.server.country, people).filter { it.isNotEmpty() }.joinToString(" · "),
                        color = palette.textSecondary, fontSize = 13.sp
                    )
                }
            }
            item {
                Text(stringResource(R.string.ios_live_poc_footer), color = palette.textSecondary, fontSize = 13.sp)
            }
        }
    }
}
