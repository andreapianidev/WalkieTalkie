package com.immaginet.talky.radio

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.theme.LocalPalette

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SleepTimerSheet(onClose: () -> Unit, onNeedPro: (String) -> Unit) {
    val palette = LocalPalette.current
    val ownership by ProStore.ownership.collectAsState()
    val left by SleepTimer.shared.remaining.collectAsState()
    ModalBottomSheet(onDismissRequest = onClose, containerColor = MaterialTheme.colorScheme.surface) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(start = 24.dp, end = 24.dp, bottom = 32.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Text(
                stringResource(R.string.ios_sleep_timer_title),
                color = palette.text,
                style = MaterialTheme.typography.titleLarge,
                fontWeight = FontWeight.Bold
            )
            val accent = ButtonDefaults.buttonColors(containerColor = palette.accent, contentColor = palette.background)
            val running = left
            when {
                !ownership.isPro -> {
                    Text(
                        stringResource(R.string.ios_sleep_timer_paywall_message),
                        color = palette.text,
                        textAlign = TextAlign.Center
                    )
                    Button(
                        onClick = {
                            onClose()
                            onNeedPro("sleep_timer")
                        },
                        colors = accent,
                        modifier = Modifier.fillMaxWidth()
                    ) { Text(stringResource(R.string.ios_sleep_timer_unlock_pro)) }
                }
                running != null -> {
                    Text(stringResource(R.string.ios_sleep_timer_countdown_label), color = palette.textSecondary)
                    Text(
                        SleepTimer.format(running),
                        color = palette.text,
                        fontSize = 64.sp,
                        fontWeight = FontWeight.Bold,
                        fontFamily = FontFamily.Monospace
                    )
                    Button(
                        onClick = SleepTimer.shared::cancel,
                        colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error),
                        modifier = Modifier.fillMaxWidth()
                    ) { Text(stringResource(R.string.ios_sleep_timer_cancel)) }
                }
                else -> {
                    Text(stringResource(R.string.ios_sleep_timer_picker_prompt), color = palette.textSecondary)
                    SleepTimer.MINUTES.forEach { minutes ->
                        Text(
                            stringResource(R.string.radio_minutes, minutes),
                            color = palette.text,
                            style = MaterialTheme.typography.titleMedium,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(14.dp))
                                .background(palette.accent.copy(alpha = 0.15f))
                                .clickable { if (SleepTimer.shared.start(minutes, ownership.isPro)) onClose() }
                                .padding(16.dp)
                        )
                    }
                }
            }
        }
    }
}
