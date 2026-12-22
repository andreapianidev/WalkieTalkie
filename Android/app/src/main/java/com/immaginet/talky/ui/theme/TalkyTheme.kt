package com.immaginet.talky.ui.theme

import androidx.annotation.StringRes
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontFamily
import com.immaginet.talky.R
import com.immaginet.talky.pro.Ownership

enum class SoundPack { MORSE, SONAR, RADIO, GLITCH, SYNTH }

/**
 * I temi di iOS, con gli stessi id (sono anche i nomi usati nella scheda dei temi
 * a pagamento) e le stesse palette. Il primo e' gratis, gli altri si sbloccano con
 * Talky Pro o col pacchetto temi.
 */
enum class TalkyTheme(
    val id: String,
    @param:StringRes val title: Int,
    val palette: TalkyPalette,
    val isPro: Boolean = true,
    val font: FontFamily? = null,
    val soundPack: SoundPack? = null
) {
    DEFAULT("default", R.string.ios_theme_name_default, palette = DefaultPalette, isPro = false),
    OCEAN(
        "ocean",
        R.string.ios_theme_name_ocean,
        palette = TalkyPalette(
            accent = Color(0.00f, 0.60f, 0.90f),
            background = Color(0.03f, 0.08f, 0.16f),
            surface = Color(0.06f, 0.14f, 0.26f),
            text = Color(0.90f, 0.95f, 1.00f),
            textSecondary = Color(0.65f, 0.78f, 0.92f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.02f, 0.06f, 0.14f),
            gradientBottom = Color(0.05f, 0.12f, 0.22f),
            cardStyle = CardStyle.CYBER,
            glow = Color(0.00f, 0.60f, 0.90f, 0.20f)
        )
    ),
    FOREST(
        "forest",
        R.string.ios_theme_name_forest,
        palette = TalkyPalette(
            accent = Color(0.20f, 0.70f, 0.30f),
            background = Color(0.04f, 0.10f, 0.06f),
            surface = Color(0.08f, 0.16f, 0.10f),
            text = Color(0.90f, 0.97f, 0.92f),
            textSecondary = Color(0.60f, 0.78f, 0.65f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.03f, 0.08f, 0.05f),
            gradientBottom = Color(0.06f, 0.14f, 0.08f),
            glow = Color(0.20f, 0.70f, 0.30f, 0.18f)
        )
    ),
    SUNSET(
        "sunset",
        R.string.ios_theme_name_sunset,
        palette = TalkyPalette(
            accent = Color(1.00f, 0.40f, 0.20f),
            background = Color(0.14f, 0.06f, 0.04f),
            surface = Color(0.20f, 0.10f, 0.06f),
            text = Color(1.00f, 0.94f, 0.90f),
            textSecondary = Color(0.85f, 0.65f, 0.55f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.12f, 0.05f, 0.03f),
            gradientBottom = Color(0.18f, 0.08f, 0.05f),
            glow = Color(1.00f, 0.40f, 0.20f, 0.20f)
        )
    ),
    MIDNIGHT(
        "midnight",
        R.string.ios_theme_name_midnight,
        palette = TalkyPalette(
            accent = Color(0.50f, 0.30f, 0.90f),
            background = Color(0.06f, 0.04f, 0.14f),
            surface = Color(0.10f, 0.07f, 0.22f),
            text = Color(0.92f, 0.90f, 1.00f),
            textSecondary = Color(0.62f, 0.58f, 0.82f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.04f, 0.03f, 0.12f),
            gradientBottom = Color(0.08f, 0.05f, 0.18f),
            cardStyle = CardStyle.CYBER,
            glow = Color(0.50f, 0.30f, 0.90f, 0.22f)
        )
    ),
    MILITARY(
        "military",
        R.string.ios_theme_name_military,
        font = FontFamily.Monospace,
        soundPack = SoundPack.MORSE,
        palette = TalkyPalette(
            accent = Color(0.42f, 0.50f, 0.20f),
            background = Color(0.06f, 0.08f, 0.05f),
            surface = Color(0.10f, 0.13f, 0.08f),
            text = Color(0.88f, 0.92f, 0.84f),
            textSecondary = Color(0.55f, 0.62f, 0.48f),
            cardStyle = CardStyle.FLAT,
            glow = Color(0.42f, 0.50f, 0.20f, 0.14f)
        )
    ),
    RETRO_80S(
        "retro80s",
        R.string.ios_theme_name_retro80s,
        font = FontFamily.Monospace,
        soundPack = SoundPack.SYNTH,
        palette = TalkyPalette(
            accent = Color(1.00f, 0.08f, 0.58f),
            background = Color(0.10f, 0.02f, 0.12f),
            surface = Color(0.16f, 0.04f, 0.18f),
            text = Color(0.98f, 0.85f, 1.00f),
            textSecondary = Color(0.75f, 0.40f, 0.85f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.08f, 0.01f, 0.10f),
            gradientBottom = Color(0.14f, 0.03f, 0.16f),
            cardStyle = CardStyle.CYBER,
            glow = Color(1.00f, 0.08f, 0.58f, 0.24f)
        )
    ),
    VINTAGE_RADIO(
        "vintageRadio",
        R.string.ios_theme_name_vintageradio,
        font = FontFamily.Serif,
        palette = TalkyPalette(
            accent = Color(0.65f, 0.42f, 0.20f),
            background = Color(0.10f, 0.07f, 0.04f),
            surface = Color(0.15f, 0.10f, 0.06f),
            text = Color(0.94f, 0.88f, 0.78f),
            textSecondary = Color(0.60f, 0.48f, 0.35f),
            glow = Color(0.65f, 0.42f, 0.20f, 0.16f)
        )
    ),
    CYBERPUNK(
        "cyberpunk",
        R.string.ios_theme_name_cyberpunk,
        font = FontFamily.Monospace,
        soundPack = SoundPack.GLITCH,
        palette = TalkyPalette(
            accent = Color(0.85f, 0.10f, 0.85f),
            background = Color(0.05f, 0.02f, 0.10f),
            surface = Color(0.10f, 0.04f, 0.16f),
            text = Color(0.90f, 0.95f, 1.00f),
            textSecondary = Color(0.60f, 0.40f, 0.85f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.04f, 0.01f, 0.08f),
            gradientBottom = Color(0.08f, 0.03f, 0.14f),
            cardStyle = CardStyle.CYBER,
            glow = Color(0.85f, 0.10f, 0.85f, 0.25f)
        )
    ),
    STEALTH(
        "stealth",
        R.string.ios_theme_name_stealth,
        font = FontFamily.Monospace,
        palette = TalkyPalette(
            accent = Color(0.20f, 0.20f, 0.22f),
            background = Color(0.03f, 0.03f, 0.04f),
            surface = Color(0.08f, 0.08f, 0.09f),
            text = Color(0.75f, 0.75f, 0.78f),
            textSecondary = Color(0.40f, 0.40f, 0.42f),
            cardStyle = CardStyle.FLAT
        )
    ),
    AURORA(
        "aurora",
        R.string.ios_theme_name_aurora,
        font = FontFamily.Serif,
        palette = TalkyPalette(
            accent = Color(0.50f, 0.86f, 1.00f),
            background = Color(0.04f, 0.08f, 0.14f),
            surface = Color(0.08f, 0.14f, 0.22f),
            text = Color(0.88f, 0.96f, 1.00f),
            textSecondary = Color(0.55f, 0.72f, 0.88f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.02f, 0.06f, 0.12f),
            gradientBottom = Color(0.06f, 0.12f, 0.20f),
            glow = Color(0.50f, 0.86f, 1.00f, 0.18f)
        )
    ),
    SUBMARINE(
        "submarine",
        R.string.ios_theme_name_submarine,
        soundPack = SoundPack.SONAR,
        palette = TalkyPalette(
            accent = Color(0.00f, 0.78f, 0.42f),
            background = Color(0.02f, 0.08f, 0.06f),
            surface = Color(0.04f, 0.14f, 0.10f),
            text = Color(0.82f, 0.98f, 0.90f),
            textSecondary = Color(0.45f, 0.72f, 0.58f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.01f, 0.06f, 0.04f),
            gradientBottom = Color(0.03f, 0.12f, 0.08f),
            cardStyle = CardStyle.CYBER,
            glow = Color(0.00f, 0.78f, 0.42f, 0.20f)
        )
    ),
    HAM_RADIO(
        "hamRadio",
        R.string.ios_theme_name_hamradio,
        font = FontFamily.Monospace,
        soundPack = SoundPack.RADIO,
        palette = TalkyPalette(
            accent = Color(0.82f, 0.41f, 0.12f),
            background = Color(0.08f, 0.06f, 0.04f),
            surface = Color(0.14f, 0.10f, 0.06f),
            text = Color(0.94f, 0.88f, 0.78f),
            textSecondary = Color(0.60f, 0.46f, 0.32f),
            glow = Color(0.82f, 0.41f, 0.12f, 0.16f)
        )
    ),
    FESTIVAL(
        "festival",
        R.string.ios_theme_name_festival,
        font = FontFamily.Monospace,
        palette = TalkyPalette(
            accent = Color(1.00f, 0.41f, 0.71f),
            background = Color(0.12f, 0.04f, 0.10f),
            surface = Color(0.18f, 0.07f, 0.15f),
            text = Color(1.00f, 0.90f, 0.97f),
            textSecondary = Color(0.80f, 0.50f, 0.72f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.10f, 0.03f, 0.08f),
            gradientBottom = Color(0.16f, 0.05f, 0.13f),
            cardStyle = CardStyle.CYBER,
            glow = Color(1.00f, 0.41f, 0.71f, 0.22f)
        )
    ),
    BLACK_HOLE(
        "blackHole",
        R.string.ios_theme_name_blackhole,
        palette = TalkyPalette(
            accent = Color(0.55f, 0.20f, 0.85f),
            background = Color(0.06f, 0.02f, 0.12f),
            surface = Color(0.10f, 0.04f, 0.18f),
            text = Color(0.90f, 0.82f, 1.00f),
            textSecondary = Color(0.58f, 0.40f, 0.82f),
            backgroundStyle = BackgroundStyle.ANIMATED,
            cardStyle = CardStyle.CYBER,
            glow = Color(0.55f, 0.20f, 0.85f, 0.26f)
        )
    ),
    GALAXY(
        "galaxy",
        R.string.ios_theme_name_galaxy,
        palette = TalkyPalette(
            accent = Color(0.25f, 0.45f, 0.95f),
            background = Color(0.02f, 0.03f, 0.10f),
            surface = Color(0.05f, 0.07f, 0.18f),
            text = Color(0.88f, 0.94f, 1.00f),
            textSecondary = Color(0.55f, 0.68f, 0.92f),
            backgroundStyle = BackgroundStyle.ANIMATED,
            cardStyle = CardStyle.CYBER,
            glow = Color(0.25f, 0.45f, 0.95f, 0.22f)
        )
    ),
    HACKER(
        "hacker",
        R.string.ios_theme_name_hacker,
        font = FontFamily.Monospace,
        soundPack = SoundPack.GLITCH,
        palette = TalkyPalette(
            accent = Color(0.00f, 1.00f, 0.20f),
            background = Color(0.02f, 0.06f, 0.02f),
            surface = Color(0.04f, 0.10f, 0.04f),
            text = Color(0.75f, 1.00f, 0.78f),
            textSecondary = Color(0.35f, 0.75f, 0.40f),
            cardStyle = CardStyle.FLAT,
            glow = Color(0.00f, 1.00f, 0.20f, 0.18f)
        )
    ),
    WILDFIRE(
        "wildfire",
        R.string.ios_theme_name_wildfire,
        font = FontFamily.Monospace,
        palette = TalkyPalette(
            accent = Color(1.00f, 0.35f, 0.05f),
            background = Color(0.14f, 0.04f, 0.02f),
            surface = Color(0.20f, 0.07f, 0.04f),
            text = Color(1.00f, 0.92f, 0.85f),
            textSecondary = Color(0.85f, 0.50f, 0.35f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.12f, 0.03f, 0.01f),
            gradientBottom = Color(0.18f, 0.06f, 0.03f),
            glow = Color(1.00f, 0.35f, 0.05f, 0.22f)
        )
    ),
    ARCTIC(
        "arctic",
        R.string.ios_theme_name_arctic,
        font = FontFamily.Serif,
        palette = TalkyPalette(
            accent = Color(0.55f, 0.90f, 0.98f),
            background = Color(0.06f, 0.10f, 0.16f),
            surface = Color(0.10f, 0.16f, 0.24f),
            text = Color(0.88f, 0.94f, 1.00f),
            textSecondary = Color(0.58f, 0.72f, 0.85f),
            backgroundStyle = BackgroundStyle.GRADIENT,
            gradientTop = Color(0.04f, 0.08f, 0.14f),
            gradientBottom = Color(0.08f, 0.14f, 0.22f),
            cardStyle = CardStyle.CYBER,
            glow = Color(0.55f, 0.90f, 0.98f, 0.16f)
        )
    );

    fun isUnlocked(ownership: Ownership): Boolean =
        !isPro || ownership.isPro || ownership.hasThemes

    /**
     * I colori con cui disegnare. Il tema base non usa la sua scheda: e' il walkie
     * giallo, o grigio con la modalita' scura, come i colori del catalogo di iOS.
     */
    fun colors(dark: Boolean): TalkyPalette = when {
        this != DEFAULT -> palette
        dark -> WalkieDark
        else -> WalkieYellow
    }

    companion object {
        fun of(id: String?): TalkyTheme = entries.firstOrNull { it.id == id } ?: DEFAULT

        /**
         * Il tema da mostrare. Se Pro e' finito si torna al gratuito, ma solo quando
         * Google Play ha risposto: prima, un abbonato senza rete lo perderebbe.
         */
        fun resolve(saved: TalkyTheme, ownership: Ownership): TalkyTheme =
            if (ownership.known && !saved.isUnlocked(ownership)) DEFAULT else saved
    }
}

private val WalkieYellow = TalkyPalette(
    // Sul giallo l'accento giallo sparirebbe: i comandi sono neri.
    accent = Color.Black,
    background = Color(1.0f, 0.84f, 0.0f),
    surface = Color(1.0f, 1.0f, 1.0f, 0.9f),
    text = Color.Black,
    textSecondary = Color.Black.copy(alpha = 0.7f),
    positive = Color(0.0f, 0.42f, 0.16f),
    alert = Color(0.72f, 0.07f, 0.05f)
)

private val WalkieDark = TalkyPalette(
    accent = Color(1.0f, 0.8f, 0.0f),
    background = Color(0.2f, 0.2f, 0.2f),
    // Piu' scura del grigio di iOS: li' sopra stato verde ed errore rosso si leggevano male.
    surface = Color(0.28f, 0.28f, 0.28f, 0.95f),
    text = Color.White,
    textSecondary = Color.White.copy(alpha = 0.9f),
    positive = Color(0.45f, 0.95f, 0.55f),
    alert = Color(1.0f, 0.6f, 0.55f)
)
