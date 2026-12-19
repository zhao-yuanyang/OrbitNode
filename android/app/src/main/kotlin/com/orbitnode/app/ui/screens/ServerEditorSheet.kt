package com.orbitnode.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.border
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.CloudDownload
import androidx.compose.material.icons.rounded.CreditCard
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Dns
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.PinDrop
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.TravelExplore
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberDatePickerState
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
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.ui.components.ProviderBadge
import com.orbitnode.app.ui.components.ProviderIcon
import com.orbitnode.app.ui.components.vectorIcon
import com.orbitnode.app.ui.theme.OrbitHeading
import com.orbitnode.app.ui.theme.OrbitPanel
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.ui.theme.OrbitTextField
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.FormBuildResult
import com.orbitnode.app.viewmodels.ServerFormViewModel
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ServerEditorScreen(
    formViewModel: ServerFormViewModel,
    billingViewModel: CloudBillingViewModel?,
    languageManager: LanguageManager,
    onOpenCredentials: ((CloudProvider) -> Unit)? = null,
    onSave: (ServerNode) -> Unit,
    onDismiss: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    var showRegionPicker by remember { mutableStateOf(false) }
    var showDatePicker by remember { mutableStateOf(false) }
    var showValidationAlert by remember { mutableStateOf(false) }

    val quickPorts = listOf("22", "443", "80", "8080")
    val quickMemory = listOf("1", "2", "4", "8", "16")

    fun attemptSave() {
        scope.launch {
            if (!formViewModel.hasCoordinatesFilled && formViewModel.ipAddress.trim().isNotEmpty()) {
                val located = formViewModel.locateFromIPAddress()
                if (!located) {
                    formViewModel.validationMessage = formViewModel.geoErrorMessage ?: L10n.tr("editor.geo_fallback_error")
                    showValidationAlert = true
                    return@launch
                }
            }
            when (val res = formViewModel.buildServerNode()) {
                is FormBuildResult.Success -> {
                    formViewModel.validationMessage = null
                    HapticService.success(view)
                    onSave(res.node)
                    onDismiss()
                }
                is FormBuildResult.Failure -> {
                    HapticService.error(view)
                    formViewModel.validationMessage = res.error.localizedMessage
                    showValidationAlert = true
                }
            }
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        // Top Navigation Bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            TextButton(onClick = onDismiss) {
                Text(L10n.tr("common.cancel"), color = OrbitStyle.muted, fontSize = 15.sp)
            }
            Text(
                text = L10n.tr(if (formViewModel.isEditing) "editor.title_edit" else "editor.title_add"),
                color = Color.White,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center
            )
            TextButton(
                onClick = { attemptSave() },
                enabled = !formViewModel.isLocatingByIP
            ) {
                Text(
                    text = L10n.tr(if (formViewModel.isLocatingByIP) "editor.locating_btn" else "common.save"),
                    color = OrbitStyle.accent,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.Bold
                )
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
            // Validation banner
            formViewModel.validationMessage?.let { err ->
                OrbitPanel(padding = 12.dp) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(Icons.Rounded.Warning, null, tint = OrbitStyle.warning, modifier = Modifier.size(18.dp))
                        Text(err, color = OrbitStyle.warning, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                    }
                }
            }

            // Dedicated Auto-Sync Cloud Credentials section at the top of Add Server (v1.1.1)
            if (billingViewModel != null && onOpenCredentials != null && !formViewModel.isEditing) {
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OrbitHeading(title = L10n.tr("editor.section.cloud_sync"), icon = Icons.Rounded.CloudDownload)
                    OrbitPanel(
                        modifier = Modifier.clickable {
                            HapticService.selection(view)
                            onOpenCredentials(formViewModel.provider)
                        }
                    ) {
                        val configured = billingViewModel.configuredProviderNames
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .clip(RoundedCornerShape(11.dp))
                                    .background(OrbitStyle.accent.copy(alpha = 0.14f)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.Key, null, tint = OrbitStyle.accent, modifier = Modifier.size(18.dp))
                            }
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                Text(L10n.tr("creds.title"), color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                Text(
                                    text = if (configured.isEmpty()) L10n.tr("editor.cloud_sync_subtitle")
                                    else configured.joinToString(" · "),
                                    color = if (configured.isEmpty()) OrbitStyle.muted else OrbitStyle.accent,
                                    fontSize = 12.sp
                                )
                            }
                            Icon(Icons.Rounded.ChevronRight, null, tint = OrbitStyle.muted, modifier = Modifier.size(18.dp))
                        }
                    }
                    Text(
                        text = L10n.tr("editor.cloud_sync_footer"),
                        color = OrbitStyle.muted,
                        fontSize = 12.sp,
                        lineHeight = 17.sp,
                        modifier = Modifier.padding(horizontal = 4.dp)
                    )
                }
            }

            // Basic Info
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OrbitHeading(
                    title = L10n.tr(if (billingViewModel != null && !formViewModel.isEditing) "editor.section.manual_basic" else "editor.section.basic"),
                    icon = Icons.Rounded.Dns
                )
                OrbitPanel {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        ProviderIcon(provider = formViewModel.provider, size = 46.dp)
                        OrbitTextField(
                            value = formViewModel.name,
                            onValueChange = { formViewModel.name = it },
                            label = L10n.tr("editor.name"),
                            placeholder = L10n.tr("editor.name_placeholder")
                        )
                    }
                    Spacer(Modifier.height(14.dp))
                    Text(L10n.tr("editor.provider"), color = OrbitStyle.muted, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                    Spacer(Modifier.height(8.dp))
                    Row(
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        for (p in CloudProvider.entries) {
                            val selected = formViewModel.provider == p
                            Row(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(if (selected) OrbitStyle.accent else Color.White.copy(alpha = 0.08f))
                                    .clickable {
                                        HapticService.selection(view)
                                        formViewModel.provider = p
                                    }
                                    .padding(horizontal = 12.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp)
                            ) {
                                Icon(
                                    imageVector = p.vectorIcon(),
                                    contentDescription = null,
                                    tint = if (selected) OrbitStyle.ink else p.tintColor,
                                    modifier = Modifier.size(14.dp)
                                )
                                Text(
                                    text = p.displayName,
                                    color = if (selected) OrbitStyle.ink else Color.White,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                            }
                        }
                    }
                }
            }

            // Network & TCP Probe
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OrbitHeading(title = L10n.tr("editor.section.network"), icon = Icons.Rounded.MonitorHeart)
                OrbitPanel {
                    OrbitTextField(
                        value = formViewModel.ipAddress,
                        onValueChange = { formViewModel.ipAddress = it },
                        label = L10n.tr("editor.address"),
                        placeholder = L10n.tr("editor.ip_placeholder"),
                        monospace = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri)
                    )
                    Spacer(Modifier.height(12.dp))
                    OrbitTextField(
                        value = formViewModel.portText,
                        onValueChange = { formViewModel.portText = it.filter { ch -> ch.isDigit() } },
                        label = L10n.tr("editor.port"),
                        placeholder = "22",
                        monospace = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                    )
                    Spacer(Modifier.height(10.dp))
                    QuickOptionChips(
                        title = L10n.tr("editor.quick_ports"),
                        options = quickPorts,
                        selected = formViewModel.portText,
                        onSelect = { formViewModel.portText = it }
                    )
                }
            }

            // 3D Globe Coordinates
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OrbitHeading(title = L10n.tr("editor.section.coords"), icon = Icons.Rounded.PinDrop)
                OrbitPanel {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 44.dp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(OrbitStyle.accent.copy(alpha = 0.12f))
                            .clickable(enabled = !formViewModel.isLocatingByIP) {
                                HapticService.light(view)
                                scope.launch { formViewModel.locateFromIPAddress() }
                            }
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        if (formViewModel.isLocatingByIP) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp, color = OrbitStyle.accent)
                        } else {
                            Icon(Icons.Rounded.TravelExplore, null, tint = OrbitStyle.accent, modifier = Modifier.size(18.dp))
                        }
                        Text(
                            text = L10n.tr(if (formViewModel.isLocatingByIP) "editor.locating_by_ip" else "editor.locate_by_ip"),
                            color = OrbitStyle.accent,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }

                    formViewModel.geoStatusMessage?.let { msg ->
                        Spacer(Modifier.height(8.dp))
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Icon(Icons.Rounded.CheckCircle, null, tint = OrbitStyle.accent, modifier = Modifier.size(15.dp))
                            Text(msg, color = OrbitStyle.accent, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                    formViewModel.geoErrorMessage?.let { err ->
                        Spacer(Modifier.height(8.dp))
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            Icon(Icons.Rounded.Warning, null, tint = OrbitStyle.critical, modifier = Modifier.size(15.dp))
                            Text(err, color = OrbitStyle.critical, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        }
                    }

                    Spacer(Modifier.height(12.dp))
                    OrbitTextField(
                        value = formViewModel.regionName,
                        onValueChange = { formViewModel.regionName = it },
                        placeholder = L10n.tr("editor.region_placeholder")
                    )
                    Spacer(Modifier.height(10.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        OrbitTextField(
                            value = formViewModel.latitudeText,
                            onValueChange = { formViewModel.latitudeText = it },
                            label = L10n.tr("editor.latitude"),
                            placeholder = L10n.tr("editor.coord_placeholder"),
                            monospace = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                            modifier = Modifier.weight(1f)
                        )
                        OrbitTextField(
                            value = formViewModel.longitudeText,
                            onValueChange = { formViewModel.longitudeText = it },
                            label = L10n.tr("editor.longitude"),
                            placeholder = L10n.tr("editor.coord_placeholder"),
                            monospace = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal),
                            modifier = Modifier.weight(1f)
                        )
                    }

                    HorizontalDivider(modifier = Modifier.padding(vertical = 12.dp), color = OrbitStyle.line)

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 44.dp)
                            .clickable {
                                HapticService.light(view)
                                showRegionPicker = true
                            },
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Icon(Icons.Rounded.Public, null, tint = Color.White.copy(alpha = 0.85f), modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(10.dp))
                        Text(L10n.tr("editor.pick_preset"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                        Icon(Icons.Rounded.ChevronRight, null, tint = OrbitStyle.muted, modifier = Modifier.size(18.dp))
                    }
                }
                Text(
                    text = L10n.tr("editor.coords_footer"),
                    color = OrbitStyle.muted,
                    fontSize = 12.sp,
                    lineHeight = 17.sp,
                    modifier = Modifier.padding(horizontal = 4.dp)
                )
            }

            // Hardware
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OrbitHeading(title = L10n.tr("editor.section.hardware"), icon = Icons.Rounded.Memory)
                OrbitPanel {
                    // CPU Stepper
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(L10n.tr("editor.cpu_cores"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                        Text(
                            text = L10n.tr("detail.cpu_value", formViewModel.cpuCores),
                            color = OrbitStyle.muted,
                            fontSize = 14.sp,
                            fontFamily = FontFamily.Monospace,
                            modifier = Modifier.padding(end = 12.dp)
                        )
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(Color.White.copy(alpha = 0.08f))
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clickable {
                                        if (formViewModel.cpuCores > 1) {
                                            HapticService.selection(view)
                                            formViewModel.cpuCores -= 1
                                        }
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.Remove, null, tint = Color.White, modifier = Modifier.size(16.dp))
                            }
                            Box(
                                modifier = Modifier
                                    .size(36.dp)
                                    .clickable {
                                        if (formViewModel.cpuCores < 128) {
                                            HapticService.selection(view)
                                            formViewModel.cpuCores += 1
                                        }
                                    },
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(Icons.Rounded.Add, null, tint = Color.White, modifier = Modifier.size(16.dp))
                            }
                        }
                    }

                    Spacer(Modifier.height(12.dp))
                    OrbitTextField(
                        value = formViewModel.memoryGBText,
                        onValueChange = { formViewModel.memoryGBText = it },
                        label = L10n.tr("editor.memory_gb"),
                        placeholder = "2",
                        monospace = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)
                    )
                    Spacer(Modifier.height(8.dp))
                    QuickOptionChips(
                        title = L10n.tr("editor.quick_memory"),
                        options = quickMemory,
                        suffix = "G",
                        selected = formViewModel.memoryGBText,
                        onSelect = { formViewModel.memoryGBText = it }
                    )

                    Spacer(Modifier.height(12.dp))
                    OrbitTextField(
                        value = formViewModel.diskGBText,
                        onValueChange = { formViewModel.diskGBText = it.filter { ch -> ch.isDigit() } },
                        label = L10n.tr("editor.disk_gb"),
                        placeholder = "40",
                        monospace = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                    )

                    Spacer(Modifier.height(10.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(L10n.tr("editor.toggle_traffic"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                        Switch(
                            checked = formViewModel.hasTrafficLimit,
                            onCheckedChange = { formViewModel.hasTrafficLimit = it },
                            colors = SwitchDefaults.colors(checkedTrackColor = OrbitStyle.accent, checkedThumbColor = OrbitStyle.ink)
                        )
                    }
                    if (formViewModel.hasTrafficLimit) {
                        Spacer(Modifier.height(8.dp))
                        OrbitTextField(
                            value = formViewModel.monthlyTrafficGBText,
                            onValueChange = { formViewModel.monthlyTrafficGBText = it.filter { ch -> ch.isDigit() } },
                            label = L10n.tr("editor.traffic_gb"),
                            placeholder = "1000",
                            monospace = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number)
                        )
                    }
                }
            }

            // Billing & Renewal
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OrbitHeading(title = L10n.tr("editor.section.billing"), icon = Icons.Rounded.CreditCard)
                OrbitPanel {
                    Text(L10n.tr("editor.billing_cycle"), color = OrbitStyle.muted, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                    Spacer(Modifier.height(6.dp))
                    Row(
                        modifier = Modifier.horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        for (c in BillingCycle.entries) {
                            val active = formViewModel.billingCycle == c
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(if (active) OrbitStyle.accent else Color.White.copy(alpha = 0.08f))
                                    .clickable {
                                        HapticService.selection(view)
                                        formViewModel.billingCycle = c
                                    }
                                    .padding(horizontal = 12.dp, vertical = 7.dp)
                            ) {
                                Text(
                                    text = c.displayName,
                                    color = if (active) OrbitStyle.ink else Color.White,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                            }
                        }
                    }

                    if (formViewModel.billingCycle != BillingCycle.FREE_TIER) {
                        Spacer(Modifier.height(12.dp))
                        Text(L10n.tr("editor.currency"), color = OrbitStyle.muted, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                        Spacer(Modifier.height(6.dp))
                        Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            for (curr in BillingCurrency.entries) {
                                val active = formViewModel.currency == curr
                                Box(
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(if (active) OrbitStyle.accent else Color.White.copy(alpha = 0.08f))
                                        .clickable {
                                            HapticService.selection(view)
                                            formViewModel.currency = curr
                                        }
                                        .padding(horizontal = 12.dp, vertical = 7.dp)
                                ) {
                                    Text(
                                        text = curr.displayLabel,
                                        color = if (active) OrbitStyle.ink else Color.White,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.SemiBold
                                    )
                                }
                            }
                        }

                        Spacer(Modifier.height(12.dp))
                        OrbitTextField(
                            value = formViewModel.priceText,
                            onValueChange = { formViewModel.priceText = it },
                            label = L10n.tr("editor.price_format", formViewModel.currency.symbol),
                            placeholder = "5",
                            monospace = true,
                            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Decimal)
                        )
                    }

                    Spacer(Modifier.height(10.dp))
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(L10n.tr("editor.toggle_renewal"), color = Color.White, fontSize = 14.sp, modifier = Modifier.weight(1f))
                        Switch(
                            checked = formViewModel.hasRenewalDate,
                            onCheckedChange = { formViewModel.hasRenewalDate = it },
                            colors = SwitchDefaults.colors(checkedTrackColor = OrbitStyle.accent, checkedThumbColor = OrbitStyle.ink)
                        )
                    }

                    if (formViewModel.hasRenewalDate) {
                        val dateText = DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
                            .withLocale(languageManager.effectiveLocale)
                            .withZone(ZoneId.systemDefault())
                            .format(Instant.ofEpochMilli(formViewModel.renewalDateMillis))
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 6.dp)
                                .clip(RoundedCornerShape(12.dp))
                                .background(OrbitStyle.ink.copy(alpha = 0.5f))
                                .border(1.dp, OrbitStyle.line, RoundedCornerShape(12.dp))
                                .clickable { showDatePicker = true }
                                .padding(horizontal = 14.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Rounded.CalendarMonth, null, tint = OrbitStyle.accent, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(10.dp))
                            Text(L10n.tr("editor.renewal_date"), color = OrbitStyle.muted, fontSize = 13.sp, modifier = Modifier.weight(1f))
                            Text(dateText, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.SemiBold, fontFamily = FontFamily.Monospace)
                        }
                    }
                }
            }

            // Notes
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                OrbitHeading(title = L10n.tr("editor.section.notes"), icon = Icons.Rounded.Description)
                OrbitPanel {
                    OrbitTextField(
                        value = formViewModel.notes,
                        onValueChange = { formViewModel.notes = it },
                        placeholder = L10n.tr("detail.notes_empty"),
                        singleLine = false,
                        minLines = 4
                    )
                }
            }

            Spacer(Modifier.height(24.dp))
        }
    }

    if (showRegionPicker) {
        Dialog(
            onDismissRequest = { showRegionPicker = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            RegionPickerScreen(
                onSelect = { preset ->
                    HapticService.selection(view)
                    formViewModel.applyPreset(preset)
                    showRegionPicker = false
                },
                onDismiss = { showRegionPicker = false }
            )
        }
    }

    if (showDatePicker) {
        val state = rememberDatePickerState(initialSelectedDateMillis = formViewModel.renewalDateMillis)
        DatePickerDialog(
            onDismissRequest = { showDatePicker = false },
            confirmButton = {
                TextButton(onClick = {
                    state.selectedDateMillis?.let { formViewModel.renewalDateMillis = it }
                    showDatePicker = false
                }) {
                    Text(L10n.tr("common.ok"), color = OrbitStyle.accent)
                }
            },
            dismissButton = {
                TextButton(onClick = { showDatePicker = false }) {
                    Text(L10n.tr("common.cancel"), color = OrbitStyle.muted)
                }
            }
        ) {
            DatePicker(state = state)
        }
    }

    if (showValidationAlert) {
        AlertDialog(
            onDismissRequest = { showValidationAlert = false },
            containerColor = OrbitStyle.panel,
            titleContentColor = Color.White,
            textContentColor = OrbitStyle.muted,
            title = { Text(L10n.tr("editor.alert_invalid_title")) },
            text = { Text(formViewModel.validationMessage ?: L10n.tr("editor.alert_invalid_fallback")) },
            confirmButton = {
                TextButton(onClick = { showValidationAlert = false }) {
                    Text(L10n.tr("common.ok"), color = OrbitStyle.accent)
                }
            }
        )
    }
}

@Composable
private fun QuickOptionChips(
    title: String,
    options: List<String>,
    selected: String,
    onSelect: (String) -> Unit,
    suffix: String = ""
) {
    val view = LocalView.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, color = OrbitStyle.muted, fontSize = 12.sp)
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            for (opt in options) {
                val active = opt == selected
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .height(36.dp)
                        .clip(RoundedCornerShape(11.dp))
                        .background(if (active) OrbitStyle.accent else Color.White.copy(alpha = 0.08f))
                        .clickable {
                            HapticService.selection(view)
                            onSelect(opt)
                        },
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "$opt$suffix",
                        color = if (active) OrbitStyle.ink else Color.White,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFamily = FontFamily.Monospace
                    )
                }
            }
        }
    }
}

@Composable
fun RegionPickerScreen(
    onSelect: (RegionPreset) -> Unit,
    onDismiss: () -> Unit
) {
    var query by remember { mutableStateOf("") }
    val continentOrder = listOf("亚洲", "北美洲", "欧洲", "大洋洲", "南美洲", "非洲")

    val grouped = remember(query, L10n.currentLanguage) {
        val q = query.trim().lowercase(Locale.ROOT)
        val filtered = if (q.isEmpty()) {
            RegionPreset.allPresets
        } else {
            RegionPreset.allPresets.filter { p ->
                p.displayName.lowercase(Locale.ROOT).contains(q) ||
                    p.localizedDisplayName.lowercase(Locale.ROOT).contains(q) ||
                    p.city.lowercase(Locale.ROOT).contains(q) ||
                    p.localizedCity.lowercase(Locale.ROOT).contains(q) ||
                    p.continent.lowercase(Locale.ROOT).contains(q) ||
                    p.localizedContinent.lowercase(Locale.ROOT).contains(q) ||
                    (p.providerHint?.displayName?.lowercase(Locale.ROOT)?.contains(q) == true)
            }
        }
        val byContinent = filtered.groupBy { it.continent }
        continentOrder.mapNotNull { c ->
            val list = byContinent[c]
            if (list.isNullOrEmpty()) null else (list.first().localizedContinent to list)
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            TextButton(onClick = onDismiss) {
                Text(L10n.tr("common.close"), color = OrbitStyle.accent, fontSize = 15.sp)
            }
            Text(
                text = L10n.tr("region_picker.title"),
                color = Color.White,
                fontSize = 17.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f),
                textAlign = androidx.compose.ui.text.style.TextAlign.Center
            )
            Spacer(Modifier.width(64.dp))
        }

        Box(modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp)) {
            OrbitTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = L10n.tr("region_picker.prompt")
            )
        }

        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            for ((continentTitle, presets) in grouped) {
                item(key = "header_$continentTitle") {
                    OrbitHeading(
                        title = continentTitle,
                        icon = Icons.Rounded.Public,
                        modifier = Modifier.padding(top = 6.dp, bottom = 2.dp)
                    )
                }
                items(presets, key = { it.id }) { preset ->
                    OrbitPanel(
                        padding = 14.dp,
                        modifier = Modifier.clickable { onSelect(preset) }
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                                ) {
                                    Text(
                                        text = preset.localizedDisplayName,
                                        color = Color.White,
                                        fontSize = 15.sp,
                                        fontWeight = FontWeight.SemiBold
                                    )
                                    preset.providerHint?.let { ProviderBadge(it, compact = true) }
                                }
                                Text(
                                    text = String.format(Locale.US, "%s · %.2f, %.2f", preset.localizedCity, preset.latitude, preset.longitude),
                                    color = OrbitStyle.muted,
                                    fontSize = 12.sp,
                                    fontFamily = FontFamily.Monospace
                                )
                            }
                            Icon(Icons.Rounded.PinDrop, null, tint = OrbitStyle.accent, modifier = Modifier.size(19.dp))
                        }
                    }
                }
            }
            item { Spacer(Modifier.height(24.dp)) }
        }
    }
}
