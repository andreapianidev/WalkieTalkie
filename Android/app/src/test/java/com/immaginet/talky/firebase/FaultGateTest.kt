package com.immaginet.talky.firebase

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class FaultGateTest {
    private val gate = FaultGate()

    @Test
    fun `the same fault is told once every ten minutes`() {
        assertTrue(gate.lets(Fault.RADIO_FAILED, "Radio A", online = true, nowMs = 0))
        assertFalse(gate.lets(Fault.RADIO_FAILED, "Radio A", online = true, nowMs = 599_000))
        assertTrue(gate.lets(Fault.RADIO_FAILED, "Radio B", online = true, nowMs = 1_000))
        assertTrue(gate.lets(Fault.RADIO_FAILED, "Radio A", online = true, nowMs = 600_000))
    }

    @Test
    fun `without a network only the walkie can be at fault`() {
        assertFalse(gate.lets(Fault.RADIO_SILENT, "Radio A", online = false, nowMs = 0))
        assertTrue(gate.lets(Fault.VOICE_NOT_SENT, "talky1", online = false, nowMs = 0))
        // Quello taciuto senza rete non conta come gia' detto.
        assertTrue(gate.lets(Fault.RADIO_SILENT, "Radio A", online = true, nowMs = 1))
    }

    @Test
    fun `a launch never sends more than its share`() {
        val sent = (1..100).count { gate.lets(Fault.MIC_FAILED, "$it", online = true, nowMs = 0) }
        assertEquals(FaultGate.PER_LAUNCH, sent)
    }

    @Test
    fun `iPhone and Android use the same names`() {
        val swift = File("../../Shared/WidgetLink/Faults.swift").readText()
        val names = Regex("\"(fault_[a-z_]+)\"").findAll(swift).map { it.groupValues[1] }.toSet()
        val here = Fault.entries.map { it.event }.toSet()
        // Il Watch c'e' solo con l'iPhone, il servizio in primo piano solo su Android.
        assertEquals(setOf("fault_watch_link"), names - here)
        assertEquals(setOf("fault_background_refused"), here - names)
        assertTrue(names.all { it.length <= 40 })
    }
}
