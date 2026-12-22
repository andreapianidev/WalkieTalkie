package com.immaginet.talky.ui.theme

import android.os.PowerManager
import android.provider.Settings
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.delay
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random

private class Particle(random: Random) {
    val angle = random.nextFloat() * 2f * PI.toFloat()
    val radius = random.nextFloat()
    val speed = 0.15f + random.nextFloat() * 0.55f
    val size = 0.6f + random.nextFloat() * 2f
    val brightness = 0.3f + random.nextFloat() * 0.7f
}

/** 20 fotogrammi al secondo bastano a particelle lente e costano un terzo dei 60. */
private const val FRAME_MS = 50L

/** Lo sfondo del tema, dietro tutta l'app. Black Hole e Galaxy si muovono. */
@Composable
fun ThemeBackground(theme: TalkyTheme, modifier: Modifier = Modifier) {
    val palette = LocalPalette.current
    val brush = when {
        palette.backgroundStyle == BackgroundStyle.SOLID -> null
        else -> Brush.verticalGradient(
            listOf(palette.gradientTop ?: palette.background, palette.gradientBottom ?: palette.surface)
        )
    }
    Box(modifier.fillMaxSize().then(if (brush == null) Modifier.background(palette.background) else Modifier.background(brush))) {
        if (theme == TalkyTheme.BLACK_HOLE || theme == TalkyTheme.GALAXY) Particles(theme)
    }
}

@Composable
private fun Particles(theme: TalkyTheme) {
    val context = LocalContext.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    val particles = remember(theme) {
        val random = Random(0x7A1B7)
        List(if (theme == TalkyTheme.GALAXY) 110 else 70) { Particle(random) }
    }
    val millis = remember { mutableLongStateOf(0L) }
    val tint = LocalPalette.current.text

    LaunchedEffect(theme, lifecycle) {
        lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            val saver = context.getSystemService(PowerManager::class.java)?.isPowerSaveMode == true
            val still = Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f
            // Con il risparmio energetico o le animazioni spente resta il disegno fermo.
            while (!saver && !still) {
                delay(FRAME_MS)
                millis.longValue += FRAME_MS
            }
        }
    }

    Canvas(Modifier.fillMaxSize()) {
        // Il tempo si legge qui: cambia solo il disegno, non la composizione.
        val t = millis.longValue / 1000f
        if (theme == TalkyTheme.GALAXY) {
            particles.forEach { p ->
                val twinkle = 0.65f + 0.35f * sin(t * (1.2f + p.speed) + p.angle)
                drawCircle(
                    color = tint.copy(alpha = p.brightness * twinkle * 0.7f),
                    radius = p.size * density * 0.5f,
                    center = Offset(p.angle / (2f * PI.toFloat()) * size.width, p.radius * size.height)
                )
            }
        } else {
            val centre = Offset(size.width / 2f, size.height / 2f)
            val outer = min(size.width, size.height) * 0.48f
            val horizon = outer * 0.12f
            particles.forEach { p ->
                val life = 1f - (t * p.speed * 0.12f + p.angle / (2f * PI.toFloat())) % 1f
                val r = life * outer * (0.15f + p.radius * 0.85f) + horizon * 0.4f
                val a = p.angle + t * 0.7f * p.speed
                val fade = ((r - horizon) / (outer - horizon)).coerceIn(0f, 1f)
                drawCircle(
                    color = tint.copy(alpha = fade * p.brightness * 0.8f),
                    radius = p.size * density * 0.6f,
                    center = centre + Offset(cos(a) * r, sin(a) * r)
                )
            }
            drawCircle(Color.Black, horizon, centre)
        }
    }
}
