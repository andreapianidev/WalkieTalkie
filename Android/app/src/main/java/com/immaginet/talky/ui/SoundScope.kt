package com.immaginet.talky.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.radio.SoundBands
import com.immaginet.talky.ui.theme.LocalPalette
import kotlinx.coroutines.delay
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Il display a barre di quello che si sente: 24 colonne a LED, l'ultimo quinto rosso, e sotto il
 * livello degli ultimi sei secondi. [tag] e' la scritta in alto con la sua spia, [caption] quella
 * al centro finche' non arriva niente.
 */
@Composable
fun SoundScope(
    bands: SoundBands,
    running: Boolean,
    modifier: Modifier = Modifier,
    tag: String? = null,
    lamp: Color = Lamp.off,
    caption: String? = null
) {
    val palette = LocalPalette.current
    var display by remember(bands) { mutableStateOf(bands.display()) }
    LaunchedEffect(bands, running) {
        // Da fermi le barre finiscono di scendere e poi non si ridisegna piu'.
        var settling = 30
        while (running || settling-- > 0) {
            // 30 al secondo come su iPhone, e solo se qualcosa si e' mosso.
            delay(33)
            withFrameNanos { bands.display().let { if (!it.looksLike(display)) display = it } }
        }
    }
    // Il resto del quadrante si rifa' solo quando il suono comincia o finisce, le barre si leggono disegnando.
    val flowing by remember(bands, running) { derivedStateOf { running && display.flowing } }
    val shape = RoundedCornerShape(10.dp)
    Box(
        modifier
            .fillMaxWidth()
            .clip(shape)
            .background(palette.instrument)
            .border(1.dp, palette.onInstrument.copy(alpha = 0.12f), shape),
        contentAlignment = Alignment.Center
    ) {
        Canvas(
            Modifier.fillMaxSize().padding(start = 6.dp, end = 6.dp, top = 22.dp, bottom = 6.dp).alpha(if (flowing) 1f else 0.35f)
        ) { drawBands(display, palette.lcd) }
        if (caption != null && !flowing) {
            Text(
                caption, Modifier.padding(horizontal = 16.dp), palette.lcd.copy(alpha = 0.8f), fontSize = 11.sp,
                fontWeight = FontWeight.Medium, fontFamily = FontFamily.Monospace, textAlign = TextAlign.Center
            )
        }
        if (tag != null) {
            Row(
                Modifier.align(Alignment.TopStart).padding(8.dp),
                horizontalArrangement = Arrangement.spacedBy(5.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Box(Modifier.size(6.dp).background(lamp, CircleShape))
                Text(
                    tag.uppercase(), color = palette.onInstrument.copy(alpha = 0.8f), fontSize = 9.sp, lineHeight = 12.sp,
                    fontWeight = FontWeight.Black, fontFamily = FontFamily.Monospace, maxLines = 1, overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

private fun DrawScope.drawBands(display: SoundBands.Display, color: Color) {
    val split = size.height * 0.7f
    val gap = 3.dp.toPx()
    val width = (size.width - gap * (display.bands.size + 1)) / display.bands.size
    val step = 6.dp.toPx()
    val segments = max(4, ((split - 10.dp.toPx()) / step).toInt())
    display.bands.forEachIndexed { i, value ->
        val lit = (value * segments).roundToInt()
        for (s in 0 until segments) {
            val base = if (s >= segments * 4 / 5) Lamp.red else color
            drawRoundRect(
                base.copy(alpha = if (s < lit) 1f else 0.09f),
                Offset(gap + i * (width + gap), split - 4.dp.toPx() - (s + 1) * step),
                Size(width, step - 2.dp.toPx()), CornerRadius(1.dp.toPx())
            )
        }
    }
    val column = size.width / display.history.size
    val tall = size.height - split
    val middle = split + tall / 2
    display.history.forEachIndexed { i, level ->
        val bar = max(1.dp.toPx(), level * tall * 0.85f)
        drawRect(
            color.copy(alpha = 0.2f + 0.6f * i / display.history.size),
            Offset(i * column, middle - bar / 2), Size(max(1f, column - 1f), bar)
        )
    }
}
