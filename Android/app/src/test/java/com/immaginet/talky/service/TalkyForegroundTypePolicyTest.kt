package com.immaginet.talky.service

import android.content.pm.ServiceInfo
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class TalkyForegroundTypePolicyTest {
    private val device = ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE
    private val media = ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK
    private val mic = ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE

    @Test
    fun `listening walkie is a connected device and nothing else`() {
        assertEquals(device, TalkyForegroundTypePolicy.types(true, playingAudio = false, recording = false, knowsMicrophone = true))
    }

    @Test
    fun `radio alone does not claim a connected device`() {
        assertEquals(media, TalkyForegroundTypePolicy.types(false, playingAudio = true, recording = false, knowsMicrophone = true))
    }

    @Test
    fun `talking over the walkie adds the microphone`() {
        assertEquals(device or mic, TalkyForegroundTypePolicy.types(true, playingAudio = false, recording = true, knowsMicrophone = true))
        assertEquals(device, TalkyForegroundTypePolicy.types(true, playingAudio = false, recording = true, knowsMicrophone = false))
    }

    @Test
    fun `with nothing running a valid type is still declared`() {
        assertEquals(device, TalkyForegroundTypePolicy.types(false, playingAudio = false, recording = false, knowsMicrophone = true))
    }

    @Test
    fun `microphone cannot be claimed from the background or without permission`() {
        assertFalse(TalkyForegroundTypePolicy.mayRecord(true, true, appVisible = false, alreadyRecording = false))
        assertFalse(TalkyForegroundTypePolicy.mayRecord(true, false, appVisible = true, alreadyRecording = false))
        assertTrue(TalkyForegroundTypePolicy.mayRecord(true, true, appVisible = true, alreadyRecording = false))
    }

    @Test
    fun `microphone taken while visible survives leaving the app`() {
        assertTrue(TalkyForegroundTypePolicy.mayRecord(true, true, appVisible = false, alreadyRecording = true))
        assertFalse(TalkyForegroundTypePolicy.mayRecord(false, true, appVisible = false, alreadyRecording = true))
    }
}
