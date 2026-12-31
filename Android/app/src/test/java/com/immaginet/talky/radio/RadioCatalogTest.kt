package com.immaginet.talky.radio

import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Test

class RadioCatalogTest {
    private val swift = sequenceOf(File("../Shared/RealRadio/RadioManager.swift"), File("../../Shared/RealRadio/RadioManager.swift"))
        .first { it.isFile }.readText()

    /** La stazione di riserva di resumeStation ripete l'id 1: conta la prima. */
    private val ios = Regex(
        """RadioStation\(id: (\d+), name: "([^"]*)", country: "([^"]*)", frequency: "([^"]*)", streamURL: "([^"]*)", genre: "([^"]*)"(?:, isPro: (true|false))?\)"""
    ).findAll(swift).map { match ->
        val (id, name, country, dial, url, genre, pro) = match.destructured
        RadioStation(id.toInt(), name, country, dial, url, genre, pro.toBooleanStrictOrNull() ?: (id.toInt() > 30))
    }.distinctBy { it.id }.toList()

    @Test
    fun `catalogue is the iPhone one, station by station`() {
        assertEquals(535, radioCatalog.size)
        assertEquals(ios, radioCatalog)
    }

    @Test
    fun `free stations are the first thirty plus the ones marked free`() {
        assertEquals(251, radioCatalog.count { !it.isPro })
        val withFree = radioCatalog.filter { !it.isPro }.map { it.country }.toSet()
        assertEquals(emptySet<String>(), radioCatalog.map { it.country }.toSet() - withFree)
        assertEquals(false, radioCatalog.first { it.id == 137 }.isPro)
        assertEquals(true, radioCatalog.first { it.id == 31 }.isPro)
    }

    @Test
    fun `every country has a flag and a localised name`() {
        radioCatalog.map { it.country }.distinct().filter { it != "Internet" }.forEach {
            assert(RadioStation.flagOf(it) != "🌐") { "nessuna bandiera per $it" }
        }
    }
}
