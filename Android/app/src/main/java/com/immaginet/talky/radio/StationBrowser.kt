package com.immaginet.talky.radio

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListScope
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProBanner
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette
import java.util.Locale

private enum class BrowserTab(val title: Int) {
    ALL(R.string.ios_all_stations),
    FAVORITES(R.string.ios_favorites),
    RECENTS(R.string.ios_recents),
    NEARBY(R.string.ios_nearby)
}

/**
 * L'elenco delle stazioni. [onWatchVideo] mostra il video del pass di 3 ore: chiama il primo
 * callback a premio riscosso e il secondo se il video non c'e'. Senza, resta solo la paywall.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun StationBrowser(
    radio: RadioManager,
    onClose: () -> Unit,
    onNeedPro: (String) -> Unit,
    onPlay: (RadioStation) -> Unit = radio::playStation,
    onWatchVideo: ((RadioStation, onGranted: () -> Unit, onUnavailable: () -> Unit) -> Unit)? = null
) {
    val palette = LocalPalette.current
    val locale: Locale = LocalConfiguration.current.locales[0]
    val ownership by ProStore.ownership.collectAsState()
    val shelf by radio.library.shelf.collectAsState()
    val status by radio.status.collectAsState()
    var query by rememberSaveable { mutableStateOf("") }
    var tab by rememberSaveable { mutableStateOf(BrowserTab.ALL) }
    var open by rememberSaveable { mutableStateOf(emptyList<String>()) }
    var locked by remember { mutableStateOf<RadioStation?>(null) }
    BackHandler(onBack = onClose)

    val stations = remember(shelf.resting) { radio.library.stations() }
    val local = RadioStation.countryOfRegion(locale.country)
    val favorites = remember(shelf) { radio.library.favorites() }
    val recents = remember(shelf) { radio.library.recents() }
    val nearby = remember(stations, local) { stations.filter { it.country == local }.freeFirst() }
    val byCountry = remember(stations, local) { stations.byCountry(local) }
    val byGenre = remember(stations) { stations.byGenre() }

    fun play(station: RadioStation) {
        onPlay(station)
        onClose()
    }

    val now = System.currentTimeMillis()
    val row: @Composable (RadioStation) -> Unit = { station ->
        val passUntil = radio.passUntil(station.id)
        val isLocked = station.isLocked(ownership.isPro, passUntil, now)
        StationRow(
            station = station,
            locale = locale,
            isLocked = isLocked,
            passLeft = passUntil?.minus(now)?.takeIf { it > 0 && station.isPro && !ownership.isPro },
            isCurrent = status.station?.id == station.id,
            isFavorite = station.id in shelf.favorites,
            onFavorite = { radio.library.toggleFavorite(station.id) },
            onClick = { if (isLocked) locked = station else play(station) }
        )
    }

    Column(Modifier.fillMaxSize().background(palette.background)) {
        RadioScreenHeader(stringResource(R.string.ios_browse_stations), onClose)
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            singleLine = true,
            placeholder = { Text(stringResource(R.string.ios_search_stations)) },
            leadingIcon = { Icon(painterResource(R.drawable.ic_radio_search), contentDescription = null) },
            trailingIcon = if (query.isEmpty()) null else {
                {
                    RadioIconButton(R.drawable.ic_radio_close, stringResource(R.string.radio_clear_search)) {
                        query = ""
                    }
                }
            },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp)
        )
        Text(
            stringResource(R.string.radio_streaming_note),
            color = palette.textSecondary,
            style = MaterialTheme.typography.bodySmall,
            modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp)
        )
        ProBanner("station_browser", Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) { onNeedPro("station_browser") }
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth().padding(horizontal = 12.dp)) {
            BrowserTab.entries.forEach { entry ->
                SegmentedButton(
                    selected = tab == entry,
                    onClick = { tab = entry },
                    shape = SegmentedButtonDefaults.itemShape(entry.ordinal, BrowserTab.entries.size),
                    icon = {}
                ) { Text(stringResource(entry.title), maxLines = 1, overflow = TextOverflow.Ellipsis) }
            }
        }

        val flat = when {
            query.isNotEmpty() -> stations.search(query, locale)
            tab == BrowserTab.FAVORITES -> favorites
            tab == BrowserTab.RECENTS -> recents
            tab == BrowserTab.NEARBY -> nearby
            else -> null
        }
        if (flat != null && flat.isEmpty()) {
            val empty = when {
                query.isNotEmpty() -> R.string.ios_no_search_results
                tab == BrowserTab.FAVORITES -> R.string.ios_no_favorites_hint
                tab == BrowserTab.RECENTS -> R.string.ios_no_recents
                else -> R.string.ios_no_search_results
            }
            Box(Modifier.fillMaxSize().padding(32.dp), contentAlignment = Alignment.Center) {
                Text(stringResource(empty), color = palette.textSecondary, textAlign = TextAlign.Center)
            }
        } else {
            val favoritesTitle = "⭐ ${stringResource(R.string.ios_favorites)}"
            val recentsTitle = "🕘 ${stringResource(R.string.ios_recents)}"
            val nearbyTitle = "📍 ${stringResource(R.string.ios_nearby)}: ${RadioStation.countryName(local, locale)}"
            val countryTitle = "🌍 ${stringResource(R.string.ios_by_country)}"
            val genreTitle = "🎵 ${stringResource(R.string.ios_by_genre)}"
            fun toggle(key: String) {
                open = if (key in open) open - key else open + key
            }
            LazyColumn(Modifier.fillMaxSize()) {
                if (flat != null) {
                    items(flat, key = { it.id }) { row(it) }
                    return@LazyColumn
                }
                if (favorites.isNotEmpty()) section("fav", favoritesTitle, favorites, open, ::toggle, row)
                if (recents.isNotEmpty()) section("rec", recentsTitle, recents, open, ::toggle, row)
                if (nearby.isNotEmpty()) section("near", nearbyTitle, nearby, open, ::toggle, row)
                item("country") { SectionHeader(countryTitle, "country" in open) { toggle("country") } }
                if ("country" in open) byCountry.forEach { (country, list) ->
                    val title = "${RadioStation.flagOf(country)} ${RadioStation.countryName(country, locale)}"
                    section("c:$country", title, list, open, ::toggle, row)
                }
                item("genre") { SectionHeader(genreTitle, "genre" in open) { toggle("genre") } }
                if ("genre" in open) byGenre.forEach { (genre, list) ->
                    section("g:$genre", genre, list, open, ::toggle, row)
                }
            }
        }
    }

    locked?.let { station ->
        AlertDialog(
            onDismissRequest = { locked = null },
            title = { Text(station.name) },
            text = { Text(stringResource(R.string.ios_station_locked_message)) },
            confirmButton = {
                Column(horizontalAlignment = Alignment.End) {
                    if (onWatchVideo != null) {
                        TextButton(onClick = {
                            locked = null
                            onWatchVideo(station, { play(station) }, { onNeedPro("station_browser") })
                        }) { Text(stringResource(R.string.ios_station_locked_watch_video)) }
                    }
                    TextButton(onClick = {
                        locked = null
                        onNeedPro("station_browser")
                    }) { Text(stringResource(R.string.ios_station_locked_go_pro)) }
                }
            },
            dismissButton = {
                TextButton(onClick = { locked = null }) { Text(stringResource(R.string.ios_cancel)) }
            }
        )
    }
}

/** Una stazione puo' stare in piu' sezioni aperte: la chiave porta anche la sezione. */
private fun LazyListScope.section(
    key: String,
    title: String,
    stations: List<RadioStation>,
    open: List<String>,
    toggle: (String) -> Unit,
    row: @Composable (RadioStation) -> Unit
) {
    item(key) { SectionHeader("$title (${stations.size})", key in open) { toggle(key) } }
    if (key in open) items(stations, key = { "$key:${it.id}" }) { row(it) }
}

@Composable
private fun SectionHeader(title: String, expanded: Boolean, onClick: () -> Unit) {
    val palette = LocalPalette.current
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick).padding(16.dp),
        horizontalArrangement = Arrangement.SpaceBetween
    ) {
        Text(title, color = palette.text, fontWeight = FontWeight.Bold)
        Text(if (expanded) "▾" else "▸", color = palette.textSecondary)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun StationRow(
    station: RadioStation,
    locale: Locale,
    isLocked: Boolean,
    passLeft: Long?,
    isCurrent: Boolean,
    isFavorite: Boolean,
    onFavorite: () -> Unit,
    onClick: () -> Unit
) {
    val palette = LocalPalette.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .combinedClickable(onClick = onClick, onLongClick = onFavorite)
            .padding(start = 16.dp, end = 4.dp, top = 6.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.width(44.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Text(station.flag, style = MaterialTheme.typography.titleLarge)
            if (isLocked) {
                Pill(stringResource(R.string.ios_pro_badge))
            } else if (passLeft != null) {
                // Quanto resta del pass, cosi' nessuno scopre il giorno dopo che si e' richiusa.
                Pill(
                    if (passLeft >= 3_600_000L) stringResource(R.string.radio_hours, (passLeft / 3_600_000L).toInt())
                    else stringResource(R.string.radio_minutes, (passLeft / 60_000L).toInt().coerceAtLeast(1))
                )
            }
        }
        Column(Modifier.weight(1f).padding(start = 8.dp).alpha(if (isLocked) 0.65f else 1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    station.name,
                    color = palette.text,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (isLocked) {
                    Spacer(Modifier.width(4.dp))
                    Icon(
                        painterResource(R.drawable.ic_radio_lock),
                        contentDescription = null,
                        tint = palette.textSecondary,
                        modifier = Modifier.width(14.dp)
                    )
                }
            }
            Text(
                "${station.countryName(locale)} · ${station.genre}",
                color = palette.textSecondary,
                style = MaterialTheme.typography.bodySmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Column(horizontalAlignment = Alignment.End) {
            if (isCurrent) Pill(stringResource(R.string.ios_now_playing_short))
            station.quality?.let {
                Text(it, color = palette.textSecondary, style = MaterialTheme.typography.labelSmall)
            }
        }
        RadioIconButton(
            if (isFavorite) R.drawable.ic_radio_star else R.drawable.ic_radio_star_outline,
            stringResource(R.string.ios_favorites),
            tint = if (isFavorite) palette.accent else palette.textSecondary,
            onClick = onFavorite
        )
    }
}

@Composable
private fun Pill(text: String) {
    val palette = LocalPalette.current
    Text(
        text,
        color = palette.background,
        style = MaterialTheme.typography.labelSmall,
        fontWeight = FontWeight.Bold,
        modifier = Modifier.background(palette.accent, MaterialTheme.shapes.small).padding(horizontal = 4.dp)
    )
}
