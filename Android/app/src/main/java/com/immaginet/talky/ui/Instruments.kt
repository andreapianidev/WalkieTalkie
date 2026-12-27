package com.immaginet.talky.ui

import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ui.theme.LocalPalette

/** Le spie dell'apparato, gli stessi colori di sistema dell'iPhone. Il tema non le cambia. */
object Lamp {
    val green = Color(0xFF34C759)
    val orange = Color(0xFFFF9500)
    val red = Color(0xFFFF3B30)
    val blue = Color(0xFF007AFF)
    val off = Color.Gray.copy(alpha = 0.5f)
}

/** Altezza dello schermo con spettro, cascata o barre. */
fun scopeHeight(compact: Boolean, wide: Boolean): Dp = if (compact) 132.dp else if (wide) 340.dp else 185.dp

/** Il riquadro chiaro sotto la testata: chi si ascolta, in che stato, e la spia. */
@Composable
fun StatusPanel(
    title: String,
    status: String,
    statusColor: Color,
    detail: String,
    lamp: Color,
    detailColor: Color = LocalPalette.current.text.copy(alpha = 0.6f),
    busy: String? = null,
    onClick: (() -> Unit)? = null
) {
    val palette = LocalPalette.current
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(palette.surface)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(horizontal = 20.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    title, Modifier.weight(1f, fill = false), palette.text, fontSize = 15.sp,
                    fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                if (busy != null) {
                    CircularProgressIndicator(Modifier.size(12.dp), palette.textSecondary, strokeWidth = 1.5.dp)
                    if (busy.isNotEmpty()) Text(busy, color = Lamp.blue, fontSize = 12.sp, maxLines = 1)
                }
            }
            Text(status, color = statusColor, fontSize = 12.sp, lineHeight = 16.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
            Text(detail, color = detailColor, fontSize = 11.sp, lineHeight = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
        Box(Modifier.padding(start = 12.dp).size(12.dp).background(lamp, CircleShape))
    }
}

/** La freccia gialla e il nome del canale, in alto a sinistra sul display. */
@Composable
fun DisplayName(name: String, modifier: Modifier = Modifier) {
    val palette = LocalPalette.current
    Row(modifier, verticalAlignment = Alignment.CenterVertically) {
        Icon(painterResource(R.drawable.ic_ui_chevron), null, Modifier.size(16.dp), palette.lcd)
        FitText(name, palette.onInstrument, maxSize = 12, weight = FontWeight.Normal, align = TextAlign.Start)
    }
}

/** Cinque spie: le accese vanno dal verde al rosso come su un S-meter. */
@Composable
fun MeterLamps(lit: Int, spacing: Dp = 6.dp) {
    Row(horizontalArrangement = Arrangement.spacedBy(spacing)) {
        repeat(5) { i ->
            val color = if (i >= 4) Lamp.red else if (i >= 3) Lamp.orange else Lamp.green
            Box(Modifier.size(8.dp).background(if (i < lit) color else Lamp.off, CircleShape))
        }
    }
}

/** L'antenna del display, barrata quando non c'e' nessuno. */
@Composable
fun AntennaMark(connected: Boolean, tint: Color, size: Dp = 16.dp) {
    Box(Modifier.size(size), contentAlignment = Alignment.Center) {
        Icon(painterResource(R.drawable.ic_ui_antenna), null, tint = tint)
        if (!connected) {
            Canvas(Modifier.size(size)) {
                drawLine(tint, Offset(this.size.width * 0.1f, this.size.height * 0.1f),
                    Offset(this.size.width * 0.9f, this.size.height * 0.9f), 1.5.dp.toPx())
            }
        }
    }
}

/** Un tasto nero con la scritta: acceso diventa giallo. */
@Composable
fun PillKey(
    text: String,
    label: String,
    modifier: Modifier = Modifier,
    height: Dp = 44.dp,
    lit: Boolean = false,
    badge: String? = null,
    onClick: () -> Unit
) {
    val palette = LocalPalette.current
    val ink = if (lit) palette.instrument else palette.onInstrument
    Row(
        modifier
            .height(height)
            .clip(RoundedCornerShape(50))
            .background(if (lit) palette.lcd else palette.instrument)
            // Il tema e' giallo come il tasto acceso: senza bordo non si vede che e' un tasto.
            .border(2.5.dp, palette.instrument, RoundedCornerShape(50))
            .clickable(role = Role.Button, onClick = onClick)
            .semantics {
                contentDescription = label
                selected = lit
            }
            .padding(horizontal = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
        verticalAlignment = Alignment.CenterVertically
    ) {
        FitText(
            text, ink, maxSize = 13, weight = FontWeight.Bold,
            style = TextStyle(fontFamily = FontFamily.Monospace)
        )
        if (badge != null) {
            Text(
                badge,
                Modifier.background(palette.lcd, CircleShape).padding(horizontal = 4.dp, vertical = 1.dp),
                palette.instrument, fontSize = 8.sp, lineHeight = 10.sp, fontWeight = FontWeight.Black
            )
        }
    }
}

/** La riga dei tasti che stanno sopra i comandi principali. */
@Composable
fun KeyRow(inset: Dp = 10.dp, content: @Composable RowScope.() -> Unit) = Row(
    Modifier.fillMaxWidth().padding(horizontal = inset),
    horizontalArrangement = Arrangement.SpaceBetween,
    verticalAlignment = Alignment.CenterVertically,
    content = content
)

/** Una lettura del pannello: etichetta piccola, valore grande, in ambra quando conta adesso. */
class DialReading(val label: String, val value: String, val lit: Boolean = false, val onClick: (() -> Unit)? = null)

/** Il pannello nero delle letture, tre colonne, sotto lo schermo della radio. */
@Composable
fun DialReadings(cells: List<DialReading>) {
    val palette = LocalPalette.current
    Column(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(palette.instrument)
            .padding(horizontal = 10.dp, vertical = 9.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        cells.chunked(3).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                row.forEach { cell ->
                    val tap = cell.onClick
                    Column(
                        Modifier
                            .weight(1f)
                            .semantics(mergeDescendants = true) {}
                            .then(if (tap != null) Modifier.clickable(onClick = tap) else Modifier),
                        verticalArrangement = Arrangement.spacedBy(2.dp)
                    ) {
                        InstrumentText(cell.label, palette.onInstrument.copy(alpha = 0.55f), 9)
                        InstrumentText(cell.value, if (cell.lit) palette.lcd else palette.onInstrument, 13, FontWeight.Bold)
                    }
                }
                repeat(3 - row.size) { Box(Modifier.weight(1f)) }
            }
        }
    }
}

@Composable
private fun InstrumentText(text: String, color: Color, size: Int, weight: FontWeight = FontWeight.SemiBold) = FitText(
    text, color, maxSize = size, weight = weight, style = TextStyle(fontFamily = FontFamily.Monospace), align = TextAlign.Start
)

/** Lo stato in una riga, sotto le letture o sotto il tasto. */
@Composable
fun StatusLine(text: String, color: Color, @DrawableRes icon: Int? = null, bold: Boolean = false) = Row(
    Modifier.fillMaxWidth(),
    horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
    verticalAlignment = Alignment.CenterVertically
) {
    if (icon != null) Icon(painterResource(icon), null, Modifier.size(14.dp), color)
    Text(
        text, Modifier.widthIn(max = 340.dp), color, fontSize = 12.sp, lineHeight = 16.sp,
        fontWeight = if (bold) FontWeight.Bold else null, maxLines = 1, overflow = TextOverflow.Ellipsis
    )
}
