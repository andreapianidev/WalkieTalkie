package com.immaginet.talky.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalLayoutDirection
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.LayoutDirection
import androidx.compose.ui.unit.dp
import com.immaginet.talky.live.LiveBand

/** Quanto spazio c'e': schermi bassi e tablet cambiano le misure degli strumenti. */
class Room(val compact: Boolean, val wide: Boolean, private val tall: Boolean, val tiny: Boolean, private val height: Dp) {
    val scope get() = scopeHeight(compact, wide || tall)

    /**
     * Sugli schermi piu' corti di quanto serve lo spettro si abbassa, perche' le letture restino sopra la barra.
     * La CB ha una fila di tasti in piu' della HF.
     */
    fun liveScope(band: LiveBand): Dp {
        if (wide || tall) return scope
        val page = if (band == LiveBand.CB) 882.dp else 824.dp
        return (scope - (page - height).coerceAtLeast(0.dp)).coerceAtLeast(104.dp)
    }
}

/**
 * L'impaginazione di walkie, bande dal vivo e radio: testata, riquadro e bande, poi display, tasti e
 * strumento. Sopra gli 840 dp lo strumento sta di fianco. Con [locked] la pagina non scorre: si sta parlando.
 */
@Composable
fun TalkPage(
    locked: Boolean = false,
    top: @Composable () -> Unit,
    controls: @Composable (Room) -> Unit,
    deck: @Composable (Room) -> Unit,
    footer: @Composable () -> Unit
) {
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val wide = maxWidth >= 840.dp
        val room = Room(
            // Su due colonne in altezza ci sta la meta' delle cose.
            compact = maxHeight < if (wide) 480.dp else 640.dp,
            wide = wide,
            tall = maxWidth >= 600.dp && maxHeight >= 860.dp,
            tiny = !wide && maxHeight < 500.dp,
            // Cinese, giapponese e coreano hanno righe piu' alte: sulla stessa pagina fanno 14 dp in piu'.
            height = maxHeight - if (LocalConfiguration.current.locales[0].language in setOf("zh", "ja", "ko")) 14.dp else 0.dp
        )
        val viewport = maxHeight
        val gap = if (room.compact) 8.dp else 12.dp
        val head: @Composable () -> Unit = {
            // Lo schermo dello strumento e' un po' piu' largo di display e riquadri, come su iPhone.
            Column(Modifier.fillMaxWidth().padding(horizontal = 8.dp), verticalArrangement = Arrangement.spacedBy(gap)) {
                top()
                // Display e tasti restano da sinistra a destra anche in arabo, come sulle radio vere.
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { controls(room) }
            }
        }
        val instrument: @Composable () -> Unit = {
            Column(
                Modifier.fillMaxWidth(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(gap)
            ) {
                CompositionLocalProvider(LocalLayoutDirection provides LayoutDirection.Ltr) { deck(room) }
                footer()
            }
        }
        if (room.wide) {
            Row(
                Modifier.fillMaxSize().padding(horizontal = 16.dp),
                horizontalArrangement = Arrangement.spacedBy(32.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState(), !locked)) { head() }
                Column(Modifier.weight(1f).verticalScroll(rememberScrollState(), !locked)) { instrument() }
            }
        } else {
            Column(
                Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState(), !locked)
                    .heightIn(min = viewport)
                    .wrapContentWidth()
                    .widthIn(max = PAGE_WIDTH)
                    .padding(horizontal = 12.dp),
                verticalArrangement = Arrangement.spacedBy(if (room.compact) 8.dp else 16.dp, if (maxWidth >= 600.dp) Alignment.CenterVertically else Alignment.Top)
            ) {
                head()
                instrument()
            }
        }
    }
}
