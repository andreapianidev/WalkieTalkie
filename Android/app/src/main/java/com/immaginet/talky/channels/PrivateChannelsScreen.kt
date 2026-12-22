package com.immaginet.talky.channels

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.pairing.WalkieButton
import com.immaginet.talky.pairing.WalkieCard
import com.immaginet.talky.pairing.WalkiePage
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.protocol.PrivateChannelId
import com.immaginet.talky.protocol.TalkyProtocol
import com.immaginet.talky.ui.theme.LocalPalette

/** [onChannelChange] e' `TalkyForegroundService.setChannel`, [currentChannel] quello del walkie. */
@Composable
fun PrivateChannelsScreen(
    currentChannel: String,
    onChannelChange: (String) -> Unit,
    onClose: () -> Unit,
    onNeedPro: (String) -> Unit
) {
    val context = LocalContext.current
    val channels = remember { PrivateChannels.of(context) }
    val ownership by ProStore.ownership.collectAsState()
    val palette = LocalPalette.current
    var name by rememberSaveable { mutableStateOf("") }
    // La password non va nello stato salvato dal sistema.
    var password by remember { mutableStateOf("") }
    val isPublic = currentChannel == TalkyProtocol.DEFAULT_CHANNEL

    WalkiePage(stringResource(R.string.ios_private_channels_title), onClose) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // Chi ha perso Pro deve comunque poter uscire dal canale privato.
            if (!isPublic) {
                WalkieCard {
                    Text(stringResource(R.string.ios_private_channels_private_state_title), color = palette.textSecondary)
                    Text(
                        channels.channelName.ifEmpty { stringResource(R.string.ios_private_channels_channel_fallback) },
                        color = palette.text,
                        fontWeight = FontWeight.Bold,
                        style = MaterialTheme.typography.titleMedium
                    )
                    Text(stringResource(R.string.ios_private_channels_private_state_description), color = palette.textSecondary)
                    WalkieButton(stringResource(R.string.ios_private_channels_leave)) {
                        channels.channelName = ""
                        onChannelChange(TalkyProtocol.DEFAULT_CHANNEL)
                        onClose()
                    }
                }
            } else {
                WalkieCard {
                    Text(
                        stringResource(R.string.ios_private_channels_public_state_title),
                        color = palette.text,
                        fontWeight = FontWeight.Bold
                    )
                    Text(stringResource(R.string.ios_private_channels_public_state_description), color = palette.textSecondary)
                }
            }

            if (!ownership.isPro) {
                WalkieCard {
                    Text(stringResource(R.string.ios_private_channels_paywall_pro_feature), color = palette.accent)
                    Text(
                        stringResource(R.string.ios_private_channels_paywall_headline),
                        color = palette.text,
                        fontWeight = FontWeight.Bold
                    )
                    Text(stringResource(R.string.ios_private_channels_paywall_description), color = palette.textSecondary)
                    WalkieButton(stringResource(R.string.ios_private_channels_paywall_cta)) {
                        onNeedPro("private_channel_attempt")
                    }
                }
            } else {
                WalkieCard {
                    Text(stringResource(R.string.ios_private_channels_form_title), color = palette.text, fontWeight = FontWeight.Bold)
                    val fieldColors = OutlinedTextFieldDefaults.colors(
                        focusedTextColor = palette.text,
                        unfocusedTextColor = palette.text,
                        focusedBorderColor = palette.accent,
                        focusedLabelColor = palette.accent,
                        unfocusedLabelColor = palette.textSecondary
                    )
                    OutlinedTextField(
                        value = name,
                        onValueChange = { name = it },
                        label = { Text(stringResource(R.string.ios_private_channels_form_name_label)) },
                        placeholder = { Text(stringResource(R.string.ios_private_channels_form_name_placeholder)) },
                        singleLine = true,
                        colors = fieldColors,
                        modifier = Modifier.fillMaxWidth()
                    )
                    OutlinedTextField(
                        value = password,
                        onValueChange = { password = it },
                        label = { Text(stringResource(R.string.ios_private_channels_form_password_label)) },
                        placeholder = { Text(stringResource(R.string.ios_private_channels_form_password_placeholder)) },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                        colors = fieldColors,
                        modifier = Modifier.fillMaxWidth()
                    )
                    WalkieButton(
                        stringResource(R.string.ios_private_channels_form_submit),
                        enabled = PrivateChannelRules.check(true, name, password) == null
                    ) {
                        channels.channelName = name.trim()
                        onChannelChange(PrivateChannelId.fromPassword(password))
                        onClose()
                    }
                    Text(
                        stringResource(R.string.ios_private_channels_form_hint),
                        color = palette.textSecondary,
                        style = MaterialTheme.typography.bodySmall
                    )
                    Text(
                        stringResource(R.string.private_dialog_warning),
                        color = palette.textSecondary,
                        style = MaterialTheme.typography.bodySmall
                    )
                }
            }
        }
    }
}
