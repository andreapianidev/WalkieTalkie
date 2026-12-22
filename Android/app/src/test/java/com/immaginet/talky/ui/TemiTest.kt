package com.immaginet.talky.ui

import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.compositeOver
import androidx.compose.ui.graphics.luminance
import com.immaginet.talky.pro.Ownership
import com.immaginet.talky.ui.theme.TalkyTheme
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class TemiTest {
    private fun contrast(text: Color, background: Color): Float {
        val a = text.compositeOver(background).luminance() + 0.05f
        val b = background.luminance() + 0.05f
        return maxOf(a, b) / minOf(a, b)
    }

    @Test
    fun `ci sono tutti i temi di iOS, con i loro id`() {
        assertEquals(
            "default ocean forest sunset midnight military retro80s vintageRadio cyberpunk stealth aurora " +
                "submarine hamRadio festival blackHole galaxy hacker wildfire arctic",
            TalkyTheme.entries.joinToString(" ") { it.id }
        )
    }

    @Test
    fun `il testo si legge su ogni fondo di ogni tema`() {
        for (theme in TalkyTheme.entries) {
            for (dark in listOf(false, true)) {
                val p = theme.colors(dark)
                val backgrounds = listOfNotNull(p.background, p.gradientTop, p.gradientBottom)
                val all = backgrounds + backgrounds.map { p.surface.compositeOver(it) }
                all.forEach { assertTrue("${theme.id} ${contrast(p.text, it)}", contrast(p.text, it) >= 4.5f) }
            }
        }
    }

    @Test
    fun `sul walkie giallo e grigio si leggono anche stato ed errori`() {
        for (dark in listOf(false, true)) {
            val p = TalkyTheme.DEFAULT.colors(dark)
            val card = p.surface.compositeOver(p.background)
            listOf(p.textSecondary, p.positive, p.alert).forEach {
                assertTrue("dark=$dark ${contrast(it, card)}", contrast(it, card) >= 4.5f)
            }
        }
    }

    @Test
    fun `gratis solo il tema base, gli altri con Pro o col pacchetto`() {
        val none = Ownership(isPro = false, hasThemes = false, known = true)
        assertEquals(listOf(TalkyTheme.DEFAULT), TalkyTheme.entries.filter { it.isUnlocked(none) })
        for (owned in listOf(none.copy(isPro = true), none.copy(hasThemes = true))) {
            assertTrue(TalkyTheme.entries.all { it.isUnlocked(owned) })
        }
    }

    @Test
    fun `finito Pro si torna al tema base, ma solo quando lo Store ha risposto`() {
        val unknown = Ownership(isPro = false, hasThemes = false, known = false)
        assertEquals(TalkyTheme.OCEAN, TalkyTheme.resolve(TalkyTheme.OCEAN, unknown))
        assertEquals(TalkyTheme.DEFAULT, TalkyTheme.resolve(TalkyTheme.OCEAN, unknown.copy(known = true)))
        assertEquals(
            TalkyTheme.OCEAN,
            TalkyTheme.resolve(TalkyTheme.OCEAN, unknown.copy(known = true, hasThemes = true))
        )
    }

    @Test
    fun `un id sconosciuto e' il tema base`() {
        assertEquals(TalkyTheme.DEFAULT, TalkyTheme.of(null))
        assertEquals(TalkyTheme.DEFAULT, TalkyTheme.of("tema-che-non-esiste"))
        assertEquals(TalkyTheme.HAM_RADIO, TalkyTheme.of("hamRadio"))
    }
}
