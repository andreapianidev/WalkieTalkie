package com.immaginet.talky.live

import android.graphics.Paint
import android.graphics.Typeface
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.drawIntoCanvas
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

/** 0...255 nei colori della cascata, gli stessi di Panorama.swift: nero, ambra, bianco sui segnali forti. */
private val waterfallColors: IntArray = run {
    val stops = listOf(
        0f to Color.Black,
        0.18f to Color(0.16f, 0.07f, 0f),
        0.45f to Color(0.62f, 0.30f, 0f),
        0.70f to Color(1f, 0.72f, 0f),
        0.88f to Color(1f, 0.90f, 0.25f),
        1f to Color.White
    )
    IntArray(256) { n ->
        val t = n / 255f
        val upper = stops.indexOfFirst { it.first >= t }.coerceAtLeast(1)
        val (a, from) = stops[upper - 1]
        val (b, to) = stops[upper]
        val f = ((t - a) / (b - a)).coerceIn(0f, 1f)
        fun mix(x: Float, y: Float) = x + (y - x) * f
        Color(mix(from.red, to.red), mix(from.green, to.green), mix(from.blue, to.blue)).toArgb()
    }
}

private val Needle = Color(1f, 0.35f, 0.2f, 0.85f)

/** Spettro in alto, scala con i canali CB o i MHz, cascata sotto. Al centro la sintonia. */
@Composable
internal fun PanoramaScope(panorama: Panorama, tuning: Tuning, accent: Color, modifier: Modifier) {
    val bitmap = remember { createBitmap(Panorama.COLUMNS, Panorama.DEPTH) }
    val image = remember(bitmap) { bitmap.asImageBitmap() }
    val pixels = remember { IntArray(Panorama.COLUMNS * Panorama.DEPTH) }
    val painted = remember { intArrayOf(-1) }
    val trace = remember { Path() }
    val area = remember { Path() }
    val labels = remember { Paint(Paint.ANTI_ALIAS_FLAG).apply { textAlign = Paint.Align.CENTER } }

    Canvas(modifier) {
        if (painted[0] != panorama.frame) {
            painted[0] = panorama.frame
            for (i in pixels.indices) pixels[i] = waterfallColors[panorama.waterfall[i].toInt() and 0xFF]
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
            drawPath(
                area,
                Brush.verticalGradient(listOf(accent.copy(alpha = 0.45f), accent.copy(alpha = 0.05f)), 0f, traceHeight)
            )
            drawPath(trace, accent, style = Stroke(1.2f * density))
        }

        drawRect(ScopeGlass, Offset(0f, traceHeight), Size(size.width, scaleHeight))
        if (span > 0) drawScale(labels, panorama, tuning, accent, traceHeight + scaleHeight * 0.75f, ::x)

        val needle = x(tuning.hz.toDouble())
        drawLine(Needle, Offset(needle, 0f), Offset(needle, size.height), 1f * density)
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
    // La ricerca guarda 200 kHz alla volta: a passo fisso i numeri finiscono uno sull'altro.
    val hzPerPixel = (panorama.highHz - panorama.lowHz) / size.width
    val stepHz = listOf(5_000.0, 10_000.0, 20_000.0, 50_000.0, 100_000.0).firstOrNull { it / hzPerPixel >= 48 * density } ?: 200_000.0
    val margin = 18 * density
    var hz = ceil(panorama.lowHz / stepHz) * stepHz
    while (hz < panorama.highHz) {
        val at = x(hz)
        if (at > margin && at < size.width - margin) label(String.format(Locale.US, "%.3f", hz / 1_000_000), at, false)
        hz += stepHz
    }
}

private val MonoBold: Typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
