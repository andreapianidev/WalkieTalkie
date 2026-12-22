package com.immaginet.talky.ui.theme

import androidx.compose.material3.Typography
import androidx.compose.ui.text.font.FontFamily

private val system = Typography()

/** Military, Cyberpunk, Vintage e gli altri hanno il loro carattere, come su iPhone. */
fun typography(font: FontFamily?): Typography = if (font == null) system else system.run {
    copy(
        headlineMedium = headlineMedium.copy(fontFamily = font),
        headlineSmall = headlineSmall.copy(fontFamily = font),
        titleLarge = titleLarge.copy(fontFamily = font),
        titleMedium = titleMedium.copy(fontFamily = font),
        titleSmall = titleSmall.copy(fontFamily = font),
        bodyLarge = bodyLarge.copy(fontFamily = font),
        bodyMedium = bodyMedium.copy(fontFamily = font),
        bodySmall = bodySmall.copy(fontFamily = font),
        labelLarge = labelLarge.copy(fontFamily = font),
        labelMedium = labelMedium.copy(fontFamily = font),
        labelSmall = labelSmall.copy(fontFamily = font)
    )
}
