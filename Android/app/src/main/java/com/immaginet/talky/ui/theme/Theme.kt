package com.immaginet.talky.ui.theme

import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider

@Composable
fun WalkieTalkieAndroidTheme(
    palette: TalkyPalette = DefaultPalette,
    content: @Composable () -> Unit
) {
    CompositionLocalProvider(LocalPalette provides palette) {
        MaterialTheme(
            colorScheme = darkColorScheme(
                primary = palette.accent,
                onPrimary = palette.background,
                secondary = palette.textSecondary,
                onSecondary = palette.background,
                background = palette.background,
                onBackground = palette.text,
                surface = palette.surface,
                onSurface = palette.text,
                onSurfaceVariant = palette.textSecondary
            ),
            typography = Typography,
            content = content
        )
    }
}
