package com.immaginet.talky.pro

import androidx.activity.compose.BackHandler
import androidx.activity.compose.LocalActivity
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.RadioButton
import androidx.compose.material3.RadioButtonDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.immaginet.talky.R
import com.immaginet.talky.ads.AdManager
import com.immaginet.talky.ads.RewardAdCard
import com.immaginet.talky.ui.openLink
import com.immaginet.talky.ui.theme.LocalPalette

private const val REPOSITORY = "https://github.com/andreapianidev/WalkieTalkie"

@Composable
fun PaywallScreen(source: String, onClose: () -> Unit) {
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

    val selected = selectedPlan(preferred, shop.prices.keys)
    val price = shop.prices[selected]

    fun close() {
        if (!ProStore.isPro) PaywallGate.dismissedWithoutPurchase(source, selected)
        onClose()
    }

    LaunchedEffect(Unit) {
        ProStore.consumeNotice()
        ProStore.refresh()
        PaywallGate.shown(source)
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
            .padding(horizontal = 20.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(16.dp)
    ) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Text(stringResource(R.string.ios_paywall_brand_label), color = palette.accent, fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
            TextButton(onClick = ::close) { Text(stringResource(R.string.ios_paywall_close), color = palette.text) }
        }
        Text(stringResource(R.string.ios_paywall_title), color = palette.text, fontSize = 30.sp, fontWeight = FontWeight.Bold)
        Text(stringResource(R.string.ios_paywall_subtitle), color = palette.textSecondary, fontSize = 15.sp)

        when {
            ownership.hasLifetime ->
                Card { Text(stringResource(R.string.ios_paywall_lifetime_owned), color = palette.text, fontWeight = FontWeight.SemiBold) }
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
                    activity?.let { ProStore.buy(it, selected) }
                }
                if (shop.pending.isNotEmpty()) {
                    Text(stringResource(R.string.pro_pending), color = palette.accent, fontSize = 13.sp)
                }
                price?.let { RenewalTerms(selected, it) }
            }
        }

        ProPerk.here.forEach { PerkRow(it.titleText()) }

        Card {
            Text(stringResource(R.string.ios_paywall_support_eyebrow), color = palette.textSecondary, fontSize = 10.sp, fontWeight = FontWeight.ExtraBold)
            Text(stringResource(R.string.ios_paywall_support_title), color = palette.text, fontWeight = FontWeight.Bold)
            Text(stringResource(R.string.pro_support_body), color = palette.textSecondary, fontSize = 13.sp)
            TextLink(stringResource(R.string.ios_paywall_support_github)) { openLink(context, REPOSITORY) }
        }
        RewardAdCard(source)
        shop.subscription?.let { subscription ->
            TextButton(
                onClick = { openLink(context, manageSubscriptionUrl(context, subscription.offer.productId)) },
                modifier = Modifier.align(Alignment.CenterHorizontally)
            ) { Text(stringResource(R.string.pro_manage_subscription), color = palette.accent) }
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
        containerColor = palette.surface,
        text = { Text(stringResource(message), color = palette.text) },
        confirmButton = {
            TextButton(onClick = ProStore::consumeNotice) {
                Text(stringResource(android.R.string.ok), color = palette.accent)
            }
        }
    )
}

@Composable
private fun Card(content: @Composable () -> Unit) {
    val palette = LocalPalette.current
    Column(
        Modifier.fillMaxWidth().background(palette.surface, RoundedCornerShape(16.dp)).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp)
    ) { content() }
}

@Composable
private fun PlanList(shop: Shop, selected: Offer, onSelect: (Offer) -> Unit) {
    val answered = shop.status != ShopStatus.CONNECTING
    val weekly = shop.prices[Offer.WEEKLY]
    val yearly = shop.prices[Offer.YEARLY]
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        listOf(Offer.WEEKLY, Offer.YEARLY, Offer.LIFETIME)
            .filter { showsPlan(it, shop.prices.keys, answered) }
            .forEach { plan ->
                val detail = when {
                    plan == shop.subscription?.offer -> stringResource(R.string.pro_current_plan)
                    plan == Offer.YEARLY && weekly != null && yearly != null ->
                        yearlySavingsPercent(weekly, yearly)?.let { stringResource(R.string.ios_paywall_badge_save, it) }
                    plan == Offer.LIFETIME -> stringResource(R.string.ios_paywall_plan_lifetime_detail)
                    else -> null
                }
                PlanRow(plan, shop.prices[plan]?.formatted, detail, plan == selected) { onSelect(plan) }
            }
    }
}

@Composable
private fun PlanRow(plan: Offer, price: String?, detail: String?, selected: Boolean, onClick: () -> Unit) {
    val palette = LocalPalette.current
    val (title, suffix) = when (plan) {
        Offer.WEEKLY -> R.string.ios_paywall_plan_weekly to R.string.ios_paywall_plan_weekly_suffix
        Offer.YEARLY -> R.string.ios_paywall_plan_yearly to R.string.ios_paywall_plan_yearly_suffix
        else -> R.string.ios_paywall_plan_lifetime to R.string.ios_paywall_plan_lifetime_suffix
    }
    val shape = RoundedCornerShape(16.dp)
    Row(
        Modifier
            .fillMaxWidth()
            .background(palette.surface, shape)
            .border(if (selected) 2.dp else 1.dp, if (selected) palette.accent else palette.textSecondary.copy(alpha = 0.2f), shape)
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        RadioButton(
            selected = selected,
            onClick = null,
            colors = RadioButtonDefaults.colors(selectedColor = palette.accent, unselectedColor = palette.textSecondary)
        )
        Column(Modifier.weight(1f).padding(horizontal = 12.dp)) {
            Text(stringResource(title), color = palette.text, fontWeight = FontWeight.Bold)
            detail?.let { Text(it, color = palette.textSecondary, fontSize = 12.sp) }
        }
        Column(horizontalAlignment = Alignment.End) {
            Text(price ?: "…", color = palette.text, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
            Text(stringResource(suffix), color = palette.textSecondary, fontSize = 12.sp)
        }
    }
}

@Composable
private fun Comparison(prices: Map<Offer, Price>, selected: Offer) {
    val yearly = prices[Offer.YEARLY] ?: return
    val text = if (selected == Offer.LIFETIME) {
        val lifetime = prices[Offer.LIFETIME] ?: return
        stringResource(R.string.ios_paywall_compare_lifetime_vs_yearly, lifetime.formatted, yearly.formatted)
    } else {
        val weekly = prices[Offer.WEEKLY] ?: return
        if (yearlySavingsPercent(weekly, yearly) == null) return
        stringResource(R.string.ios_paywall_compare_weekly_vs_yearly, yearly.formatted, yearOfWeekly(weekly))
    }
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
