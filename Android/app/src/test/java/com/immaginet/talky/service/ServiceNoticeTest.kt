package com.immaginet.talky.service

import com.immaginet.talky.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ServiceNoticeTest {
    private val channel = NoticeText.Plain("ch1")

    @Test
    fun `radio shows station and dial with stop, next and mute`() {
        val notice = ServiceNotice.of(ServiceState(channel = channel, station = "RTL 102.5", dial = "102.5"))

        assertEquals(NoticeChannel.RADIO, notice.channel)
        assertEquals(NoticeText.Plain("RTL 102.5"), notice.title)
        assertEquals(NoticeText.Plain("102.5"), notice.text)
        assertEquals(
            listOf(NoticeAction.STOP_PLAYBACK, NoticeAction.NEXT, NoticeAction.MUTE),
            notice.actions
        )
    }

    @Test
    fun `an incoming voice names the talker over the radio`() {
        val notice = ServiceNotice.of(
            ServiceState(channel = channel, station = "RTL 102.5", receiving = true, talker = "Pixel")
        )

        assertEquals(NoticeChannel.WALKIE, notice.channel)
        assertEquals(NoticeText.Res(R.string.ios_live_speaking, listOf("Pixel")), notice.text)
    }

    @Test
    fun `unknown talker is not invented`() {
        val notice = ServiceNotice.of(ServiceState(channel = channel, receiving = true))

        assertEquals(NoticeText.Res(R.string.ios_receiving_audio_message), notice.text)
    }

    @Test
    fun `idle walkie counts connected phones`() {
        val notice = ServiceNotice.of(ServiceState(channel = channel, peers = 2, muted = true))

        assertEquals(NoticeText.Res(R.string.ios_status_connected_count, listOf(2)), notice.text)
        assertEquals(listOf(NoticeAction.UNMUTE, NoticeAction.STOP), notice.actions)
    }

    @Test
    fun `the service stays only while something is running`() {
        assertFalse(ServiceState().keepsAlive)
        assertTrue(ServiceState(channel = channel).keepsAlive)
        assertTrue(ServiceState(station = "FIP").keepsAlive)
        assertTrue(ServiceState(work = "CB 19" to "27.185").keepsAlive)
    }

    @Test
    fun `speaker alerts of one type are two seconds apart`() {
        val cooldown = NotificationCooldown()

        assertTrue(cooldown.allow("incoming", 10_000))
        assertFalse(cooldown.allow("incoming", 11_999))
        assertTrue(cooldown.allow("lost", 11_999))
        assertTrue(cooldown.allow("incoming", 12_000))
    }
}
