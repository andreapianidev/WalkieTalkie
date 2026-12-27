package com.immaginet.talky.ui

import android.provider.Settings
import androidx.annotation.DrawableRes
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.hypot
import kotlin.math.pow
import kotlin.math.sin

/** Le scene della guida alle bande, le stesse di `Shared/Tour/BandStage.swift`: chi ne cambia una cambia anche l'altra. */
enum class BandScene { SKIP, TRUCK, SERVER, HUNT, CHANNELS, CROWD, SCREEN, KEYS, TALK }

private const val LAP = 6.0

/** Con le animazioni spente la scena resta ferma sul momento che spiega. */
private const val STILL = 4.4

private enum class Sign(@param:DrawableRes val icon: Int) {
    MIC(R.drawable.ic_ui_mic), SPEAKER(R.drawable.ic_ui_volume_up), MUTE(R.drawable.ic_ui_mute),
    PERSON(R.drawable.ic_ui_people), LENS(R.drawable.ic_ui_search), MAST(R.drawable.ic_ui_antenna),
    FINGER(R.drawable.ic_ui_touch)
}

@Composable
fun BandStage(scene: BandScene, modifier: Modifier = Modifier) {
    val resolver = LocalContext.current.contentResolver
    val clock = remember(scene) { mutableDoubleStateOf(STILL) }
    val signs = Sign.entries.associateWith { painterResource(it.icon) }
    val measurer = rememberTextMeasurer(cacheSize = 96)
    LaunchedEffect(scene) {
        if (Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f) return@LaunchedEffect
        val began = withFrameNanos { it }
        while (true) withFrameNanos { clock.doubleValue = (it - began) / 1e9 }
    }
    val frame = RoundedCornerShape(22.dp)
    Canvas(
        modifier.fillMaxWidth().aspectRatio(320f / 200f).clip(frame).background(Color.Black)
            .border(1.dp, Color.White.copy(alpha = 0.15f), frame)
    ) {
        val zoom = size.width / 320f
        val time = clock.doubleValue
        scale(zoom, zoom, Offset.Zero) {
            BandSheet(this, zoom, time, signs, measurer).draw(scene)
        }
    }
}

private val AMBER = Color(1f, 0.8f, 0f)
private val GREEN = Color(0.4f, 0.85f, 0.45f)
private val SKY = Color(0.35f, 0.62f, 1f)
private fun gray(white: Double) = white.toFloat().let { Color(it, it, it) }
private fun Color.dim(alpha: Double) = copy(alpha = alpha.toFloat().coerceIn(0f, 1f))
private fun at(x: Double, y: Double) = Offset(x.toFloat(), y.toFloat())

/** Un foglio di 320 x 200, al secondo `time` di una scena che ricomincia ogni [LAP] secondi. */
private class BandSheet(
    private val g: DrawScope,
    private val zoom: Float,
    private val time: Double,
    private val signs: Map<Sign, Painter>,
    private val measurer: TextMeasurer
) {
    private val p = time / LAP % 1.0

    fun draw(scene: BandScene) = when (scene) {
        BandScene.SKIP -> skip()
        BandScene.TRUCK -> truck()
        BandScene.SERVER -> server()
        BandScene.HUNT -> hunt()
        BandScene.CHANNELS -> channels()
        BandScene.CROWD -> crowd()
        BandScene.SCREEN -> screen()
        BandScene.KEYS -> keys()
        BandScene.TALK -> talk()
    }

    private fun seg(a: Double, b: Double): Double {
        val t = ((p - a) / (b - a)).coerceIn(0.0, 1.0)
        return t * t * (3 - 2 * t)
    }

    private fun box(x: Double, y: Double, w: Double, h: Double, corner: Double, color: Color) =
        g.drawRoundRect(color, at(x, y), Size(w.toFloat(), h.toFloat()), CornerRadius(corner.toFloat()))

    private fun disc(c: Offset, r: Double, color: Color) = g.drawCircle(color, r.toFloat(), c)

    private fun line(points: List<Offset>, color: Color, width: Double = 2.0, dash: PathEffect? = null) {
        val path = Path()
        points.forEachIndexed { i, it -> if (i == 0) path.moveTo(it.x, it.y) else path.lineTo(it.x, it.y) }
        g.drawPath(path, color, style = Stroke(width.toFloat(), cap = StrokeCap.Round, join = StrokeJoin.Round, pathEffect = dash))
    }

    private fun sign(sign: Sign, c: Offset, height: Double, color: Color) {
        val side = height.toFloat()
        g.translate(c.x - side / 2, c.y - side / 2) {
            // Il disegno vettoriale passa da una bitmap grande quanto gli si dice: a grandezza vera resta nitido.
            scale(1 / zoom, 1 / zoom, Offset.Zero) {
                with(signs.getValue(sign)) { draw(Size(side * zoom, side * zoom), colorFilter = ColorFilter.tint(color)) }
            }
        }
    }

    private fun label(text: String, c: Offset, size: Double, color: Color) {
        val style = TextStyle(fontSize = with(g) { size.toFloat().toSp() }, fontWeight = FontWeight.ExtraBold, fontFamily = FontFamily.Monospace)
        val words = measurer.measure(text, style, softWrap = false, maxLines = 1)
        g.drawText(words, color, Offset(c.x - words.size.width / 2f, c.y - words.size.height / 2f))
    }

    private fun waves(c: Offset, color: Color, reach: Double, from: Double, to: Double) {
        for (i in 0 until 3) {
            val r = reach * (time / 1.4 % 1.0 + i) / 3
            g.drawArc(
                color.dim(1 - r / reach), from.toFloat(), (to - from).toFloat(), false,
                at(c.x - r, c.y - r), Size((2 * r).toFloat(), (2 * r).toFloat()), style = Stroke(3f, cap = StrokeCap.Round)
            )
        }
    }

    /** Una voce che corre su una spezzata. */
    private fun beads(points: List<Offset>, color: Color) {
        line(points, color.dim(0.35), 2.0, PathEffect.dashPathEffect(floatArrayOf(2f, 6f)))
        val lengths = points.zipWithNext { a, b -> hypot(b.x - a.x, b.y - a.y).toDouble() }
        for (i in 0 until 6) {
            var way = (time * 0.35 + i / 6.0) % 1.0 * lengths.sum()
            for ((k, length) in lengths.withIndex()) {
                if (way <= length) {
                    disc(points[k] + (points[k + 1] - points[k]) * (way / length).toFloat(), 3.4, color)
                    break
                }
                way -= length
            }
        }
    }

    private fun phone(c: Offset, height: Double, hearing: Boolean, talking: Boolean = false) {
        val w = height * 0.52
        box(c.x - w / 2, c.y - height / 2, w, height, w * 0.2, Color.White)
        box(c.x - w / 2 + 3, c.y - height / 2 + 3, w - 6, height - 6, w * 0.15, gray(0.12))
        disc(c, w * 0.3, if (talking) AMBER else if (hearing) GREEN else Color.White.dim(0.15))
        sign(if (talking) Sign.MIC else Sign.SPEAKER, c, w * 0.36, if (talking || hearing) Color.Black else Color.White.dim(0.5))
    }

    private fun antenna(x: Double, y: Double, height: Double, color: Color) {
        line(listOf(at(x - 9, y), at(x, y - height), at(x + 9, y)), color, 2.5)
        line(listOf(at(x - 5, y - height * 0.45), at(x + 5, y - height * 0.45)), color)
        disc(at(x, y - height), 3.5, color)
    }

    /** La voce come onda, dentro un riquadro. */
    private fun voice(x: Double, y: Double, width: Double, height: Double, color: Color) {
        val bars = 22
        for (i in 0 until bars) {
            val h = height * (0.18 + 0.82 * abs(sin(time * 5 + i * 0.9) * sin(time * 2.1 + i * 0.37)))
            box(x + width * i / bars, y - h / 2, width / bars * 0.55, h, 1.5, color)
        }
    }

    /** HF: la voce rimbalza fra il cielo e la terra e arriva da lontano. */
    private fun skip() {
        val ground = Path().apply {
            moveTo(0f, 176f)
            quadraticTo(160f, 140f, 320f, 176f)
            lineTo(320f, 200f)
            lineTo(0f, 200f)
            close()
        }
        g.drawPath(ground, Color(0.16f, 0.34f, 0.22f))
        val layer = Path().apply {
            moveTo(-10f, 58f)
            quadraticTo(160f, 12f, 330f, 58f)
        }
        g.drawPath(layer, SKY.dim(0.35 + 0.15 * sin(time * 2)), style = Stroke(10f, cap = StrokeCap.Round))
        for (i in 0 until 14) disc(at(i * 53 % 317 + 4.0, i * 29 % 34 + 4.0), 1.0, Color.White.dim(0.5))
        beads(listOf(at(46.0, 122.0), at(104.0, 38.0), at(160.0, 158.0), at(216.0, 38.0), at(262.0, 118.0)), AMBER)
        sign(Sign.PERSON, at(30.0, 148.0), 32.0, Color.White)
        antenna(56.0, 166.0, 44.0, Color.White)
        phone(at(278.0, 142.0), 66.0, hearing = true)
    }

    /** CB: chi guida parla dal camion, un ricevitore vicino lo sente e lo manda qui. */
    private fun truck() {
        box(0.0, 168.0, 320.0, 32.0, 0.0, gray(0.16))
        for (i in 0 until 6) box(320 - (time * 46 + i * 64) % 384, 182.0, 30.0, 3.0, 1.5, AMBER.dim(0.7))
        val bounce = sin(time * 9) * 0.8
        box(20.0, 112 + bounce, 62.0, 46.0, 5.0, Color.White)
        box(85.0, 126 + bounce, 30.0, 32.0, 6.0, AMBER)
        box(95.0, 131 + bounce, 15.0, 12.0, 3.0, Color.Black)
        for (x in listOf(36.0, 66.0, 101.0)) {
            disc(at(x, 162.0), 9.0, gray(0.45))
            disc(at(x, 162.0), 4.0, Color.Black)
        }
        line(listOf(at(90.0, 126 + bounce), at(86 + sin(time * 4) * 2, 92 + bounce)), Color.White)
        waves(at(87.0, 92.0), AMBER, 88.0, -46.0, 30.0)
        label("CH 19", at(52.0, 135 + bounce), 14.0, Color.Black)
        antenna(192.0, 168.0, 92.0, Color.White)
        waves(at(192.0, 76.0), GREEN, 60.0, -20.0, 60.0)
        phone(at(276.0, 126.0), 78.0, hearing = true)
    }

    /** POC: telefoni collegati allo stesso canale su un server. */
    private fun server() {
        val spots = listOf(at(48.0, 56.0), at(48.0, 146.0), at(272.0, 56.0), at(272.0, 146.0))
        val hub = at(160.0, 100.0)
        val speaker = (p * 4).toInt() % 4
        spots.forEachIndexed { i, spot -> if (i == speaker) beads(listOf(spot, hub), AMBER) else beads(listOf(hub, spot), GREEN) }
        box(126.0, 70.0, 68.0, 60.0, 12.0, gray(0.22))
        for (y in listOf(84.0, 100.0, 116.0)) {
            box(136.0, y - 5, 48.0, 10.0, 3.0, Color.Black)
            disc(at(143.0, y), 2.2, GREEN)
            line(listOf(at(152.0, y), at(178.0, y)), Color.White.dim(0.4))
        }
        spots.forEachIndexed { i, spot -> phone(spot, 66.0, hearing = i != speaker, talking = i == speaker) }
    }

    /** HF: la lente corre sulla banda e si ferma sulla voce. */
    private fun hunt() {
        val stop = 214.0
        val found = p > 0.56
        val lens = if (found) stop else 30 + (stop - 30) * seg(0.04, 0.56)
        box(16.0, 22.0, 288.0, 96.0, 8.0, gray(0.08))
        g.clipRect(16f, 22f, 304f, 118f) {
            for (row in 0 until 24) {
                val y = 22.0 + row * 4
                val moment = time * 3 - row * 0.5
                // Una riga sottile e' un segnale fisso, una larga che va e viene e' una voce.
                box(86.0, y, 2.0, 4.0, 0.0, AMBER.dim(0.75))
                box(132.0, y, 3.0, 4.0, 0.0, AMBER.dim(0.4))
                box(stop - 13, y, 26.0, 4.0, 0.0, AMBER.dim(0.12 + 0.85 * abs(sin(moment) * sin(moment * 0.43 + 1))))
            }
        }
        val rim = if (found) GREEN else Color.White
        box(lens - 19, 18.0, 38.0, 104.0, 8.0, rim.dim(0.16))
        g.drawRoundRect(rim, at(lens - 19, 18.0), Size(38f, 104f), CornerRadius(8f), Stroke(2.5f))
        if (found) {
            box(16.0, 134.0, 288.0, 46.0, 12.0, GREEN.dim(0.16))
            sign(Sign.PERSON, at(42.0, 157.0), 28.0, GREEN)
            voice(70.0, 157.0, 220.0, 34.0, GREEN)
        } else {
            sign(Sign.LENS, at(lens, 150.0), 32.0, Color.White)
        }
    }

    /** CB: i quaranta canali, uno dopo l'altro, finche' uno risponde. */
    private fun channels() {
        val target = 18
        val found = p > 0.56
        val here = if (found) target else (target * ((p - 0.04) / 0.5).coerceIn(0.0, 1.0)).toInt()
        for (i in 0 until 40) {
            val x = 18 + i % 10 * 28.6
            val y = 18.0 + i / 10 * 27
            val lit = i == here
            val done = i < here
            box(x, y, 26.0, 23.0, 5.0, if (lit) (if (found) GREEN else AMBER) else gray(if (done) 0.13 else 0.24))
            label("${i + 1}", at(x + 13, y + 11.5), 11.0, if (lit) Color.Black else Color.White.dim(if (done) 0.35 else 0.85))
        }
        if (found) {
            box(16.0, 136.0, 288.0, 46.0, 12.0, GREEN.dim(0.16))
            label("CH 19", at(52.0, 159.0), 17.0, GREEN)
            voice(92.0, 159.0, 200.0, 34.0, GREEN)
        } else {
            box(16.0, 136.0, 288.0, 46.0, 12.0, gray(0.1))
            sign(Sign.SPEAKER, at(42.0, 159.0), 28.0, Color.White.dim(0.8))
            line(listOf(at(70.0, 159.0), at(288.0, 159.0)), Color.White.dim(0.35), 2.5)
        }
    }

    /** POC: nell'elenco si sceglie il server dove c'e' piu' gente. */
    private fun crowd() {
        val chosen = p > 0.5
        listOf(24 to 96.0, 11 to 74.0, 3 to 110.0).forEachIndexed { i, (people, name) ->
            val y = 20.0 + i * 54
            val picked = chosen && i == 0
            val tint = if (picked) Color.Black else Color.White
            box(22.0, y, 276.0, 44.0, 10.0, if (picked) AMBER else gray(0.17))
            sign(Sign.MAST, at(46.0, y + 22), 22.0, tint)
            box(68.0, y + 18, name, 8.0, 4.0, tint.dim(0.45))
            sign(Sign.PERSON, at(226.0, y + 22), 22.0, tint)
            label("$people", at(264.0, y + 22), 17.0, tint)
        }
        val tap = seg(0.2, 0.46)
        sign(Sign.FINGER, at(210 - 50 * tap, 176 - 118 * tap + if (chosen) 0 else 6), 38.0, Color.White)
    }

    /** Lo schermo del ricevitore: sopra quanto e' forte adesso, sotto gli ultimi secondi. */
    private fun screen() {
        val dial = 160.0
        val step = (p * 3).toInt().coerceAtMost(2)
        box(10.0, 10.0, 300.0, 180.0, 10.0, gray(0.07))
        val trace = (14..306 step 3).map { it.toDouble() }.map { x ->
            val noise = 3 * sin(x * 1.7 + time * 8) + 2 * sin(x * 0.61 - time * 5)
            val talk = 46 * exp(-((x - dial) / 15).pow(2)) * (0.45 + 0.55 * abs(sin(time * 4)))
            val other = 24 * exp(-((x - 60) / 6).pow(2))
            at(x, 74 - noise - talk - other)
        }
        box(dial - 21, 12.0, 42.0, 176.0, 0.0, AMBER.dim(if (step == 2) 0.34 else 0.13))
        line(trace, AMBER.dim(if (step == 0) 1.0 else 0.55), if (step == 0) 3.0 else 1.8)
        val bright = if (step == 1) 1.0 else 0.55
        for (row in 0 until 24) {
            val y = 92.0 + row * 4
            box(dial - 14, y, 28.0, 4.0, 0.0, AMBER.dim(bright * (0.1 + 0.9 * abs(sin(time * 4 - row * 0.45)))))
            box(57.0, y, 6.0, 4.0, 0.0, AMBER.dim(bright * 0.6))
        }
        line(listOf(at(dial, 12.0), at(dial, 188.0)), Color(1f, 0.4f, 0.25f), 1.5)
        // Il numero dice di quale riga del testo si sta parlando.
        val mark = listOf(at(276.0, 40.0), at(276.0, 138.0), at(dial + 44, 28.0))[step]
        disc(mark, 14.0, Color.White)
        label("${step + 1}", mark, 16.0, Color.Black)
    }

    /** I tasti della CB, accesi uno alla volta con quello che fanno. */
    private fun keys() {
        val step = (p * 4).toInt().coerceAtMost(3)
        val moment = p * 4 % 1.0
        listOf("SQL", "AM", "DX", "SCAN").forEachIndexed { i, name ->
            box(14 + i * 74.5, 18.0, 68.0, 38.0, 19.0, if (i == step) AMBER else gray(0.2))
            label(name, at(48 + i * 74.5, 37.0), 15.0, if (i == step) Color.Black else Color.White)
        }
        box(14.0, 74.0, 292.0, 108.0, 12.0, gray(0.1))
        when (step) {
            // Il fruscio si spegne, poi arriva una voce e si sente solo quella.
            0 -> if (moment > 0.62) {
                voice(26.0, 128.0, 268.0, 62.0, GREEN)
            } else {
                val quiet = moment > 0.35
                for (i in 0 until 46) {
                    val hiss = if (quiet) 1.5 else 10 + 16 * abs(sin(i * 12.9 + time * 31))
                    box(26 + i * 5.9, 128 - hiss / 2, 3.0, hiss, 1.0, Color.White.dim(if (quiet) 0.3 else 0.6))
                }
                if (quiet) sign(Sign.MUTE, at(160.0, 100.0), 26.0, AMBER)
            }
            1 -> listOf("AM", "FM", "LSB", "USB").forEachIndexed { i, mode ->
                val on = (moment * 4).toInt() == i
                box(28.0 + i * 68, 108.0, 60.0, 40.0, 9.0, if (on) AMBER else gray(0.22))
                label(mode, at(58.0 + i * 68, 128.0), 17.0, if (on) Color.Black else Color.White)
            }
            2 -> {
                g.drawArc(SKY, 200f, 140f, false, Offset(48f, 124f), Size(224f, 224f), style = Stroke(3f))
                beads(listOf(at(76.0, 156.0), at(118.0, 90.0), at(160.0, 126.0), at(202.0, 90.0), at(244.0, 156.0)), AMBER)
                label("27.555", at(160.0, 166.0), 17.0, Color.White)
            }
            else -> {
                val here = (time * 5).toInt() % 9
                for (i in 0 until 9) box(28.0 + i * 30, 112.0, 24.0, 32.0, 5.0, if (i == here) AMBER else gray(0.22))
                val arrow = Color.White.dim(0.7)
                line(listOf(at(148.0, 94.0), at(172.0, 94.0)), arrow)
                line(listOf(at(166.0, 88.0), at(172.0, 94.0), at(166.0, 100.0)), arrow)
            }
        }
    }

    /** POC: si tiene premuto e si parla, uno alla volta. */
    private fun talk() {
        val mine = p > 0.1 && p < 0.48
        val theirs = p > 0.58 && p < 0.94
        if (mine) beads(listOf(at(112.0, 100.0), at(208.0, 100.0)), AMBER)
        if (theirs) beads(listOf(at(208.0, 100.0), at(112.0, 100.0)), AMBER)
        phone(at(82.0, 100.0), 132.0, hearing = theirs, talking = mine)
        phone(at(238.0, 100.0), 132.0, hearing = mine, talking = theirs)
        sign(Sign.FINGER, at(98.0, if (mine) 128.0 else 146.0), 38.0, Color.White.dim(if (mine) 1.0 else 0.45))
    }
}
