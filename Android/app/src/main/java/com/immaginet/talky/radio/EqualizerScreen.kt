package com.immaginet.talky.radio

import android.media.audiofx.AudioEffect
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette
import kotlin.math.abs

@Composable
fun EqualizerScreen(onClose: () -> Unit, onNeedPro: (String) -> Unit) {
    val context = LocalContext.current
    val palette = LocalPalette.current
    val ownership by ProStore.ownership.collectAsState()
    val saved by RadioEqualizer.preset.collectAsState()
    val active = saved.takeIf { it.allowed(ownership.isPro) } ?: EqPreset.FLAT
    val supported = remember {
        AudioEffect.queryEffects()?.any { it.type == AudioEffect.EFFECT_TYPE_EQUALIZER } == true
    }
    // Aperta dalle impostazioni, la radio puo' non essere mai partita.
    LaunchedEffect(Unit) { RadioEqualizer.load(context) }
    BackHandler(onBack = onClose)

    Column(Modifier.fillMaxSize().background(palette.background)) {
        RadioScreenHeader(stringResource(R.string.ios_equalizer_title), onClose)
        Column(
            modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                stringResource(if (supported) R.string.ios_equalizer_subtitle else R.string.radio_eq_unavailable),
                color = palette.textSecondary
            )
            EqPreset.entries.forEach { preset ->
                val selected = preset == active
                val shape = RoundedCornerShape(14.dp)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(shape)
                        .background(palette.surface)
                        .then(if (selected) Modifier.border(2.dp, palette.accent, shape) else Modifier)
                        .clickable(enabled = supported) {
                            if (!RadioEqualizer.select(context, preset)) onNeedPro("equalizer")
                        }
                        .padding(16.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        stringResource(preset.label),
                        color = palette.text,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                        modifier = Modifier.weight(1f)
                    )
                    if (!preset.allowed(ownership.isPro)) {
                        Text(
                            stringResource(R.string.ios_pro_badge),
                            color = palette.background,
                            style = MaterialTheme.typography.labelSmall,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier
                                .padding(end = 12.dp)
                                .background(palette.accent, MaterialTheme.shapes.small)
                                .padding(horizontal = 6.dp)
                        )
                    }
                    GainBars(preset)
                }
            }
        }
    }
}

/** Le cinque bande del preset, sopra e sotto lo zero. */
@Composable
private fun GainBars(preset: EqPreset) {
    val accent = LocalPalette.current.accent
    Canvas(Modifier.width(60.dp).height(32.dp)) {
        val scale = preset.gains.maxOf { abs(it) }.coerceAtLeast(1)
        val step = size.width / preset.gains.size
        val half = size.height / 2
        preset.gains.forEachIndexed { i, gain ->
            val tall = (abs(gain) * half / scale).coerceAtLeast(2.dp.toPx())
            drawRect(accent, Offset(i * step, if (gain >= 0) half - tall else half), Size(step * 0.6f, tall))
        }
    }
}
