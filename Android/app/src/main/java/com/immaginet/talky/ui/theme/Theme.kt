package com.immaginet.talky.ui.theme

import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.text.font.FontFamily

@Composable
fun WalkieTalkieAndroidTheme(
    palette: TalkyPalette = DefaultPalette,
    font: FontFamily? = null,
    content: @Composable () -> Unit
) {
    // Le superfici di Material devono essere opache: menu e dialoghi stanno sopra altro testo.
    val surface = palette.surface.compositeOver(palette.background)
    val base = if (palette.background.luminance() > 0.3f) lightColorScheme() else darkColorScheme()
    // In Stealth l'accento e' quasi nero sul nero: i comandi prendono il colore del testo.
    val accentContrast = (maxOf(palette.accent.luminance(), palette.background.luminance()) + 0.05f) /
        (minOf(palette.accent.luminance(), palette.background.luminance()) + 0.05f)
    val colors = base.copy(
        primary = if (accentContrast < 3f) palette.text else palette.accent,
        onPrimary = palette.background,
        secondary = palette.textSecondary,
        onSecondary = palette.background,
        secondaryContainer = surface,
        onSecondaryContainer = palette.text,
        background = palette.background,
        onBackground = palette.text,
        surface = surface,
        onSurface = palette.text,
        surfaceVariant = surface,
        onSurfaceVariant = palette.textSecondary,
        surfaceContainer = surface,
        surfaceContainerHigh = surface,
        surfaceContainerHighest = surface,
        surfaceContainerLow = surface,
        outline = palette.textSecondary,
        error = palette.alert
    )
    CompositionLocalProvider(LocalPalette provides palette, LocalContentColor provides palette.text) {
        MaterialTheme(colorScheme = colors, typography = typography(font), content = content)
    }
}
