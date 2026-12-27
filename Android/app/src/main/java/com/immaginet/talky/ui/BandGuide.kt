package com.immaginet.talky.ui

import androidx.activity.compose.BackHandler
import androidx.annotation.DrawableRes
import androidx.annotation.StringRes
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Button
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/** Una pagina della guida: la scena, il testo, e sotto i segni della scena o le cose che ci si chiede. */
private class GuidePage(
    val scene: BandScene,
    @param:StringRes val title: Int,
    @param:StringRes val body: Int,
    val legend: List<Pair<String, Int>> = emptyList(),
    val facts: List<Pair<Int, Int>> = emptyList()
)

private val screenPage = GuidePage(
    BandScene.SCREEN, R.string.band_screen_title, R.string.band_screen_body,
    legend = listOf("1" to R.string.band_screen_1, "2" to R.string.band_screen_2, "3" to R.string.band_screen_3)
)

private val hfPages = listOf(
    GuidePage(
        BandScene.SKIP, R.string.band_hf_what_title, R.string.band_hf_what_body,
        facts = listOf(
            R.drawable.ic_ui_history to R.string.band_hf_fact_hours,
            R.drawable.ic_ui_volume_down to R.string.band_hf_fact_hiss,
            R.drawable.ic_ui_list to R.string.band_hf_fact_list
        )
    ),
    GuidePage(
        BandScene.HUNT, R.string.band_hf_hunt_title, R.string.band_hf_hunt_body,
        facts = listOf(
            R.drawable.ic_ui_timer to R.string.band_hf_fact_wait,
            R.drawable.ic_ui_people to R.string.band_fact_another,
            R.drawable.ic_ui_plane to R.string.band_hf_fact_none
        )
    ),
    screenPage
)

private val cbPages = listOf(
    GuidePage(
        BandScene.TRUCK, R.string.band_cb_what_title, R.string.band_cb_what_body,
        facts = listOf(
            R.drawable.ic_ui_sun to R.string.band_cb_fact_day,
            R.drawable.ic_ui_truck to R.string.band_cb_fact_19,
            R.drawable.ic_ui_volume_down to R.string.band_cb_fact_quiet
        )
    ),
    GuidePage(
        BandScene.CHANNELS, R.string.band_cb_hunt_title, R.string.band_cb_hunt_body,
        facts = listOf(
            R.drawable.ic_ui_timer to R.string.band_cb_fact_wait,
            R.drawable.ic_ui_people to R.string.band_fact_another,
            R.drawable.ic_ui_antenna to R.string.band_cb_fact_none
        )
    ),
    screenPage,
    GuidePage(
        BandScene.KEYS, R.string.band_cb_keys_title, R.string.band_cb_keys_body,
        legend = listOf(
            "SQL" to R.string.band_key_sql, "AM" to R.string.band_key_mode,
            "DX" to R.string.band_key_dx, "SCAN" to R.string.band_key_scan
        )
    )
)

private val pocPages = listOf(
    GuidePage(
        BandScene.SERVER, R.string.band_poc_what_title, R.string.band_poc_what_body,
        facts = listOf(
            R.drawable.ic_ui_people to R.string.band_poc_fact_name,
            R.drawable.ic_radio_lock to R.string.band_poc_fact_rooms
        )
    ),
    GuidePage(
        BandScene.CROWD, R.string.band_poc_choose_title, R.string.band_poc_choose_body,
        facts = listOf(
            R.drawable.ic_ui_volume_down to R.string.band_poc_fact_quiet,
            R.drawable.ic_ui_refresh to R.string.band_poc_fact_refresh
        )
    ),
    GuidePage(
        BandScene.TALK, R.string.band_poc_talk_title, R.string.band_poc_talk_body,
        facts = listOf(
            R.drawable.ic_ui_warning to R.string.band_poc_fact_private,
            R.drawable.ic_ui_mic to R.string.band_poc_fact_mic,
            R.drawable.ic_ui_volume_up to R.string.band_poc_fact_listen
        )
    )
)

/**
 * Cosa sono HF, CB e POC, con le scene di [BandStage]. Si apre da sola la prima volta che si sceglie
 * una banda, poi dal tasto "Come funziona". L'ultimo tasto fa quello che la guida ha appena spiegato.
 */
@Composable
fun BandGuide(band: WalkieBand, onStart: () -> Unit, onClose: () -> Unit) {
    val palette = LocalPalette.current
    val pages = when (band) {
        WalkieBand.CB -> cbPages
        WalkieBand.POC -> pocPages
        else -> hfPages
    }
    var index by rememberSaveable { mutableIntStateOf(0) }
    val last = index == pages.lastIndex
    BackHandler(enabled = index > 0) { index-- }

    Column(Modifier.fillMaxSize()) {
        ScreenBar("${stringResource(band.label)} · ${stringResource(R.string.band_guide_open)}", onClose)
        key(index) {
            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 12.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) { Page(pages[index]) }
        }
        Row(
            Modifier.fillMaxWidth().padding(vertical = 10.dp),
            horizontalArrangement = Arrangement.spacedBy(7.dp, Alignment.CenterHorizontally)
        ) {
            pages.indices.forEach {
                Box(
                    Modifier.size(width = if (it == index) 22.dp else 7.dp, height = 7.dp)
                        .background(palette.text.copy(alpha = if (it == index) 1f else 0.25f), CircleShape)
                )
            }
        }
        Row(
            Modifier.fillMaxWidth().padding(start = 20.dp, end = 20.dp, bottom = 16.dp),
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            if (index > 0) {
                OutlinedButton(onClick = { index-- }, Modifier.heightIn(min = 52.dp)) {
                    Text(stringResource(R.string.band_back), color = palette.text)
                }
            }
            Button(onClick = { if (last) onStart() else index++ }, Modifier.weight(1f).heightIn(min = 52.dp)) {
                val next = if (!last) R.string.band_next else if (band == WalkieBand.POC) R.string.band_poc_open else R.string.voice_someone
                Text(stringResource(next), fontWeight = FontWeight.Bold)
            }
        }
    }
}

@Composable
private fun Page(page: GuidePage) {
    val palette = LocalPalette.current
    BandStage(page.scene)
    Text(
        stringResource(page.title), Modifier.semantics { heading() }, palette.text,
        style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold
    )
    Text(stringResource(page.body), color = palette.text)
    page.legend.forEach { (sign, words) ->
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(
                Modifier.widthIn(min = if (page.legend.size > 3) 58.dp else 30.dp).background(palette.instrument, CircleShape)
                    .padding(horizontal = 8.dp, vertical = 5.dp),
                contentAlignment = Alignment.Center
            ) { Text(sign, color = palette.lcd, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold, fontFamily = FontFamily.Monospace) }
            Text(stringResource(words), color = palette.text, style = MaterialTheme.typography.bodyMedium)
        }
    }
    page.facts.forEach { (icon, words) -> Fact(icon, words) }
}

@Composable
private fun Fact(@DrawableRes icon: Int, @StringRes words: Int) {
    val palette = LocalPalette.current
    Row(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(44.dp).background(palette.instrument, RoundedCornerShape(11.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(icon), null, Modifier.size(22.dp), palette.lcd)
        }
        Text(stringResource(words), color = palette.text, style = MaterialTheme.typography.bodyMedium)
    }
}
