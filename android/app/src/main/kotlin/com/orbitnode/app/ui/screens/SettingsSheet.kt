package com.orbitnode.app.ui.screens

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Cloud
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.CreditCard
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Dns
import androidx.compose.material.icons.rounded.Download
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Layers
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Share
import androidx.compose.material.icons.rounded.SwapVert
import androidx.compose.material.icons.rounded.TravelExplore
import androidx.compose.material.icons.rounded.Upload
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.BuildConfig
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.AppLanguage
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.services.UserLocationMode
import com.orbitnode.app.services.UserLocationSource
import com.orbitnode.app.ui.components.ToastBannerHost
import com.orbitnode.app.ui.theme.OrbitActionButton
import com.orbitnode.app.ui.theme.OrbitHeading
import com.orbitnode.app.ui.theme.OrbitMark
import com.orbitnode.app.ui.theme.OrbitPanel
import com.orbitnode.app.ui.theme.OrbitSegmentedControl
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.ui.theme.OrbitTextField
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.ImportMode
import com.orbitnode.app.viewmodels.OrbitViewModel
import com.orbitnode.app.viewmodels.ToastIcon
import kotlinx.coroutines.launch

@Composable
fun SettingsScreen(
    viewModel: OrbitViewModel,
    billingViewModel: CloudBillingViewModel,
    languageManager: LanguageManager,
    onRequestGPSMode: (focusOnGlobe: Boolean) -> Unit,
    onOpenBilling: () -> Unit,
    onOpenCredentials: () -> Unit,
    onOpenGuide: () -> Unit,
    onDismiss: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    var showBackupSubpage by remember { mutableStateOf(false) }
    var confirmClearSamples by remember { mutableStateOf(false) }

    if (showBackupSubpage) {
        ServerBackupSubpage(
            viewModel = viewModel,
            languageManager = languageManager,
            onBack = { showBackupSubpage = false }
        )
        return
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            // Top bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Spacer(Modifier.width(64.dp))
                Text(
                    text = L10n.tr("settings.title"),
                    color = Color.White,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f),
                    textAlign = TextAlign.Center
                )
                TextButton(onClick = onDismiss) {
                    Text(L10n.tr("common.done"), color = OrbitStyle.accent, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
            }
            HorizontalDivider(color = OrbitStyle.line)

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp)
            ) {
                // 1. Language
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("language.section"), icon = Icons.Rounded.Public)
                    OrbitPanel {
                        OrbitSegmentedControl(
                            options = listOf(
                                AppLanguage.SYSTEM to L10n.tr("language.system"),
                                AppLanguage.ZH_HANS to "简体中文",
                                AppLanguage.ENGLISH to "English"
                            ),
                            selected = languageManager.language,
                            onSelect = { selected ->
                                HapticService.selection(view)
                                languageManager.setLanguage(selected)
                            }
                        )
                    }
                    Text(
                        text = L10n.tr("language.footer"),
                        color = OrbitStyle.muted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }

                // 2. User Location
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("location.section"), icon = Icons.Rounded.MyLocation)
                    OrbitPanel {
                        OrbitSegmentedControl(
                            options = listOf(
                                UserLocationMode.OFF to L10n.tr("location.mode.off"),
                                UserLocationMode.DEVICE_GPS to L10n.tr("location.mode.gps"),
                                UserLocationMode.LOCAL_IP to L10n.tr("location.mode.ip")
                            ),
                            selected = viewModel.userLocationMode,
                            onSelect = { mode ->
                                if (mode != viewModel.userLocationMode) {
                                    HapticService.selection(view)
                                    if (mode == UserLocationMode.DEVICE_GPS) {
                                        onRequestGPSMode(false)
                                    } else {
                                        viewModel.setUserLocationMode(mode)
                                    }
                                }
                            },
                            activeColor = OrbitStyle.beaconBlue
                        )

                        val snapshot = viewModel.userLocation
                        if (snapshot != null && viewModel.userLocationMode != UserLocationMode.OFF) {
                            Spacer(Modifier.height(12.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(
                                    imageVector = if (snapshot.source == UserLocationSource.DEVICE_GPS) Icons.Rounded.MyLocation else Icons.Rounded.Public,
                                    contentDescription = null,
                                    tint = OrbitStyle.beaconBlue,
                                    modifier = Modifier.size(16.dp)
                                )
                                Text(
                                    text = snapshot.localizedRegionName,
                                    color = Color.White,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    text = snapshot.source.badgeText,
                                    color = OrbitStyle.beaconBlue,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Medium
                                )
                            }
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = buildString {
                                    append(snapshot.formattedCoordinate)
                                    if (!snapshot.ipAddress.isNullOrEmpty()) {
                                        append(" · ")
                                        append(snapshot.ipAddress)
                                    }
                                },
                                color = OrbitStyle.muted,
                                fontSize = 12.sp,
                                fontFamily = FontFamily.Monospace
                            )
                        }

                        val locErr = viewModel.userLocationError
                        if (locErr != null && viewModel.userLocationMode != UserLocationMode.OFF) {
                            Spacer(Modifier.height(10.dp))
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalAlignment = Alignment.Top) {
                                Icon(Icons.Rounded.Warning, null, tint = OrbitStyle.warning, modifier = Modifier.size(16.dp))
                                Text(locErr, color = OrbitStyle.warning, fontSize = 12.sp, lineHeight = 17.sp)
                            }
                            if (viewModel.isUserLocationPermissionDenied) {
                                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                                    TextButton(onClick = { viewModel.setUserLocationMode(UserLocationMode.LOCAL_IP) }) {
                                        Text(L10n.tr("location.switch_to_ip"), color = OrbitStyle.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                    }
                                    TextButton(onClick = {
                                        val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                            data = Uri.fromParts("package", context.packageName, null)
                                            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                        }
                                        runCatching { context.startActivity(intent) }
                                    }) {
                                        Text(L10n.tr("location.open_settings"), color = OrbitStyle.muted, fontSize = 12.sp)
                                    }
                                }
                            }
                        }

                        if (viewModel.userLocationMode != UserLocationMode.OFF) {
                            HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 42.dp)
                                    .clickable(enabled = !viewModel.isLocatingUser) {
                                        HapticService.light(view)
                                        if (viewModel.userLocationMode == UserLocationMode.DEVICE_GPS) {
                                            onRequestGPSMode(false)
                                        } else {
                                            scope.launch { viewModel.refreshUserLocation(focusOnGlobe = false) }
                                        }
                                    },
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Rounded.Refresh, null, tint = OrbitStyle.accent, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(10.dp))
                                Text(
                                    text = L10n.tr(if (viewModel.isLocatingUser) "location.locating" else "location.refresh_btn"),
                                    color = OrbitStyle.accent,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier = Modifier.weight(1f)
                                )
                                if (viewModel.isLocatingUser) {
                                    CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = OrbitStyle.accent)
                                }
                            }
                        }
                    }
                    Text(
                        text = L10n.tr("location.footer"),
                        color = OrbitStyle.muted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }

                // 3. Cloud Billing & API
                val configuredSummary = billingViewModel.configuredProviderNames.let {
                    if (it.isEmpty()) L10n.tr("common.unconfigured") else it.joinToString(" · ")
                }
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("settings.section.cloud"), icon = Icons.Rounded.Cloud)
                    OrbitPanel(padding = 0.dp) {
                        SettingsNavRow(L10n.tr("settings.cloud_dashboard"), Icons.Rounded.CreditCard, null) {
                            HapticService.light(view)
                            onOpenBilling()
                        }
                        HorizontalDivider(modifier = Modifier.padding(start = 48.dp), color = OrbitStyle.line)
                        SettingsNavRow(L10n.tr("settings.cloud_credentials"), Icons.Rounded.Key, configuredSummary) {
                            HapticService.light(view)
                            onOpenCredentials()
                        }
                        HorizontalDivider(modifier = Modifier.padding(start = 48.dp), color = OrbitStyle.line)
                        SettingsNavRow(L10n.tr("settings.cloud_guide"), Icons.AutoMirrored.Rounded.MenuBook, null) {
                            HapticService.light(view)
                            onOpenGuide()
                        }
                    }
                    Text(
                        text = L10n.tr("settings.cloud_footer"),
                        color = OrbitStyle.muted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }

                // 4. Nodes management (JSON Backup + IP calibration)
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("settings.nodes"), icon = Icons.Rounded.Dns)
                    OrbitPanel(padding = 0.dp) {
                        SettingsNavRow(
                            title = L10n.tr("settings.backup"),
                            icon = Icons.Rounded.SwapVert,
                            detail = L10n.tr("common.count_nodes", viewModel.totalCount)
                        ) {
                            HapticService.light(view)
                            showBackupSubpage = true
                        }
                        HorizontalDivider(modifier = Modifier.padding(start = 48.dp), color = OrbitStyle.line)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 52.dp)
                                .clickable(enabled = !viewModel.isRelocatingAll && viewModel.servers.isNotEmpty()) {
                                    HapticService.light(view)
                                    scope.launch { viewModel.relocateAllServersByIP() }
                                }
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Icon(Icons.Rounded.TravelExplore, null, tint = OrbitStyle.accent, modifier = Modifier.size(20.dp))
                            Text(
                                text = L10n.tr(if (viewModel.isRelocatingAll) "settings.relocating_all" else "settings.relocate_all"),
                                color = if (viewModel.servers.isEmpty()) OrbitStyle.muted else Color.White,
                                fontSize = 14.sp,
                                modifier = Modifier.weight(1f)
                            )
                            if (viewModel.isRelocatingAll) {
                                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = OrbitStyle.accent)
                            }
                        }
                    }
                }

                // 5. Sample Data
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("settings.section.sample"), icon = Icons.Rounded.Layers)
                    OrbitPanel(padding = 0.dp) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 52.dp)
                                .clickable(enabled = viewModel.hasSampleServers) {
                                    confirmClearSamples = true
                                }
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Icon(
                                Icons.Rounded.Delete,
                                null,
                                tint = if (viewModel.hasSampleServers) OrbitStyle.critical else OrbitStyle.muted,
                                modifier = Modifier.size(20.dp)
                            )
                            Text(
                                text = L10n.tr("settings.clear_sample"),
                                color = if (viewModel.hasSampleServers) OrbitStyle.critical else OrbitStyle.muted,
                                fontSize = 14.sp,
                                modifier = Modifier.weight(1f)
                            )
                            Text(
                                text = if (viewModel.hasSampleServers) L10n.tr("common.count_nodes", viewModel.sampleServerCount)
                                else L10n.tr("settings.cleared"),
                                color = OrbitStyle.muted,
                                fontSize = 13.sp,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                        HorizontalDivider(modifier = Modifier.padding(start = 48.dp), color = OrbitStyle.line)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 52.dp)
                                .clickable {
                                    HapticService.light(view)
                                    viewModel.restoreSampleServers()
                                }
                                .padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Icon(Icons.Rounded.Public, null, tint = OrbitStyle.accent, modifier = Modifier.size(20.dp))
                            Text(L10n.tr("settings.restore_sample"), color = OrbitStyle.accent, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                }

                // 6. About
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("settings.section.about"), icon = Icons.Rounded.Info)
                    OrbitPanel {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            OrbitMark(size = 28.dp)
                            Text(L10n.tr("settings.version"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                            Text(
                                text = "${BuildConfig.VERSION_NAME} · Perigee",
                                color = OrbitStyle.muted,
                                fontSize = 14.sp,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                        HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)
                        AboutInfoRow(L10n.tr("settings.probe_method"), L10n.tr("settings.probe_method_value"))
                        HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)
                        AboutInfoRow(L10n.tr("settings.storage_method"), L10n.tr("settings.storage_method_value"))
                    }
                }

                Spacer(Modifier.height(24.dp))
            }
        }

        ToastBannerHost(
            item = viewModel.toastItem,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 56.dp, start = 18.dp, end = 18.dp)
        )
    }

    if (confirmClearSamples) {
        AlertDialog(
            onDismissRequest = { confirmClearSamples = false },
            containerColor = OrbitStyle.panel,
            titleContentColor = Color.White,
            textContentColor = OrbitStyle.muted,
            title = { Text(L10n.tr("settings.confirm_clear_sample_title")) },
            text = { Text(L10n.tr("settings.confirm_clear_sample_msg")) },
            confirmButton = {
                TextButton(onClick = {
                    confirmClearSamples = false
                    viewModel.clearSampleServers()
                }) {
                    Text(L10n.tr("common.clear"), color = OrbitStyle.critical)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmClearSamples = false }) {
                    Text(L10n.tr("common.cancel"), color = OrbitStyle.muted)
                }
            }
        )
    }
}

@Composable
private fun SettingsNavRow(
    title: String,
    icon: ImageVector,
    detail: String?,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Icon(icon, null, tint = OrbitStyle.accent, modifier = Modifier.size(20.dp))
        Text(title, color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
        if (!detail.isNullOrEmpty()) {
            Text(detail, color = OrbitStyle.muted, fontSize = 13.sp)
        }
        Icon(Icons.Rounded.ChevronRight, null, tint = OrbitStyle.muted, modifier = Modifier.size(18.dp))
    }
}

@Composable
private fun AboutInfoRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
        Text(value, color = OrbitStyle.muted, fontSize = 13.sp, textAlign = TextAlign.End)
    }
}

@Composable
private fun ServerBackupSubpage(
    viewModel: OrbitViewModel,
    languageManager: LanguageManager,
    onBack: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current

    var importText by remember { mutableStateOf("") }
    var importMode by remember { mutableStateOf(ImportMode.APPEND) }
    var importError by remember { mutableStateOf<String?>(null) }
    var pendingNodes by remember { mutableStateOf<List<ServerNode>>(emptyList()) }
    var showConfirmDialog by remember { mutableStateOf(false) }
    var previewExpanded by remember { mutableStateOf(false) }

    val exportedJson = viewModel.exportServersJSON()

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                IconButton(onClick = onBack) {
                    Icon(Icons.AutoMirrored.Rounded.ArrowBack, null, tint = OrbitStyle.accent)
                }
                Text(
                    text = L10n.tr("settings.backup"),
                    color = Color.White,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f),
                    textAlign = TextAlign.Center
                )
                Spacer(Modifier.width(48.dp))
            }
            HorizontalDivider(color = OrbitStyle.line)

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 16.dp),
                verticalArrangement = Arrangement.spacedBy(20.dp)
            ) {
                // Export section
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("settings.section.export"), icon = Icons.Rounded.Upload)
                    OrbitPanel {
                        Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.Dns, null, tint = OrbitStyle.accent, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(10.dp))
                            Text(L10n.tr("settings.saved_nodes"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                            Text(
                                text = L10n.tr("common.count_nodes", viewModel.totalCount),
                                color = OrbitStyle.muted,
                                fontSize = 14.sp,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                        HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 44.dp)
                                .clickable {
                                    copyTextToClipboard(context, "OrbitNode JSON", exportedJson)
                                    HapticService.success(view)
                                    viewModel.showToast(L10n.tr("toast.copied_json", viewModel.totalCount), ToastIcon.COPY, OrbitStyle.accent)
                                },
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Icon(Icons.Rounded.ContentCopy, null, tint = OrbitStyle.accent, modifier = Modifier.size(18.dp))
                            Text(L10n.tr("settings.copy_all_json"), color = OrbitStyle.accent, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                        }

                        HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp), color = OrbitStyle.line)

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 44.dp)
                                .clickable {
                                    val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                        type = "text/plain"
                                        putExtra(Intent.EXTRA_SUBJECT, L10n.tr("settings.share_subject"))
                                        putExtra(Intent.EXTRA_TEXT, exportedJson)
                                    }
                                    context.startActivity(Intent.createChooser(shareIntent, L10n.tr("settings.share_json")))
                                },
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Icon(Icons.Rounded.Share, null, tint = Color.White, modifier = Modifier.size(18.dp))
                            Text(L10n.tr("settings.share_json"), color = Color.White, fontSize = 14.sp)
                        }

                        HorizontalDivider(modifier = Modifier.padding(vertical = 8.dp), color = OrbitStyle.line)

                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .heightIn(min = 44.dp)
                                .clickable { previewExpanded = !previewExpanded },
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(L10n.tr("settings.preview_json"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                            Icon(
                                if (previewExpanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                                null,
                                tint = OrbitStyle.muted
                            )
                        }
                        if (previewExpanded) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(max = 220.dp)
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(OrbitStyle.ink.copy(alpha = 0.65f))
                                    .verticalScroll(rememberScrollState())
                                    .horizontalScroll(rememberScrollState())
                                    .padding(10.dp)
                            ) {
                                SelectionContainer {
                                    Text(
                                        text = exportedJson,
                                        color = Color.White.copy(alpha = 0.82f),
                                        fontSize = 11.sp,
                                        fontFamily = FontFamily.Monospace
                                    )
                                }
                            }
                        }
                    }
                    Text(
                        text = L10n.tr("settings.export_footer"),
                        color = OrbitStyle.muted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }

                // Import section
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("settings.section.import"), icon = Icons.Rounded.Download)
                    OrbitPanel {
                        OrbitSegmentedControl(
                            options = listOf(
                                ImportMode.APPEND to L10n.tr("settings.import_append"),
                                ImportMode.REPLACE to L10n.tr("settings.import_replace")
                            ),
                            selected = importMode,
                            onSelect = { importMode = it }
                        )
                        Spacer(Modifier.height(12.dp))

                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            OrbitActionButton(
                                onClick = {
                                    val clip = readTextFromClipboard(context)
                                    if (!clip.isNullOrEmpty()) {
                                        importText = clip
                                        importError = null
                                        HapticService.light(view)
                                        viewModel.showToast(L10n.tr("toast.pasted_clipboard"), ToastIcon.CLIPBOARD, OrbitStyle.accent)
                                    } else {
                                        HapticService.error(view)
                                        viewModel.showToast(L10n.tr("creds.toast.clipboard_empty"), ToastIcon.WARNING, OrbitStyle.warning)
                                    }
                                },
                                primary = false,
                                compact = true
                            ) {
                                Icon(Icons.Rounded.ContentPaste, null, modifier = Modifier.size(15.dp))
                                Spacer(Modifier.width(5.dp))
                                Text(L10n.tr("settings.paste_clipboard"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            }

                            OrbitActionButton(
                                onClick = {
                                    copyTextToClipboard(context, "OrbitNode AI Template", AI_TEMPLATE_JSON)
                                    HapticService.success(view)
                                    viewModel.showToast(L10n.tr("toast.copied_ai_template"), ToastIcon.SPARKLES, OrbitStyle.accent)
                                },
                                primary = false,
                                compact = true
                            ) {
                                Icon(Icons.Rounded.AutoAwesome, null, modifier = Modifier.size(15.dp))
                                Spacer(Modifier.width(5.dp))
                                Text(L10n.tr("settings.copy_ai_template"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            }

                            Spacer(Modifier.weight(1f))
                            if (importText.isNotEmpty()) {
                                TextButton(onClick = {
                                    importText = ""
                                    importError = null
                                }) {
                                    Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontSize = 12.sp)
                                }
                            }
                        }

                        Spacer(Modifier.height(10.dp))
                        OrbitTextField(
                            value = importText,
                            onValueChange = { importText = it },
                            placeholder = L10n.tr("settings.import_placeholder"),
                            monospace = true,
                            singleLine = false,
                            minLines = 6
                        )

                        importError?.let { err ->
                            Spacer(Modifier.height(8.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                Icon(Icons.Rounded.Warning, null, tint = OrbitStyle.critical, modifier = Modifier.size(15.dp))
                                Text(err, color = OrbitStyle.critical, fontSize = 12.sp)
                            }
                        }

                        Spacer(Modifier.height(12.dp))
                        OrbitActionButton(
                            onClick = {
                                viewModel.previewImportJSON(importText)
                                    .onSuccess { nodes ->
                                        importError = null
                                        pendingNodes = nodes
                                        HapticService.light(view)
                                        showConfirmDialog = true
                                    }
                                    .onFailure { err ->
                                        HapticService.error(view)
                                        importError = err.message
                                    }
                            },
                            enabled = importText.isNotEmpty()
                        ) {
                            Icon(Icons.Rounded.Download, null, modifier = Modifier.size(17.dp))
                            Spacer(Modifier.width(6.dp))
                            Text(L10n.tr("settings.validate_import"), fontSize = 14.sp, fontWeight = FontWeight.Bold)
                        }
                    }
                    Text(
                        text = L10n.tr("settings.import_footer"),
                        color = OrbitStyle.muted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }

                Spacer(Modifier.height(24.dp))
            }
        }

        ToastBannerHost(
            item = viewModel.toastItem,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 56.dp, start = 18.dp, end = 18.dp)
        )
    }

    if (showConfirmDialog) {
        val sep = if (L10n.isEnglish) ", " else "、"
        val previewNames = pendingNodes.take(4).joinToString(sep) { it.name }
        val suffix = if (pendingNodes.size > 4) L10n.tr("settings.confirm_import_more", pendingNodes.size) else ""
        val modeTip = if (importMode == ImportMode.REPLACE) {
            L10n.tr("settings.confirm_import_replace_tip")
        } else {
            L10n.tr("settings.confirm_import_append_tip")
        }
        AlertDialog(
            onDismissRequest = { showConfirmDialog = false },
            containerColor = OrbitStyle.panel,
            titleContentColor = Color.White,
            textContentColor = OrbitStyle.muted,
            title = { Text(L10n.tr("settings.confirm_import_title", pendingNodes.size)) },
            text = { Text(L10n.tr("settings.confirm_import_body", modeTip, previewNames, suffix)) },
            confirmButton = {
                TextButton(onClick = {
                    viewModel.applyImportedServers(pendingNodes, importMode)
                    importText = ""
                    importError = null
                    pendingNodes = emptyList()
                    showConfirmDialog = false
                }) {
                    Text(
                        text = L10n.tr(if (importMode == ImportMode.REPLACE) "settings.confirm_import_replace" else "settings.confirm_import_append"),
                        color = OrbitStyle.accent,
                        fontWeight = FontWeight.Bold
                    )
                }
            },
            dismissButton = {
                TextButton(onClick = { showConfirmDialog = false }) {
                    Text(L10n.tr("common.cancel"), color = OrbitStyle.muted)
                }
            }
        )
    }
}

private val AI_TEMPLATE_JSON = """
[
  {
    "name": "Tokyo Edge",
    "provider": "Vultr",
    "regionName": "Tokyo, Japan",
    "latitude": 35.6762,
    "longitude": 139.6503,
    "ipAddress": "203.0.113.10",
    "port": 22,
    "cpuCores": 2,
    "memoryGB": 2,
    "diskGB": 55,
    "monthlyTrafficGB": 2000,
    "price": 6,
    "currency": "USD",
    "billingCycle": "monthly",
    "renewalDate": "2027-01-15",
    "notes": "Personal blog and Docker services"
  }
]
""".trimIndent()
