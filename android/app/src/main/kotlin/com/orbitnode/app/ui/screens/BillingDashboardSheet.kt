package com.orbitnode.app.ui.screens

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.BarChart
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.CloudDownload
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.AzureBillingSummary
import com.orbitnode.app.models.AzureCloudEnvironment
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudNodeSyncPreview
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.CurrencyFormatting
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.ui.components.ProviderIcon
import com.orbitnode.app.ui.components.ToastBannerHost
import com.orbitnode.app.ui.theme.OrbitActionButton
import com.orbitnode.app.ui.theme.OrbitHeading
import com.orbitnode.app.ui.theme.OrbitPanel
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.OrbitViewModel
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max

@Composable
fun BillingDashboardScreen(
    orbitViewModel: OrbitViewModel,
    billingViewModel: CloudBillingViewModel,
    languageManager: LanguageManager,
    onOpenCredentials: (CloudProvider) -> Unit,
    onOpenGuide: (CloudProvider) -> Unit,
    onDismiss: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    var expandedUnconfigured by remember { mutableStateOf<CloudProvider?>(null) }
    var doHistoryExpanded by remember { mutableStateOf(false) }
    var vultrHistoryExpanded by remember { mutableStateOf(false) }
    var pendingSyncPreview by remember { mutableStateOf<CloudNodeSyncPreview?>(null) }

    val providers = CloudProvider.integratedProviders
    val configuredProviders = providers.filter { billingViewModel.isConfigured(it) }
    val unconfiguredProviders = providers.filterNot { billingViewModel.isConfigured(it) }

    val timeFmt = remember { DateTimeFormatter.ofPattern("HH:mm:ss").withZone(ZoneId.systemDefault()) }
    val dateFmt = remember { DateTimeFormatter.ofPattern("yyyy-MM-dd").withZone(ZoneId.systemDefault()) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            // Top Bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                TextButton(onClick = {
                    HapticService.light(view)
                    onOpenGuide(CloudProvider.AWS)
                }) {
                    Icon(Icons.AutoMirrored.Rounded.MenuBook, null, tint = OrbitStyle.accent, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(4.dp))
                    Text(L10n.tr("billing.api_guide_btn"), color = OrbitStyle.accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                }

                Text(
                    text = L10n.tr("billing.title"),
                    color = Color.White,
                    fontSize = 16.sp,
                    fontWeight = FontWeight.Bold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f),
                    textAlign = TextAlign.Center
                )

                IconButton(onClick = {
                    HapticService.light(view)
                    onOpenCredentials(CloudProvider.AWS)
                }) {
                    Icon(Icons.Rounded.Key, contentDescription = L10n.tr("billing.manage_keys_a11y"), tint = OrbitStyle.accent)
                }

                TextButton(onClick = onDismiss) {
                    Text(L10n.tr("common.done"), color = OrbitStyle.accent, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
            }
            HorizontalDivider(color = OrbitStyle.line)

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 14.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                // Hero Spending Overview Card
                SpendingOverviewHero(
                    orbitViewModel = orbitViewModel,
                    billingViewModel = billingViewModel,
                    onRefreshAll = {
                        HapticService.impact(view)
                        scope.launch { billingViewModel.refreshAllFreeBilling() }
                    }
                )

                // Configured Provider Cards
                for (provider in configuredProviders) {
                    when (provider) {
                        CloudProvider.GCP -> GCPBillingCard(
                            billingViewModel = billingViewModel,
                            timeFmt = timeFmt,
                            onRefresh = { scope.launch { billingViewModel.refreshGCPBilling() } },
                            onSync = {
                                scope.launch {
                                    billingViewModel.fetchInstancesPreview(CloudProvider.GCP, orbitViewModel.servers)
                                        ?.let { pendingSyncPreview = it }
                                }
                            }
                        )
                        CloudProvider.DIGITAL_OCEAN -> DigitalOceanBillingCard(
                            billingViewModel = billingViewModel,
                            timeFmt = timeFmt,
                            dateFmt = dateFmt,
                            historyExpanded = doHistoryExpanded,
                            onToggleHistory = { doHistoryExpanded = !doHistoryExpanded },
                            onRefresh = { scope.launch { billingViewModel.refreshDigitalOceanBilling() } },
                            onSync = {
                                scope.launch {
                                    billingViewModel.fetchInstancesPreview(CloudProvider.DIGITAL_OCEAN, orbitViewModel.servers)
                                        ?.let { pendingSyncPreview = it }
                                }
                            }
                        )
                        CloudProvider.VULTR -> VultrBillingCard(
                            billingViewModel = billingViewModel,
                            timeFmt = timeFmt,
                            dateFmt = dateFmt,
                            historyExpanded = vultrHistoryExpanded,
                            onToggleHistory = { vultrHistoryExpanded = !vultrHistoryExpanded },
                            onRefresh = { scope.launch { billingViewModel.refreshVultrBilling() } },
                            onSync = {
                                scope.launch {
                                    billingViewModel.fetchInstancesPreview(CloudProvider.VULTR, orbitViewModel.servers)
                                        ?.let { pendingSyncPreview = it }
                                }
                            }
                        )
                        CloudProvider.AWS -> AWSBillingCard(
                            billingViewModel = billingViewModel,
                            timeFmt = timeFmt,
                            onManualQuery = {
                                HapticService.light(view)
                                scope.launch { billingViewModel.refreshAWSBilling() }
                            },
                            onSync = {
                                scope.launch {
                                    billingViewModel.fetchInstancesPreview(CloudProvider.AWS, orbitViewModel.servers)
                                        ?.let { pendingSyncPreview = it }
                                }
                            }
                        )
                        CloudProvider.ALIYUN -> AliyunBillingCard(
                            billingViewModel = billingViewModel,
                            timeFmt = timeFmt,
                            onRefresh = { scope.launch { billingViewModel.refreshAliyunBilling() } },
                            onSync = {
                                scope.launch {
                                    billingViewModel.fetchInstancesPreview(CloudProvider.ALIYUN, orbitViewModel.servers)
                                        ?.let { pendingSyncPreview = it }
                                }
                            }
                        )
                        CloudProvider.AZURE -> AzureBillingCard(
                            billingViewModel = billingViewModel,
                            timeFmt = timeFmt,
                            onRefresh = { scope.launch { billingViewModel.refreshAllAzureBilling() } },
                            onSync = {
                                scope.launch {
                                    billingViewModel.fetchInstancesPreview(CloudProvider.AZURE, orbitViewModel.servers)
                                        ?.let { pendingSyncPreview = it }
                                }
                            }
                        )
                        CloudProvider.OTHER -> Unit
                    }
                }

                // Unconfigured Providers Section
                if (unconfiguredProviders.isNotEmpty()) {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        OrbitHeading(title = L10n.tr("billing.connect"), icon = Icons.Rounded.Cloud)
                        OrbitPanel(padding = 0.dp) {
                            unconfiguredProviders.forEachIndexed { idx, provider ->
                                val expanded = expandedUnconfigured == provider
                                if (idx > 0) {
                                    HorizontalDivider(modifier = Modifier.padding(horizontal = 16.dp), color = OrbitStyle.line)
                                }
                                Column(modifier = Modifier.padding(horizontal = 16.dp)) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .heightIn(min = 66.dp)
                                            .clickable {
                                                HapticService.selection(view)
                                                expandedUnconfigured = if (expanded) null else provider
                                            },
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                                    ) {
                                        ProviderIcon(provider = provider, size = 38.dp)
                                        Text(
                                            text = provider.displayName,
                                            color = Color.White,
                                            fontSize = 15.sp,
                                            fontWeight = FontWeight.Medium,
                                            modifier = Modifier.weight(1f)
                                        )
                                        Icon(
                                            imageVector = if (expanded) Icons.Rounded.ExpandLess else Icons.Rounded.ChevronRight,
                                            contentDescription = null,
                                            tint = OrbitStyle.muted
                                        )
                                    }
                                    if (expanded) {
                                        Text(
                                            text = unconfiguredHint(provider),
                                            color = OrbitStyle.muted,
                                            fontSize = 13.sp,
                                            lineHeight = 19.sp
                                        )
                                        Spacer(Modifier.height(12.dp))
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                                            modifier = Modifier.padding(bottom = 16.dp)
                                        ) {
                                            OrbitActionButton(
                                                onClick = {
                                                    HapticService.light(view)
                                                    onOpenCredentials(provider)
                                                },
                                                compact = true
                                            ) {
                                                Text(L10n.tr("billing.connect_action"), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                                            }
                                            TextButton(onClick = {
                                                HapticService.light(view)
                                                onOpenGuide(provider)
                                            }) {
                                                Text(L10n.tr("billing.view_guide"), color = OrbitStyle.accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                Spacer(Modifier.height(24.dp))
            }
        }

        ToastBannerHost(
            item = orbitViewModel.toastItem,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 56.dp, start = 18.dp, end = 18.dp)
        )
    }

    val sync = pendingSyncPreview
    if (sync != null) {
        val sep = if (L10n.isEnglish) ", " else "、"
        val names = sync.importedNodes.take(4).joinToString(sep) { it.name }
        val suffix = if (sync.importedNodes.size > 4) L10n.tr("billing.sync_confirm_more") else ""
        AlertDialog(
            onDismissRequest = { pendingSyncPreview = null },
            containerColor = OrbitStyle.panel,
            titleContentColor = Color.White,
            textContentColor = OrbitStyle.muted,
            title = { Text(L10n.tr("billing.sync_confirm_title", sync.importedNodes.size, sync.provider.displayName)) },
            text = {
                Text(
                    L10n.tr(
                        "billing.sync_confirm_msg",
                        sync.newlyAddedCount,
                        sync.matchedExistingCount,
                        names,
                        suffix
                    )
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    orbitViewModel.mergeSyncedServers(sync.importedNodes, sync.provider)
                    pendingSyncPreview = null
                }) {
                    Text(L10n.tr("billing.sync_confirm_action"), color = OrbitStyle.accent, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { pendingSyncPreview = null }) {
                    Text(L10n.tr("common.cancel"), color = OrbitStyle.muted)
                }
            }
        )
    }
}

private fun unconfiguredHint(provider: CloudProvider): String = when (provider) {
    CloudProvider.AWS -> L10n.tr("billing.aws_unconfigured")
    CloudProvider.GCP -> L10n.tr("billing.gcp_unconfigured")
    CloudProvider.AZURE -> L10n.tr("billing.azure_unconfigured")
    CloudProvider.ALIYUN -> L10n.tr("billing.aliyun_unconfigured")
    CloudProvider.DIGITAL_OCEAN -> L10n.tr("billing.do_unconfigured")
    CloudProvider.VULTR -> L10n.tr("billing.vultr_unconfigured")
    CloudProvider.OTHER -> ""
}

@Composable
private fun SpendingOverviewHero(
    orbitViewModel: OrbitViewModel,
    billingViewModel: CloudBillingViewModel,
    onRefreshAll: () -> Unit
) {
    val totals = billingViewModel.combinedMonthTotalsByCurrency
    val estimates = orbitViewModel.estimatedLocalMonthlySpendByCurrency
    val shape = RoundedCornerShape(24.dp)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(
                Brush.linearGradient(
                    colors = listOf(Color(0xFF0F4545), OrbitStyle.panel),
                    start = Offset(900f, 0f),
                    end = Offset(0f, 700f)
                )
            )
            .border(1.dp, OrbitStyle.line, shape)
    ) {
        // Decorative orbital ellipses in top-right corner
        Canvas(
            modifier = Modifier
                .align(Alignment.TopEnd)
                .size(120.dp)
        ) {
            val center = Offset(size.width * 0.85f, size.height * 0.15f)
            rotate(degrees = -38f, pivot = center) {
                for (i in 0 until 5) {
                    val w = (105 + i * 22).dp.toPx()
                    val h = (57 + i * 14).dp.toPx()
                    drawOval(
                        color = OrbitStyle.accent.copy(alpha = (0.45f - i * 0.072f).coerceAtLeast(0.05f)),
                        topLeft = Offset(center.x - w / 2f, center.y - h / 2f),
                        size = Size(w, h),
                        style = Stroke(width = 1.dp.toPx())
                    )
                }
            }
            drawCircle(
                color = OrbitStyle.accent,
                radius = 4.dp.toPx(),
                center = Offset(center.x - 51.dp.toPx(), center.y + 36.dp.toPx())
            )
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(L10n.tr("billing.hero_title"), color = Color.White.copy(alpha = 0.80f), fontSize = 14.sp, fontWeight = FontWeight.Medium)
                if (totals.isEmpty()) {
                    Text(
                        text = L10n.tr(if (billingViewModel.hasAnyConfiguredProvider) "billing.hero_ready_hint" else "billing.hero_empty_hint"),
                        color = Color.White,
                        fontSize = 20.sp,
                        fontWeight = FontWeight.Bold
                    )
                } else {
                    for ((currency, total) in totals) {
                        Text(
                            text = CurrencyFormatting.format(total, currency),
                            color = Color.White,
                            fontSize = 30.sp,
                            fontWeight = FontWeight.Bold,
                            fontFamily = FontFamily.Monospace
                        )
                    }
                }
            }

            if (billingViewModel.hasAnyFreeRefreshBillingProvider) {
                OrbitActionButton(
                    onClick = onRefreshAll,
                    compact = true,
                    enabled = !billingViewModel.isRefreshingAny
                ) {
                    if (billingViewModel.isRefreshingAny) {
                        CircularProgressIndicator(modifier = Modifier.size(14.dp), strokeWidth = 2.dp, color = OrbitStyle.ink)
                    } else {
                        Icon(Icons.Rounded.Refresh, null, modifier = Modifier.size(16.dp))
                    }
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = L10n.tr(if (billingViewModel.isRefreshingAny) "billing.syncing" else "billing.refresh_btn"),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }

            HorizontalDivider(color = OrbitStyle.line)

            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(L10n.tr("billing.local_estimate_title"), color = Color.White.copy(alpha = 0.78f), fontSize = 13.sp, fontWeight = FontWeight.Medium)
                    Spacer(Modifier.weight(1f))
                    Text(
                        text = L10n.tr("common.count_nodes", orbitViewModel.totalCount),
                        color = Color.White.copy(alpha = 0.75f),
                        fontSize = 13.sp,
                        fontFamily = FontFamily.Monospace
                    )
                }
                if (estimates.isEmpty()) {
                    Text(
                        text = L10n.tr(if (orbitViewModel.servers.isEmpty()) "drawer.empty_all" else "billing.local_estimate_empty"),
                        color = OrbitStyle.muted,
                        fontSize = 13.sp
                    )
                } else {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(16.dp)
                    ) {
                        for ((currency, amount) in estimates) {
                            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(currency.rawValue, color = OrbitStyle.muted, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    text = String.format(Locale.US, "%s%.2f%s", currency.symbol, amount, BillingCycle.MONTHLY.unitSuffix),
                                    color = Color.White,
                                    fontSize = 19.sp,
                                    fontWeight = FontWeight.Bold,
                                    fontFamily = FontFamily.Monospace
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ProviderCardShell(
    provider: CloudProvider,
    isLoading: Boolean,
    canRefresh: Boolean,
    onRefresh: () -> Unit,
    content: @Composable ColumnScope.() -> Unit
) {
    OrbitPanel {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            ProviderIcon(provider = provider, size = 38.dp)
            Text(
                text = provider.displayName,
                color = Color.White,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f)
            )
            if (canRefresh) {
                IconButton(onClick = onRefresh, enabled = !isLoading) {
                    if (isLoading) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp, color = provider.tintColor)
                    } else {
                        Icon(Icons.Rounded.Refresh, contentDescription = L10n.tr("common.refresh"), tint = OrbitStyle.accent)
                    }
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Column(verticalArrangement = Arrangement.spacedBy(12.dp), content = content)
    }
}

@Composable
private fun BillingStatTile(
    label: String,
    value: String,
    accent: Color,
    modifier: Modifier = Modifier
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(13.dp))
            .background(OrbitStyle.ink.copy(alpha = 0.55f))
            .border(1.dp, OrbitStyle.line, RoundedCornerShape(13.dp))
            .padding(11.dp),
        verticalArrangement = Arrangement.spacedBy(4.dp)
    ) {
        Text(label, color = OrbitStyle.muted, fontSize = 11.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
        Text(value, color = accent, fontSize = 15.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace, maxLines = 1)
    }
}

@Composable
private fun BreakdownRow(
    title: String,
    subtitle: String?,
    primaryValue: String,
    secondaryValue: String?,
    ratio: Double,
    tint: Color
) {
    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Column(modifier = Modifier.weight(1f)) {
                Text(title, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                if (!subtitle.isNullOrEmpty()) {
                    Text(subtitle, color = Color.White.copy(alpha = 0.5f), fontSize = 11.sp, fontFamily = FontFamily.Monospace)
                }
            }
            Column(horizontalAlignment = Alignment.End) {
                Text(primaryValue, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.Bold, fontFamily = FontFamily.Monospace)
                if (!secondaryValue.isNullOrEmpty()) {
                    Text(secondaryValue, color = OrbitStyle.accent, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
                }
            }
        }
        val clamped = ratio.toFloat().coerceIn(0.04f, 1.0f)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(4.dp)
                .clip(CircleShape)
                .background(Color.White.copy(alpha = 0.08f))
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(clamped)
                    .height(4.dp)
                    .clip(CircleShape)
                    .background(tint.copy(alpha = 0.85f))
            )
        }
    }
}

@Composable
private fun ErrorBannerBox(message: String) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(OrbitStyle.critical.copy(alpha = 0.12f))
            .padding(10.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.Top
    ) {
        Icon(Icons.Rounded.Warning, null, tint = OrbitStyle.critical, modifier = Modifier.size(15.dp))
        Text(message, color = Color(0xFFFA8C8C), fontSize = 12.sp, lineHeight = 17.sp)
    }
}

@Composable
private fun SyncProviderButton(
    provider: CloudProvider,
    title: String,
    billingViewModel: CloudBillingViewModel,
    onClick: () -> Unit
) {
    val isThisSyncing = billingViewModel.syncingProvider == provider
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        OrbitActionButton(
            onClick = onClick,
            primary = false,
            enabled = billingViewModel.syncingProvider == null
        ) {
            if (isThisSyncing) {
                CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.accent)
            } else {
                Icon(Icons.Rounded.CloudDownload, null, modifier = Modifier.size(17.dp))
            }
            Spacer(Modifier.width(8.dp))
            Text(
                text = if (isThisSyncing) L10n.tr("billing.syncing_provider", provider.displayName) else title,
                fontSize = 13.sp,
                fontWeight = FontWeight.Bold
            )
        }
        billingViewModel.syncErrorByProvider[provider]?.let { ErrorBannerBox(it) }
    }
}

@Composable
private fun GCPBillingCard(
    billingViewModel: CloudBillingViewModel,
    timeFmt: DateTimeFormatter,
    onRefresh: () -> Unit,
    onSync: () -> Unit
) {
    ProviderCardShell(
        provider = CloudProvider.GCP,
        isLoading = billingViewModel.isLoadingGCP,
        canRefresh = billingViewModel.isGCPBillingConfigured,
        onRefresh = onRefresh
    ) {
        billingViewModel.gcpErrorMessage?.let { ErrorBannerBox(it) }
        if (billingViewModel.isGCPBillingConfigured) {
            val summary = billingViewModel.gcpSummary
            if (summary != null) {
                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    BillingStatTile(L10n.tr("billing.gcp_net_payable"), CurrencyFormatting.format(summary.netCost, summary.currency), CloudProvider.GCP.tintColor, Modifier.weight(1f))
                    BillingStatTile(L10n.tr("billing.gcp_gross"), CurrencyFormatting.format(summary.grossCost, summary.currency), Color.White, Modifier.weight(1f))
                    BillingStatTile(L10n.tr("billing.gcp_credits"), CurrencyFormatting.format(summary.creditsTotal, summary.currency), OrbitStyle.accent, Modifier.weight(1f))
                }
                if (summary.items.isNotEmpty()) {
                    val maxBasis = max(summary.items.maxOf { max(it.grossCost, abs(it.netCost)) }, 0.01)
                    Text(L10n.tr("billing.gcp_breakdown"), color = OrbitStyle.muted, fontSize = 11.sp, fontWeight = FontWeight.Bold)
                    summary.items.take(10).forEach { item ->
                        BreakdownRow(
                            title = item.serviceName,
                            subtitle = item.region,
                            primaryValue = CurrencyFormatting.format(item.netCost, item.currency),
                            secondaryValue = if (abs(item.credits) > 0.0001) L10n.tr("billing.gcp_original_price", CurrencyFormatting.format(item.grossCost, item.currency)) else null,
                            ratio = max(item.grossCost, abs(item.netCost)) / maxBasis,
                            tint = CloudProvider.GCP.tintColor
                        )
                    }
                }
                Text(
                    text = L10n.tr("billing.gcp_updated", summary.projectId, timeFmt.format(Instant.ofEpochMilli(summary.fetchedAtMillis))),
                    color = OrbitStyle.muted,
                    fontSize = 11.sp,
                    fontFamily = FontFamily.Monospace
                )
            } else if (billingViewModel.gcpErrorMessage == null) {
                Text(L10n.tr("billing.gcp_tap_refresh"), color = OrbitStyle.muted, fontSize = 12.sp)
            }
        } else {
            Text(L10n.tr("billing.gcp_vm_only_hint"), color = OrbitStyle.muted, fontSize = 12.sp)
        }
        HorizontalDivider(color = OrbitStyle.line)
        SyncProviderButton(CloudProvider.GCP, L10n.tr("billing.gcp_sync_btn"), billingViewModel, onSync)
    }
}

@Composable
private fun DigitalOceanBillingCard(
    billingViewModel: CloudBillingViewModel,
    timeFmt: DateTimeFormatter,
    dateFmt: DateTimeFormatter,
    historyExpanded: Boolean,
    onToggleHistory: () -> Unit,
    onRefresh: () -> Unit,
    onSync: () -> Unit
) {
    ProviderCardShell(
        provider = CloudProvider.DIGITAL_OCEAN,
        isLoading = billingViewModel.isLoadingDO,
        canRefresh = billingViewModel.isDigitalOceanConfigured,
        onRefresh = onRefresh
    ) {
        billingViewModel.doErrorMessage?.let { ErrorBannerBox(it) }
        val summary = billingViewModel.doSummary
        if (summary != null) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                BillingStatTile(L10n.tr("billing.do_mtd_usage"), CurrencyFormatting.format(summary.monthToDateUsage, "USD"), CloudProvider.DIGITAL_OCEAN.tintColor, Modifier.weight(1f))
                BillingStatTile(
                    label = if (summary.accountBalance < 0) L10n.tr("billing.do_credit_balance") else L10n.tr("billing.do_due_balance"),
                    value = CurrencyFormatting.format(abs(summary.accountBalance), "USD"),
                    accent = if (summary.accountBalance < 0) OrbitStyle.accent else Color.White,
                    modifier = Modifier.weight(1f)
                )
            }
            if (summary.recentHistory.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth().clickable(onClick = onToggleHistory),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(L10n.tr("billing.recent_history", summary.recentHistory.size), color = Color.White.copy(alpha = 0.78f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Icon(if (historyExpanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = OrbitStyle.muted)
                }
                if (historyExpanded) {
                    summary.recentHistory.take(6).forEach { h ->
                        HistoryRow(h.description, h.dateMillis?.let { dateFmt.format(Instant.ofEpochMilli(it)) }, h.amount, "USD")
                    }
                }
            }
            Text(L10n.tr("billing.updated_at", timeFmt.format(Instant.ofEpochMilli(summary.fetchedAtMillis))), color = OrbitStyle.muted, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        } else if (billingViewModel.doErrorMessage == null) {
            Text(L10n.tr("billing.do_tap_refresh"), color = OrbitStyle.muted, fontSize = 12.sp)
        }
        HorizontalDivider(color = OrbitStyle.line)
        SyncProviderButton(CloudProvider.DIGITAL_OCEAN, L10n.tr("billing.do_sync_btn"), billingViewModel, onSync)
    }
}

@Composable
private fun VultrBillingCard(
    billingViewModel: CloudBillingViewModel,
    timeFmt: DateTimeFormatter,
    dateFmt: DateTimeFormatter,
    historyExpanded: Boolean,
    onToggleHistory: () -> Unit,
    onRefresh: () -> Unit,
    onSync: () -> Unit
) {
    ProviderCardShell(
        provider = CloudProvider.VULTR,
        isLoading = billingViewModel.isLoadingVultr,
        canRefresh = billingViewModel.isVultrConfigured,
        onRefresh = onRefresh
    ) {
        billingViewModel.vultrErrorMessage?.let { ErrorBannerBox(it) }
        val summary = billingViewModel.vultrSummary
        if (summary != null) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                BillingStatTile(L10n.tr("billing.vultr_pending"), CurrencyFormatting.format(summary.pendingCharges, "USD"), CloudProvider.VULTR.tintColor, Modifier.weight(1f))
                BillingStatTile(
                    label = if (summary.balance < 0) L10n.tr("billing.do_credit_balance") else L10n.tr("billing.vultr_balance"),
                    value = CurrencyFormatting.format(abs(summary.balance), "USD"),
                    accent = if (summary.balance < 0) OrbitStyle.accent else Color.White,
                    modifier = Modifier.weight(1f)
                )
            }
            if (summary.recentHistory.isNotEmpty()) {
                Row(
                    modifier = Modifier.fillMaxWidth().clickable(onClick = onToggleHistory),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(L10n.tr("billing.recent_history", summary.recentHistory.size), color = Color.White.copy(alpha = 0.78f), fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Icon(if (historyExpanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null, tint = OrbitStyle.muted)
                }
                if (historyExpanded) {
                    summary.recentHistory.take(6).forEach { h ->
                        HistoryRow(h.description, h.dateMillis?.let { dateFmt.format(Instant.ofEpochMilli(it)) }, h.amount, "USD")
                    }
                }
            }
            Text(L10n.tr("billing.updated_at", timeFmt.format(Instant.ofEpochMilli(summary.fetchedAtMillis))), color = OrbitStyle.muted, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        } else if (billingViewModel.vultrErrorMessage == null) {
            Text(L10n.tr("billing.vultr_tap_refresh"), color = OrbitStyle.muted, fontSize = 12.sp)
        }
        HorizontalDivider(color = OrbitStyle.line)
        SyncProviderButton(CloudProvider.VULTR, L10n.tr("billing.vultr_sync_btn"), billingViewModel, onSync)
    }
}

@Composable
private fun AWSBillingCard(
    billingViewModel: CloudBillingViewModel,
    timeFmt: DateTimeFormatter,
    onManualQuery: () -> Unit,
    onSync: () -> Unit
) {
    ProviderCardShell(
        provider = CloudProvider.AWS,
        isLoading = billingViewModel.isLoadingAWS,
        canRefresh = false,
        onRefresh = {}
    ) {
        billingViewModel.awsErrorMessage?.let { ErrorBannerBox(it) }
        val summary = billingViewModel.awsSummary
        if (summary != null) {
            BillingStatTile(
                label = L10n.tr("billing.aws_period_label", summary.periodStart, summary.periodEnd),
                value = CurrencyFormatting.format(summary.totalCost, summary.currency),
                accent = CloudProvider.AWS.tintColor,
                modifier = Modifier.fillMaxWidth()
            )
            if (summary.items.isNotEmpty()) {
                val maxVal = max(summary.items.maxOf { it.amount }, 0.01)
                Text(L10n.tr("billing.aws_breakdown"), color = OrbitStyle.muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                summary.items.take(8).forEach { item ->
                    BreakdownRow(item.serviceName, null, CurrencyFormatting.format(item.amount, item.currency), null, item.amount / maxVal, CloudProvider.AWS.tintColor)
                }
            }
            Text(L10n.tr("billing.updated_at", timeFmt.format(Instant.ofEpochMilli(summary.fetchedAtMillis))), color = OrbitStyle.muted, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        }

        Row(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 44.dp)
                .clip(RoundedCornerShape(12.dp))
                .background(OrbitStyle.warning.copy(alpha = 0.14f))
                .clickable(enabled = !billingViewModel.isLoadingAWS, onClick = onManualQuery)
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp)
        ) {
            if (billingViewModel.isLoadingAWS) {
                CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.warning)
            } else {
                Icon(Icons.Rounded.BarChart, null, tint = OrbitStyle.warning, modifier = Modifier.size(17.dp))
            }
            Text(
                text = L10n.tr(if (billingViewModel.isLoadingAWS) "billing.aws_querying" else "billing.aws_manual_query"),
                color = OrbitStyle.warning,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold
            )
        }

        HorizontalDivider(color = OrbitStyle.line)
        SyncProviderButton(CloudProvider.AWS, L10n.tr("billing.aws_sync_btn"), billingViewModel, onSync)
    }
}

@Composable
private fun AliyunBillingCard(
    billingViewModel: CloudBillingViewModel,
    timeFmt: DateTimeFormatter,
    onRefresh: () -> Unit,
    onSync: () -> Unit
) {
    ProviderCardShell(
        provider = CloudProvider.ALIYUN,
        isLoading = billingViewModel.isLoadingAliyun,
        canRefresh = billingViewModel.isAliyunConfigured,
        onRefresh = onRefresh
    ) {
        billingViewModel.aliyunErrorMessage?.let { ErrorBannerBox(it) }
        val summary = billingViewModel.aliyunSummary
        if (summary != null) {
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                BillingStatTile(L10n.tr("billing.aliyun_payable"), CurrencyFormatting.format(summary.monthTotalPretax, summary.currency), CloudProvider.ALIYUN.tintColor, Modifier.weight(1f))
                BillingStatTile(L10n.tr("billing.aliyun_available"), CurrencyFormatting.format(summary.availableBalance, summary.currency), OrbitStyle.accent, Modifier.weight(1f))
                BillingStatTile(L10n.tr("billing.aliyun_discount"), CurrencyFormatting.format(summary.monthTotalDiscount, summary.currency), Color.White, Modifier.weight(1f))
            }
            if (summary.items.isNotEmpty()) {
                val maxVal = max(summary.items.maxOf { it.pretaxAmount }, 0.01)
                Text(L10n.tr("billing.aliyun_breakdown", summary.billingCycle), color = OrbitStyle.muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                summary.items.take(8).forEach { item ->
                    BreakdownRow(
                        title = item.productName,
                        subtitle = null,
                        primaryValue = CurrencyFormatting.format(item.pretaxAmount, item.currency),
                        secondaryValue = if (item.discountAmount > 0.001) L10n.tr("billing.aliyun_discount_prefix", CurrencyFormatting.format(item.discountAmount, item.currency)) else null,
                        ratio = item.pretaxAmount / maxVal,
                        tint = CloudProvider.ALIYUN.tintColor
                    )
                }
            }
            Text(L10n.tr("billing.updated_at", timeFmt.format(Instant.ofEpochMilli(summary.fetchedAtMillis))), color = OrbitStyle.muted, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        } else if (billingViewModel.aliyunErrorMessage == null) {
            Text(L10n.tr("billing.aliyun_tap_refresh"), color = OrbitStyle.muted, fontSize = 12.sp)
        }
        HorizontalDivider(color = OrbitStyle.line)
        SyncProviderButton(CloudProvider.ALIYUN, L10n.tr("billing.aliyun_sync_btn"), billingViewModel, onSync)
    }
}

@Composable
private fun AzureBillingCard(
    billingViewModel: CloudBillingViewModel,
    timeFmt: DateTimeFormatter,
    onRefresh: () -> Unit,
    onSync: () -> Unit
) {
    ProviderCardShell(
        provider = CloudProvider.AZURE,
        isLoading = billingViewModel.isLoadingAzure,
        canRefresh = billingViewModel.isAzureConfigured,
        onRefresh = onRefresh
    ) {
        if (billingViewModel.isAzureGlobalConfigured) {
            AzureEnvBlock(
                environment = AzureCloudEnvironment.GLOBAL,
                summary = billingViewModel.azureGlobalSummary,
                error = billingViewModel.azureGlobalErrorMessage,
                timeFmt = timeFmt
            )
        }
        if (billingViewModel.isAzureGlobalConfigured && billingViewModel.isAzureChinaConfigured) {
            HorizontalDivider(color = OrbitStyle.line)
        }
        if (billingViewModel.isAzureChinaConfigured) {
            AzureEnvBlock(
                environment = AzureCloudEnvironment.CHINA,
                summary = billingViewModel.azureChinaSummary,
                error = billingViewModel.azureChinaErrorMessage,
                timeFmt = timeFmt
            )
        }
        HorizontalDivider(color = OrbitStyle.line)
        SyncProviderButton(CloudProvider.AZURE, L10n.tr("billing.azure_sync_btn"), billingViewModel, onSync)
    }
}

@Composable
private fun AzureEnvBlock(
    environment: AzureCloudEnvironment,
    summary: AzureBillingSummary?,
    error: String?,
    timeFmt: DateTimeFormatter
) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Box(
                modifier = Modifier
                    .clip(CircleShape)
                    .background(CloudProvider.AZURE.tintColor.copy(alpha = 0.14f))
                    .padding(horizontal = 8.dp, vertical = 3.dp)
            ) {
                Text(environment.displayName, color = CloudProvider.AZURE.tintColor, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            }
            Spacer(Modifier.weight(1f))
            Text(environment.portalHost, color = OrbitStyle.muted, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        }
        error?.let { ErrorBannerBox(it) }
        if (summary != null) {
            BillingStatTile(
                label = L10n.tr("billing.azure_mtd_label", summary.subscriptionCount),
                value = CurrencyFormatting.format(summary.totalCost, summary.currency),
                accent = CloudProvider.AZURE.tintColor,
                modifier = Modifier.fillMaxWidth()
            )
            if (summary.items.isNotEmpty()) {
                val maxVal = max(summary.items.maxOf { it.amount }, 0.01)
                Text(L10n.tr("billing.azure_breakdown"), color = OrbitStyle.muted, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                summary.items.take(8).forEach { item ->
                    BreakdownRow(item.serviceName, null, CurrencyFormatting.format(item.amount, item.currency), null, item.amount / maxVal, CloudProvider.AZURE.tintColor)
                }
            }
            Text(L10n.tr("billing.updated_at", timeFmt.format(Instant.ofEpochMilli(summary.fetchedAtMillis))), color = OrbitStyle.muted, fontSize = 11.sp, fontFamily = FontFamily.Monospace)
        } else if (error == null) {
            Text(L10n.tr("billing.azure_tap_refresh"), color = OrbitStyle.muted, fontSize = 12.sp)
        }
    }
}

@Composable
private fun HistoryRow(description: String, dateStr: String?, amount: Double, currency: String) {
    Row(modifier = Modifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(modifier = Modifier.weight(1f)) {
            Text(description, color = Color.White.copy(alpha = 0.88f), fontSize = 12.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!dateStr.isNullOrEmpty()) {
                Text(dateStr, color = Color.White.copy(alpha = 0.45f), fontSize = 11.sp, fontFamily = FontFamily.Monospace)
            }
        }
        Text(
            text = CurrencyFormatting.format(amount, currency),
            color = if (amount < 0) OrbitStyle.accent else Color.White,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            fontFamily = FontFamily.Monospace
        )
    }
}
