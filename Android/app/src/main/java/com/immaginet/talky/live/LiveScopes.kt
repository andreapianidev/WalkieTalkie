package com.immaginet.talky.live

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.nativeCanvas
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.sp
import androidx.core.graphics.createBitmap
import java.util.Locale
import kotlin.math.ceil
import kotlin.math.roundToInt

/** Il vetro dello strumento resta nero con ogni tema, come il display del walkie su iPhone. */
internal val ScopeGlass = Color.Black
private val ScopeInk = Color.White

/** 0...255 nei colori della cascata: nero, l'accento del tema, bianco sui segnali forti. */
private fun waterfallColors(accent: Color): IntArray {
    val stops = listOf(
        0f to ScopeGlass,
        0.18f to lerp(ScopeGlass, accent, 0.16f),
        0.45f to lerp(ScopeGlass, accent, 0.62f),
        0.70f to accent,
        0.88f to lerp(accent, ScopeInk, 0.3f),
        1f to ScopeInk
    )
    return IntArray(256) { n ->
        val t = n / 255f
        val upper = stops.indexOfFirst { it.first >= t }.coerceAtLeast(1)
        val (a, from) = stops[upper - 1]
        val (b, to) = stops[upper]
        lerp(from, to, ((t - a) / (b - a)).coerceIn(0f, 1f)).toArgb()
    }
}

/** Spettro in alto, scala con i canali CB o i MHz, cascata sotto. Al centro la sintonia. */
@Composable
internal fun PanoramaScope(panorama: Panorama, tuning: Tuning, accent: Color, dial: Color, modifier: Modifier) {
    val bitmap = remember { createBitmap(Panorama.COLUMNS, Panorama.DEPTH) }
    val image = remember(bitmap) { bitmap.asImageBitmap() }
    val pixels = remember { IntArray(Panorama.COLUMNS * Panorama.DEPTH) }
    val colors = remember(accent) { waterfallColors(accent) }
    val painted = remember(accent) { intArrayOf(-1) }
    val trace = remember { Path() }
    val area = remember { Path() }
    val labels = remember { Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER } }

    Canvas(modifier) {
        if (painted[0] != panorama.frame) {
            painted[0] = panorama.frame
            for (i in pixels.indices) pixels[i] = colors[panorama.waterfall[i].toInt() and 0xFF]
            bitmap.setPixels(pixels, 0, Panorama.COLUMNS, 0, 0, Panorama.COLUMNS, Panorama.DEPTH)
        }
        val scaleHeight = 14.sp.toPx()
        val traceHeight = (size.height - scaleHeight) * 0.4f
        val top = traceHeight + scaleHeight
        drawRect(ScopeGlass)
        if (panorama.rows > 0) {
            drawImage(
                image,
                dstOffset = IntOffset(0, top.roundToInt()),
                dstSize = IntSize(size.width.roundToInt(), (size.height - top).roundToInt())
            )
        }
        val span = panorama.highHz - panorama.lowHz
        fun x(hz: Double): Float =
            if (span > 0) ((hz - panorama.lowHz) / span * size.width).toFloat() else size.width / 2

        val pass = KiwiFrame.passband(tuning)
        val left = x((tuning.hz + pass.first).toDouble())
        val right = x((tuning.hz + pass.last).toDouble())
        drawRect(accent.copy(alpha = 0.13f), Offset(left, 0f), Size(maxOf(1f, right - left), size.height))

        if (panorama.rows > 0) {
            val step = size.width / (Panorama.COLUMNS - 1)
            trace.rewind()
            area.rewind()
            area.moveTo(0f, traceHeight)
            for (i in 0 until Panorama.COLUMNS) {
                val y = traceHeight - 2 - panorama.trace[i] * (traceHeight - 6)
                if (i == 0) trace.moveTo(0f, y) else trace.lineTo(i * step, y)
                area.lineTo(i * step, y)
            }
            area.lineTo(size.width, traceHeight)
            area.close()
            drawPath(area, accent.copy(alpha = 0.22f))
            drawPath(trace, accent, style = Stroke(1.2f * density))
        }

        drawRect(ScopeGlass, Offset(0f, traceHeight), Size(size.width, scaleHeight))
        if (span > 0) drawScale(labels, panorama, tuning, accent, traceHeight + scaleHeight * 0.75f, ::x)

        val needle = x(tuning.hz.toDouble())
        drawLine(dial, Offset(needle, 0f), Offset(needle, size.height), 1f * density)
    }
}

/** La scala fra spettro e cascata: in CB i numeri dei canali, altrove i MHz. */
private fun DrawScope.drawScale(
    paint: Paint,
    panorama: Panorama,
    tuning: Tuning,
    accent: Color,
    baseline: Float,
    x: (Double) -> Float
) {
    paint.textSize = 9.sp.toPx()
    val dim = ScopeInk.copy(alpha = 0.6f).toArgb()
    fun label(text: String, at: Float, lit: Boolean) {
        paint.color = if (lit) accent.toArgb() else dim
        paint.typeface = if (lit) MonoBold else Typeface.MONOSPACE
        drawIntoCanvas { it.nativeCanvas.drawText(text, at, baseline, paint) }
    }
    if (tuning.hz in CitizensBand.dial && !CitizensBand.isDx(tuning.hz)) {
        CitizensBand.channels.forEachIndexed { i, hz ->
            if (hz > panorama.lowHz && hz < panorama.highHz) label("${i + 1}", x(hz.toDouble()), hz == tuning.hz)
        }
        return
    }
    val stepHz = if (panorama.highHz - panorama.lowHz > 40_000) 10_000.0 else 5_000.0
    val margin = 18 * density
    var hz = ceil(panorama.lowHz / stepHz) * stepHz
    while (hz < panorama.highHz) {
        val at = x(hz)
        if (at > margin && at < size.width - margin) label(String.format(Locale.US, "%.3f", hz / 1_000_000), at, false)
        hz += stepHz
    }
}

private val MonoBold: Typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)

/** Il display a barre dell'audio che arriva: 24 colonne a LED, l'ultimo quinto nel colore dell'allarme. */
@Composable
internal fun SoundScope(bands: SoundBands, running: Boolean, accent: Color, hot: Color, modifier: Modifier) {
    var tick by remember { mutableLongStateOf(0L) }
    val heights = remember { FloatArray(SoundBands.COUNT) }
    LaunchedEffect(running) {
        while (running) withFrameNanos { tick = it }
    }
    Canvas(modifier) {
        tick // il disegno si rifa' a ogni fotogramma
        bands.display(heights)
        drawRect(ScopeGlass)
        val gap = 3 * density
        val width = (size.width - gap * (SoundBands.COUNT + 1)) / SoundBands.COUNT
        val step = 6 * density
        val segments = maxOf(4, ((size.height - 34 * density) / step).toInt())
        val corner = CornerRadius(density, density)
        for (i in 0 until SoundBands.COUNT) {
            val x = gap + i * (width + gap)
            val lit = (heights[i] * segments).roundToInt()
            for (s in 0 until segments) {
                val y = size.height - 6 * density - (s + 1) * step
                val color = if (s >= segments * 4 / 5) hot else accent
                drawRoundRect(
                    color.copy(alpha = if (s < lit) 1f else 0.09f),
                    Offset(x, y), Size(width, step - 2 * density), corner
                )
            }
        }
    }
}
