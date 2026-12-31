package com.immaginet.talky

import android.app.Activity
import android.app.PendingIntent
import android.content.Intent
import android.os.ParcelFileDescriptor
import android.provider.Settings
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Google Play's payment sheet lives in our task, on top of MainActivity. Whoever leaves it for the bank's app and comes
 * back from the launcher icon must find it there: closed by Android, it reports a purchase cancelled by the user.
 */
@RunWith(AndroidJUnit4::class)
class PaymentSheetTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext

    @Test
    fun thePaymentSheetOutlivesATripToAnotherApp() {
        val main = opened(MainActivity::class.java.name) { shell(LAUNCHER_TAP) }
        // The billing library's own activity, with a system page in the place of Play's.
        val page = PendingIntent.getActivity(context, 0, Intent(Settings.ACTION_DISPLAY_SETTINGS), PendingIntent.FLAG_IMMUTABLE)
        val sheet = opened(BILLING) {
            main.startActivity(Intent().setClassName(context, BILLING).putExtra("BUY_INTENT", page))
        }
        assertEquals("the sheet is not in our task", main.taskId, sheet.taskId)
        Thread.sleep(3_000)
        assertEquals("the sheet closed on its own", false, sheet.isFinishing)

        shell("input keyevent HOME")
        Thread.sleep(3_000)
        shell(LAUNCHER_TAP)
        Thread.sleep(4_000)
        val closed = sheet.isFinishing || sheet.isDestroyed
        instrumentation.runOnMainSync { main.finishAndRemoveTask() }
        assertEquals("the launcher icon closed the payment sheet", false, closed)
    }

    private fun opened(name: String, start: () -> Unit): Activity {
        val monitor = instrumentation.addMonitor(name, null, false)
        start()
        val activity = instrumentation.waitForMonitorWithTimeout(monitor, 20_000)
        assertNotNull("$name did not open", activity)
        return activity!!
    }

    private fun shell(command: String) {
        ParcelFileDescriptor.AutoCloseInputStream(instrumentation.uiAutomation.executeShellCommand(command)).use { it.readBytes() }
    }

    private companion object {
        const val BILLING = "com.android.billingclient.api.ProxyBillingActivity"
        // New task, reset if needed: the flags of a tap on the icon.
        const val LAUNCHER_TAP = "am start -a android.intent.action.MAIN -c android.intent.category.LAUNCHER -f 0x10200000 " +
            "-n com.immaginet.talky.android/com.immaginet.talky.MainActivity"
    }
}
