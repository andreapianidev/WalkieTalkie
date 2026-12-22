package com.immaginet.talky.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.immaginet.talky.R
import com.immaginet.talky.pro.ProStore
import com.immaginet.talky.settings.TalkySettings
import com.immaginet.talky.ui.theme.LocalPalette
import com.immaginet.talky.ui.theme.TalkyTheme

@Composable
fun ThemesScreen(settings: TalkySettings, onClose: () -> Unit, onNeedThemes: (themeId: String) -> Unit) {
    val ownership by ProStore.ownership.collectAsState()
    val palette = LocalPalette.current
    Column(Modifier.fillMaxSize()) {
        ScreenBar(stringResource(R.string.ios_theme_title), onClose)
        Text(
            stringResource(R.string.ios_theme_subtitle),
            modifier = Modifier.padding(horizontal = 20.dp),
            color = palette.textSecondary
        )
        LazyVerticalGrid(
            columns = GridCells.Adaptive(140.dp),
            contentPadding = PaddingValues(20.dp),
            horizontalArrangement = Arrangement.spacedBy(16.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            items(TalkyTheme.entries) { theme ->
                val preview = theme.colors(dark = settings.darkMode)
                val selected = settings.theme == theme
                val shape = RoundedCornerShape(14.dp)
                Column(
                    modifier = Modifier.selectable(selected = selected, role = Role.RadioButton) {
                        if (theme.isUnlocked(ownership)) settings.chooseTheme(theme) else onNeedThemes(theme.id)
                    },
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(100.dp)
                            .clip(shape)
                            .background(
                                Brush.verticalGradient(
                                    listOf(
                                        preview.gradientTop ?: preview.background,
                                        preview.gradientBottom ?: preview.background
                                    )
                                )
                            )
                            .border(
                                if (selected) 3.dp else 1.dp,
                                if (selected) MaterialTheme.colorScheme.primary else palette.text.copy(alpha = 0.15f),
                                shape
                            ),
                        contentAlignment = Alignment.Center
                    ) {
                        Box(
                            Modifier.size(56.dp).clip(RoundedCornerShape(8.dp)).background(preview.surface),
                            contentAlignment = Alignment.Center
                        ) {
                            val dot = if (theme == TalkyTheme.DEFAULT) theme.palette.accent else preview.accent
                            Box(Modifier.size(26.dp).clip(CircleShape).background(dot))
                        }
                        if (!theme.isUnlocked(ownership)) {
                            ProBadge(Modifier.align(Alignment.TopEnd).padding(8.dp))
                        }
                        if (selected) {
                            Icon(
                                painterResource(R.drawable.ic_ui_check),
                                null,
                                tint = preview.text,
                                modifier = Modifier.align(Alignment.BottomEnd).padding(8.dp)
                            )
                        }
                    }
                    Text(
                        stringResource(theme.title),
                        color = palette.text,
                        style = MaterialTheme.typography.bodyMedium,
                        textAlign = TextAlign.Center
                    )
                }
            }
        }
    }
}
