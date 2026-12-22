package com.immaginet.talky.settings

import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.immaginet.talky.BuildConfig
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.contact.ContactSection
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.pro.Ownership
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.ui.LinkRow
import com.immaginet.talky.ui.Screen
import com.immaginet.talky.ui.SectionColumn
import com.immaginet.talky.ui.SectionHeader
import com.immaginet.talky.ui.SectionTitle
import com.immaginet.talky.ui.TalkyCard
import com.immaginet.talky.ui.openLink
import com.immaginet.talky.ui.openNotificationSettings
import com.immaginet.talky.ui.theme.LocalPalette
import com.immaginet.talky.R.drawable as Icons

private const val SOURCE_CODE = "https://github.com/andreapianidev/WalkieTalkie"

/** Le impostazioni, nell'ordine di iOS e con le sole voci che su Android esistono. */
@Composable
fun SettingsScreen(settings: TalkySettings, ownership: Ownership, onOpen: (Screen) -> Unit) {
    val context = LocalContext.current
    SectionColumn {
        SectionHeader(Icons.ic_ui_settings, stringResource(R.string.ios_settings), stringResource(R.string.ios_configure_app))
        ProSection(ownership.isPro, onOpen)
        AdsSection(settings, ownership.isPro)
        ContactSection(ownership.isPro)

        TalkyCard {
            SectionTitle(stringResource(R.string.ios_settings_personalization_title))
            val pro = !ownership.isPro
            LinkRow(
                stringResource(R.string.ios_settings_personalization_themes),
                subtitle = stringResource(settings.theme.title),
                pro = !ownership.isPro && !ownership.hasThemes,
                onClick = { onOpen(Screen.Themes) }
            )
            LinkRow(
                stringResource(R.string.ios_settings_personalization_history_title),
                subtitle = stringResource(R.string.ios_settings_personalization_history_subtitle),
                pro = pro,
                onClick = { onOpen(Screen.History) }
            )
            LinkRow(
                stringResource(R.string.ios_settings_personalization_sleep_timer_title),
                subtitle = stringResource(R.string.ios_settings_personalization_sleep_timer_subtitle),
                pro = pro,
                onClick = { onOpen(Screen.SleepTimer) }
            )
            LinkRow(
                stringResource(R.string.ios_settings_personalization_equalizer_title),
                subtitle = stringResource(R.string.ios_settings_personalization_equalizer_subtitle),
                pro = pro,
                onClick = { onOpen(Screen.Equalizer) }
            )
            LinkRow(
                stringResource(R.string.ios_settings_personalization_recordings_title),
                subtitle = stringResource(R.string.ios_settings_personalization_recordings_subtitle),
                pro = pro,
                onClick = { onOpen(Screen.Recordings) }
            )
            LinkRow(
                stringResource(R.string.ios_settings_personalization_private_channels_title),
                subtitle = stringResource(R.string.ios_settings_personalization_private_channels_subtitle),
                pro = pro,
                onClick = { onOpen(Screen.PrivateChannels) }
            )
        }

        TalkyCard {
            SectionTitle(stringResource(R.string.ios_notifications))
            LinkRow(
                stringResource(R.string.ios_enable_notifications),
                subtitle = stringResource(R.string.ios_notification_description),
                onClick = { context.openNotificationSettings() }
            )
        }

        TalkyCard {
            SectionTitle(stringResource(R.string.ios_audio))
            SwitchRow(
                stringResource(R.string.ios_haptic_feedback),
                stringResource(R.string.ios_vibration_on_buttons),
                settings.haptics,
                settings::changeHaptics
            )
            TextButton(onClick = settings::reset) { Text(stringResource(R.string.ios_reset_settings)) }
        }

        TalkyCard {
            SectionTitle(stringResource(R.string.ios_appearance))
            SwitchRow(
                stringResource(R.string.ios_dark_mode),
                stringResource(R.string.ios_dark_mode_description),
                settings.darkMode,
                settings::changeDarkMode
            )
        }

        Instructions()

        TalkyCard {
            SectionTitle(stringResource(R.string.ios_app_info))
            InfoRow(stringResource(R.string.ios_version), "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})")
            InfoRow(stringResource(R.string.ios_developed_by), stringResource(R.string.ui_author))
            LinkRow(
                stringResource(R.string.ios_website),
                subtitle = stringResource(R.string.ui_website_host),
                onClick = { context.openLink("https://www.andreapiani.com") }
            )
            LinkRow(
                stringResource(R.string.ios_open_source),
                subtitle = stringResource(R.string.ios_view_on_github),
                onClick = { context.openLink(SOURCE_CODE) }
            )
            LinkRow(
                stringResource(R.string.ios_license),
                subtitle = stringResource(R.string.ui_license_name),
                onClick = { context.openLink("$SOURCE_CODE/blob/main/LICENSE") }
            )
        }
    }
}

@Composable
private fun ProSection(isPro: Boolean, onOpen: (Screen) -> Unit) {
    val context = LocalContext.current
    TalkyCard {
        SectionTitle(stringResource(if (isPro) R.string.ios_settings_pro_title_active else R.string.ios_settings_pro_title))
        if (isPro) {
            LinkRow(stringResource(R.string.tour_yourpro_open), onClick = { onOpen(Screen.YourPro) })
            LinkRow(
                stringResource(R.string.ios_settings_pro_manage_subscription),
                subtitle = stringResource(R.string.ui_manage_subscription_subtitle),
                onClick = {
                    context.openLink("https://play.google.com/store/account/subscriptions?package=${context.packageName}")
                }
            )
        } else {
            Text(stringResource(R.string.ios_settings_pro_unlock_subtitle), color = LocalPalette.current.textSecondary)
            Button(onClick = { onOpen(Screen.Paywall("settings_manual")) }, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.ios_settings_pro_unlock), fontWeight = FontWeight.Bold)
            }
        }
        TextButton(onClick = { ProStore.restore() }) {
            Text(stringResource(R.string.ios_settings_pro_restore_purchases))
        }
    }
}

/** Chi ha Pro non ha pubblicita': la sezione non gli offre di toglierla. */
@Composable
private fun AdsSection(settings: TalkySettings, isPro: Boolean) {
    val activity = LocalActivity.current
    if (isPro) return
    val minutes = TalkySettings.adFreeMinutes(settings.adFreeUntil, System.currentTimeMillis())
    LaunchedEffect(Unit) { FirebaseManager.trackEvent("rewarded_cta_shown", mapOf("source" to "settings")) }
    TalkyCard {
        SectionTitle(stringResource(R.string.ios_ads_section_title))
        if (minutes > 0) {
            InfoRow(
                stringResource(R.string.ios_ads_removed_active),
                stringResource(R.string.ios_ads_removed_remaining, minutes)
            )
        } else {
            LinkRow(
                stringResource(R.string.ios_watch_ad_remove_ads),
                subtitle = stringResource(R.string.ios_watch_ad_remove_ads_subtitle),
                onClick = {
                    FirebaseManager.trackEvent("rewarded_cta_tapped", mapOf("source" to "settings"))
                    if (activity != null) {
                        AdManager.showRewarded(activity) { earned ->
                            if (earned) {
                                settings.grantAdFreeHour()
                                FirebaseManager.trackEvent("rewarded_reward_earned", mapOf("source" to "settings"))
                            }
                        }
                    }
                }
            )
        }
        if (AdManager.privacyOptionsRequired) {
            LinkRow(
                stringResource(R.string.ios_manage_privacy),
                onClick = { activity?.let(AdManager::showPrivacyOptions) }
            )
        }
    }
}

@Composable
private fun SwitchRow(title: String, subtitle: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    val palette = LocalPalette.current
    Row(
        modifier = Modifier.fillMaxWidth().toggleable(value = checked, role = Role.Switch, onValueChange = onChange),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, color = palette.text, style = MaterialTheme.typography.bodyLarge)
            Text(subtitle, color = palette.textSecondary, style = MaterialTheme.typography.bodySmall)
        }
        Switch(checked = checked, onCheckedChange = null)
    }
}

@Composable
private fun InfoRow(label: String, value: String) {
    val palette = LocalPalette.current
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = palette.textSecondary)
        Text(value, color = palette.text)
    }
}

@Composable
private fun Instructions() {
    val palette = LocalPalette.current
    val steps = listOf(
        R.string.ios_instruction_1_title to R.string.ios_instruction_1_description,
        R.string.ios_instruction_2_title to R.string.ios_instruction_2_description,
        R.string.ios_instruction_3_title to R.string.ui_instruction_connect,
        R.string.ios_instruction_4_title to R.string.ios_instruction_4_description,
        R.string.ios_instruction_5_title to R.string.ios_instruction_5_description
    )
    TalkyCard {
        SectionTitle(stringResource(R.string.ios_how_to_use))
        steps.forEachIndexed { index, (title, body) ->
            Column {
                Text("${index + 1}. ${stringResource(title)}", color = palette.text, fontWeight = FontWeight.SemiBold)
                Text(stringResource(body), color = palette.textSecondary, style = MaterialTheme.typography.bodySmall)
            }
        }
    }
}
