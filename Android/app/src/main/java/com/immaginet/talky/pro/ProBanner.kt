package com.immaginet.talky.pro

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.edit
import com.immaginet.talky.R
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.ui.theme.LocalPalette

private const val REST_MS = 7L * 24 * 60 * 60 * 1000

/** L'invito a Pro in Esplora e nell'elenco delle stazioni, come su iPhone: chiuso, tace per una settimana. */
@Composable
fun ProBanner(placement: String, modifier: Modifier = Modifier, onOpen: () -> Unit) {
    val context = LocalContext.current
    val ownership by ProStore.ownership.collectAsState()
    val memory = remember { context.getSharedPreferences("talky_pro", Context.MODE_PRIVATE) }
    val key = "banner_quiet_until_$placement"
    var quietUntil by remember { mutableStateOf(memory.getLong(key, 0)) }
    if (ownership.isPro || quietUntil > System.currentTimeMillis()) return

    val palette = LocalPalette.current
    LaunchedEffect(Unit) { FirebaseManager.trackEvent("upsell_banner_shown", mapOf("placement" to placement)) }
    Row(
        modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .background(palette.surface)
            .border(1.dp, palette.text.copy(alpha = 0.1f), RoundedCornerShape(16.dp))
            .clickable {
                FirebaseManager.trackEvent("upsell_banner_tapped", mapOf("placement" to placement))
                onOpen()
            }
            .padding(start = 14.dp, top = 8.dp, bottom = 8.dp, end = 4.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Box(Modifier.size(40.dp).background(Color(0xFFFFCC00), RoundedCornerShape(12.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_ui_antenna), null, Modifier.size(22.dp), Color.Black)
        }
        Column(Modifier.weight(1f)) {
            Text(
                stringResource(R.string.ios_upsell_title), color = palette.text, fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis
            )
            Text(stringResource(R.string.ios_upsell_subtitle), color = palette.textSecondary, fontSize = 12.sp, lineHeight = 16.sp)
        }
        IconButton(onClick = {
            quietUntil = System.currentTimeMillis() + REST_MS
            memory.edit { putLong(key, quietUntil) }
            FirebaseManager.trackEvent("upsell_banner_dismissed", mapOf("placement" to placement))
        }) {
            Icon(painterResource(R.drawable.ic_ui_close), stringResource(R.string.ios_upsell_dismiss), Modifier.size(16.dp), palette.textSecondary)
        }
    }
}
