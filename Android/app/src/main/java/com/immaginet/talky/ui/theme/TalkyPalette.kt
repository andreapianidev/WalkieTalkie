package com.immaginet.talky.ui.theme

import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

enum class BackgroundStyle { SOLID, GRADIENT, ANIMATED }

enum class CardStyle { FLAT, ELEVATED, CYBER }

/** I colori di un tema: stessi campi di ThemeMetadata su iOS. */
data class TalkyPalette(
    val accent: Color,
    val background: Color,
    val surface: Color,
    val text: Color,
    val textSecondary: Color,
    val backgroundStyle: BackgroundStyle = BackgroundStyle.SOLID,
    val gradientTop: Color? = null,
    val gradientBottom: Color? = null,
    val cardStyle: CardStyle = CardStyle.ELEVATED,
    val glow: Color? = null,
    // Display, barra in basso e tasti tondi restano neri con le cifre gialle in
    // ogni tema, come i pezzi di un apparato vero.
    val instrument: Color = Color.Black,
    val onInstrument: Color = Color.White,
    val lcd: Color = Color(1.0f, 0.8f, 0.0f),
    val positive: Color = Color(0.20f, 0.78f, 0.35f),
    val alert: Color = Color(0.91f, 0.26f, 0.21f)
)

val DefaultPalette = TalkyPalette(
    accent = Color(1.0f, 0.8f, 0.0f),
    background = Color(0.08f, 0.08f, 0.10f),
    surface = Color(0.14f, 0.14f, 0.17f),
    text = Color.White,
    textSecondary = Color.White.copy(alpha = 0.65f),
    glow = Color(1.0f, 0.8f, 0.0f, 0.22f)
)

/** Ogni schermata prende i colori da qui, mai scritti a mano. */
val LocalPalette = staticCompositionLocalOf { DefaultPalette }
