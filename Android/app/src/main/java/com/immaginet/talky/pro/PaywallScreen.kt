package com.immaginet.talky.pro

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.IconButtonDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.luminance
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.firebase.FirebaseManager
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.ads.RewardAdCard
import com.immaginet.talky.ui.openLink
import com.immaginet.talky.ui.theme.LocalPalette
import com.immaginet.talky.ui.theme.TalkyPalette
import kotlinx.coroutines.delay

private const val REPOSITORY = "https://github.com/andreapianidev/WalkieTalkie"

private val Brand = Color(0xFFFFCC00)

private val PLANS = listOf(Offer.WEEKLY, Offer.YEARLY, Offer.LIFETIME)
private val PRICE_RETRIES_MS = listOf(3_000L, 10_000L, 30_000L, 60_000L)

/** Carta chiara o notte calda con il giallo di Talky: la paywall ha colori suoi, come su iPhone, con ogni tema. */
@Composable
private fun paywallPalette(): TalkyPalette {
    val theme = LocalPalette.current
    return if (theme.background.luminance() < 0.3f) {
        theme.copy(
            accent = Brand, background = Color(0xFF0E0D0B), surface = Color(0xFF1F1B16),
            text = Color(0xFFF4EFE4), textSecondary = Color(0xFFA39A8B), positive = Color(0xFF4DCE85)
        )
    } else {
        theme.copy(
            accent = Brand, background = Color(0xFFFAF7F0), surface = Color(0xFFF1ECDE),
            text = Color(0xFF161513), textSecondary = Color(0xFF5C544A), positive = Color(0xFF1F7A4D)
        )
    }
}

@Composable
fun PaywallScreen(source: String, onClose: () -> Unit) {
    CompositionLocalProvider(LocalPalette provides paywallPalette()) { Paywall(source, onClose) }
}

@Composable
private fun Paywall(source: String, onClose: () -> Unit) {
    val palette = LocalPalette.current
    val context = LocalContext.current
    val activity = LocalActivity.current
    val shop by ProStore.shop.collectAsState()
    val ownership by ProStore.ownership.collectAsState()
    val notice by ProStore.notice.collectAsState()
    // Chi ha gia' chiuso due volte la paywall trova acceso "per sempre".
    var preferred by rememberSaveable {
        mutableStateOf(if (PaywallGate.memory.dismissed >= 2) Offer.LIFETIME else Offer.YEARLY)
    }
    var bought by rememberSaveable { mutableStateOf(false) }
    var seen by rememberSaveable { mutableStateOf(false) }

    val selected = selectedPlan(preferred, shop.prices.keys)
    val price = shop.prices[selected]

    fun close() {
        if (!ProStore.isPro) PaywallGate.dismissedWithoutPurchase(source, selected)
        onClose()
    }

    LaunchedEffect(Unit) {
        ProStore.consumeNotice()
        ProStore.refresh()
        // Ruotando il telefono la schermata rinasce, ma la persona l'ha vista una volta sola.
        if (!seen) {
            seen = true
            PaywallGate.shown(source)
        }
        // Rete assente o Play lento: i prezzi arrivano senza dover chiudere e riaprire.
        for (wait in PRICE_RETRIES_MS) {
            delay(wait)
            if (ProStore.shop.value.prices.keys.containsAll(PLANS)) break
            ProStore.retryPrices()
        }
    }
    DisposableEffect(Unit) {
        AdManager.paywallVisible = true
        onDispose { AdManager.paywallVisible = false }
    }
    LaunchedEffect(notice) {
        when (notice) {
            Notice.PURCHASED -> {
                ProStore.consumeNotice()
                if (ProStore.isPro) bought = true
            }
            Notice.RESTORED -> if (ProStore.isPro) {
                ProStore.consumeNotice()
                onClose()
            }
            else -> Unit
        }
    }

    if (bought) {
        YourProScreen(onClose)
        return
    }
    BackHandler { close() }
    // Ripristinati solo i temi: per la paywall non c'e' niente da ripristinare.
    NoticeDialog(if (notice == Notice.RESTORED && !ownership.isPro) Notice.NOTHING_TO_RESTORE else notice)

    Column(
        Modifier
            .fillMaxSize()
            .background(palette.background)
            .safeDrawingPadding()
            .verticalScroll(rememberScrollState())
            .wrapContentWidth()
            .widthIn(max = 600.dp)
            .padding(horizontal = 20.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(20.dp)
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(6.dp).background(Brand, CircleShape))
            Text(
                stringResource(R.string.ios_paywall_brand_label), Modifier.padding(start = 6.dp).weight(1f),
                palette.text, fontWeight = FontWeight.Black, fontSize = 11.sp, letterSpacing = 3.5.sp
            )
            IconButton(
                onClick = ::close,
                colors = IconButtonDefaults.iconButtonColors(containerColor = palette.text.copy(alpha = 0.06f))
            ) {
                Icon(painterResource(R.drawable.ic_ui_close), stringResource(R.string.ios_paywall_close), Modifier.size(18.dp), palette.text)
            }
        }
        Box(Modifier.size(88.dp).background(Brand, RoundedCornerShape(22.dp)), contentAlignment = Alignment.Center) {
            Icon(painterResource(R.drawable.ic_ui_antenna), null, Modifier.size(48.dp), Color.Black)
        }
        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(
                stringResource(R.string.ios_paywall_title), color = palette.text,
                fontSize = 30.sp, lineHeight = 35.sp, fontWeight = FontWeight.Bold
            )
            Text(stringResource(R.string.ios_paywall_subtitle), color = palette.textSecondary, fontSize = 15.sp, lineHeight = 20.sp)
        }

        when {
            ownership.hasLifetime ->
                Row(
                    Modifier.fillMaxWidth().background(palette.positive.copy(alpha = 0.12f), RoundedCornerShape(14.dp)).padding(14.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(painterResource(R.drawable.ic_ui_check), null, Modifier.size(18.dp), palette.positive)
                    Text(stringResource(R.string.ios_paywall_lifetime_owned), color = palette.text, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                }
            shop.status == ShopStatus.UNAVAILABLE -> Card {
                Text(stringResource(R.string.pro_store_unavailable_title), color = palette.text, fontWeight = FontWeight.Bold)
                Text(stringResource(R.string.pro_store_unavailable_body), color = palette.textSecondary, fontSize = 13.sp)
                AccentButton(stringResource(R.string.pro_open_play), enabled = true) {
                    context.openLink("https://play.google.com/store/apps/details?id=${context.packageName}")
                }
            }
            else -> {
                PlanList(shop, selected) { preferred = it }
                Comparison(shop.prices, selected)
                AccentButton(
                    text = when {
                        price != null && price.trialDays > 0 -> stringResource(R.string.ios_paywall_cta_trial, price.trialDays)
                        selected == Offer.LIFETIME -> stringResource(R.string.ios_paywall_cta_lifetime)
                        else -> stringResource(R.string.ios_paywall_cta_start)
                    },
                    enabled = price != null && selected != shop.subscription?.offer && selected !in shop.pending,
                    busy = shop.status == ShopStatus.CONNECTING
                ) {
                    if (selected == Offer.LIFETIME) {
                        FirebaseManager.trackEvent("lifetime_purchase_initiated", mapOf("trigger" to source))
                    }
                    activity?.let { ProStore.buy(it, selected) }
                }
                if (shop.pending.isNotEmpty()) {
                    Text(stringResource(R.string.pro_pending), color = palette.text, fontSize = 13.sp)
                }
                price?.let { RenewalTerms(selected, it) }
            }
        }

        HorizontalDivider(color = palette.text.copy(alpha = 0.1f))
        Column(verticalArrangement = Arrangement.spacedBy(14.dp)) {
            ProPerk.here.forEach { perk ->
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(26.dp).background(Brand.copy(alpha = 0.12f), CircleShape), contentAlignment = Alignment.Center) {
                        Icon(painterResource(perk.icon), null, Modifier.size(16.dp), Brand)
                    }
                    Text(perk.titleText(), color = palette.text, fontSize = 15.sp, fontWeight = FontWeight.Medium)
                }
            }
        }
        HorizontalDivider(color = palette.text.copy(alpha = 0.1f))

        Card {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(painterResource(R.drawable.ic_ui_heart), null, Modifier.size(13.dp), Brand)
                Text(
                    stringResource(R.string.ios_paywall_support_eyebrow), color = palette.textSecondary,
                    fontSize = 10.sp, letterSpacing = 2.sp, fontWeight = FontWeight.Black
                )
            }
            Text(stringResource(R.string.ios_paywall_support_title), color = palette.text, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.pro_support_body), color = palette.textSecondary, fontSize = 13.sp, lineHeight = 18.sp)
            Row(
                Modifier.clickable { openLink(context, REPOSITORY) }.padding(vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.CenterVertically
            ) {
                Icon(painterResource(R.drawable.ic_ui_code), null, Modifier.size(15.dp), palette.text.copy(alpha = 0.75f))
                Text(
                    stringResource(R.string.ios_paywall_support_github), color = palette.text.copy(alpha = 0.75f),
                    fontSize = 12.sp, fontWeight = FontWeight.SemiBold
                )
            }
        }
        RewardAdCard(source)
        shop.subscription?.let { subscription ->
            TextButton(
                onClick = { openLink(context, manageSubscriptionUrl(context, subscription.offer.productId)) },
                modifier = Modifier.align(Alignment.CenterHorizontally)
            ) { Text(stringResource(R.string.pro_manage_subscription), color = palette.text) }
        }
        LegalLinks(ProStore::restore)
    }
}

/** Il messaggio d'esito che merita un dialogo; l'annullamento non ne ha. */
@Composable
internal fun NoticeDialog(notice: Notice?) {
    val message = when (notice) {
        Notice.FAILED -> R.string.ios_paywall_error_purchase_failed
        Notice.NOTHING_TO_RESTORE -> R.string.ios_paywall_error_no_purchases
        Notice.RESTORE_FAILED -> R.string.ios_paywall_error_restore_failed
        Notice.PENDING -> R.string.pro_pending
        Notice.PLAN_CHANGE_SCHEDULED -> R.string.pro_plan_change_scheduled
        Notice.PURCHASED, Notice.RESTORED, null -> return
    }
    val palette = LocalPalette.current
    AlertDialog(
        onDismissRequest = ProStore::consumeNotice,
        containerColor = MaterialTheme.colorScheme.surface,
        text = { Text(stringResource(message), color = palette.text) },
        confirmButton = {
            TextButton(onClick = ProStore::consumeNotice) {
                Text(stringResource(android.R.string.ok), color = palette.text)
            }
        }
    )
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    val palette = LocalPalette.current
    Column(
        Modifier.fillMaxWidth().background(palette.surface, RoundedCornerShape(16.dp))
            .border(1.dp, palette.text.copy(alpha = 0.1f), RoundedCornerShape(16.dp)).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) { content() }
}

@Composable
private fun PlanList(shop: Shop, selected: Offer, onSelect: (Offer) -> Unit) {
    val answered = shop.status != ShopStatus.CONNECTING
    val weekly = shop.prices[Offer.WEEKLY]
    val yearly = shop.prices[Offer.YEARLY]
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        PLANS
            .filter { showsPlan(it, shop.prices.keys, answered) }
            .forEach { plan ->
                PlanRow(plan, shop.prices[plan]?.formatted, plan == selected, onClick = { onSelect(plan) }) { ink ->
                    val save = if (weekly != null && yearly != null) yearlySavingsPercent(weekly, yearly) else null
                    val lifetime = shop.prices[Offer.LIFETIME]
                    when {
                        plan == shop.subscription?.offer ->
                            Text(stringResource(R.string.pro_current_plan), color = ink, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                        plan == Offer.YEARLY && save != null -> Text(
                            stringResource(R.string.ios_paywall_badge_save, save),
                            Modifier.background(LocalPalette.current.positive, CircleShape).padding(horizontal = 8.dp, vertical = 2.dp),
                            Color.White, fontSize = 10.sp, lineHeight = 14.sp, letterSpacing = 0.8.sp, fontWeight = FontWeight.Black
                        )
                        plan == Offer.LIFETIME -> {
                            Text(
                                stringResource(R.string.ios_paywall_plan_lifetime_detail), color = ink,
                                fontSize = 12.sp, lineHeight = 16.sp, fontWeight = FontWeight.SemiBold
                            )
                            if (lifetime != null && yearly != null) {
                                Text(
                                    stringResource(R.string.ios_paywall_compare_lifetime_vs_yearly, lifetime.formatted, yearly.formatted),
                                    color = ink.copy(alpha = ink.alpha * 0.75f), fontSize = 11.sp, lineHeight = 15.sp
                                )
                            }
                        }
                    }
                }
            }
    }
}

/** Il piano scelto si rovescia: inchiostro scuro con le scritte chiare, o giallo di notte. */
@Composable
private fun PlanRow(
    plan: Offer,
    price: String?,
    selected: Boolean,
    onClick: () -> Unit,
    detail: @Composable ColumnScope.(Color) -> Unit
) {
    val palette = LocalPalette.current
    val night = palette.background.luminance() < 0.3f
    val (title, suffix) = when (plan) {
        Offer.WEEKLY -> R.string.ios_paywall_plan_weekly to R.string.ios_paywall_plan_weekly_suffix
        Offer.YEARLY -> R.string.ios_paywall_plan_yearly to R.string.ios_paywall_plan_yearly_suffix
        else -> R.string.ios_paywall_plan_lifetime to R.string.ios_paywall_plan_lifetime_suffix
    }
    val ink = if (!selected) palette.text else if (night) Color.Black else palette.background
    val inkSecondary = if (selected) ink.copy(alpha = 0.7f) else palette.textSecondary
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .background(if (!selected) palette.surface else if (night) Brand else palette.text, shape)
            .border(if (selected) 2.dp else 1.dp, if (selected) Brand else palette.text.copy(alpha = 0.1f), shape)
            .clip(shape)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp),
        horizontalArrangement = Arrangement.spacedBy(12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(
                selectedColor = if (night) Color.Black else Brand, unselectedColor = palette.textSecondary.copy(alpha = 0.6f)
            )
        )
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(title), color = ink, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            detail(inkSecondary)
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(price ?: "…", color = ink, fontSize = 20.sp, fontWeight = FontWeight.Black, maxLines = 1)
            Text(stringResource(suffix), color = inkSecondary, fontSize = 12.sp, fontWeight = FontWeight.Medium, maxLines = 1)
        }
    }
}

@Composable
private fun Comparison(prices: Map<Offer, Price>, selected: Offer) {
    if (selected == Offer.LIFETIME) return
    val yearly = prices[Offer.YEARLY] ?: return
    val weekly = prices[Offer.WEEKLY] ?: return
    if (yearlySavingsPercent(weekly, yearly) == null) return
    val text = stringResource(R.string.ios_paywall_compare_weekly_vs_yearly, yearly.formatted, yearOfWeekly(weekly))
    Text(text, color = LocalPalette.current.textSecondary, fontSize = 12.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
}

/** Prezzo, periodo e rinnovo scritti accanto al bottone, come chiede Google Play. */
@Composable
private fun RenewalTerms(plan: Offer, price: Price) {
    val text = when (plan) {
        Offer.WEEKLY ->
            if (price.trialDays > 0) stringResource(R.string.pro_renewal_trial_weekly, price.trialDays, price.formatted)
            else stringResource(R.string.pro_renewal_weekly, price.formatted)
        Offer.YEARLY ->
            if (price.trialDays > 0) stringResource(R.string.pro_renewal_trial_yearly, price.trialDays, price.formatted)
            else stringResource(R.string.pro_renewal_yearly, price.formatted)
        else -> stringResource(R.string.pro_renewal_once, price.formatted)
    }
    Text(text, color = LocalPalette.current.textSecondary, fontSize = 11.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
}
