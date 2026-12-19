package com.orbitnode.app.ui.screens

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CalendarMonth
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.CreditCard
import androidx.compose.material.icons.rounded.Delete
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.EventBusy
import androidx.compose.material.icons.rounded.LocationOn
import androidx.compose.material.icons.rounded.Memory
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.TravelExplore
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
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
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.ProbeState
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.ui.components.ProviderIcon
import com.orbitnode.app.ui.components.ToastBannerHost
import com.orbitnode.app.ui.theme.OrbitActionButton
import com.orbitnode.app.ui.theme.OrbitHeading
import com.orbitnode.app.ui.theme.OrbitIconButton
import com.orbitnode.app.ui.theme.OrbitPanel
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.viewmodels.OrbitViewModel
import com.orbitnode.app.viewmodels.ToastIcon
import kotlinx.coroutines.launch
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle

@Composable
fun ServerDetailSheetContent(
    serverId: String,
    viewModel: OrbitViewModel,
    languageManager: LanguageManager,
    onEditServer: (ServerNode) -> Unit,
    onDismiss: () -> Unit
) {
    // Observe language live
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    val server = viewModel.servers.firstOrNull { it.id == serverId }
    val probeRecord = viewModel.probeRecord(serverId)
    val probeState = probeRecord.state
    var showDeleteConfirm by remember { mutableStateOf(false) }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(OrbitStyle.ink)
    ) {
        if (server == null) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(48.dp),
                contentAlignment = Alignment.Center
            ) {
                Text(L10n.tr("detail.not_found"), color = OrbitStyle.muted, fontSize = 15.sp)
            }
        } else {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 18.dp)
                    .padding(top = 8.dp, bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp)
            ) {
                // Header
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(12.dp)
                    ) {
                        ProviderIcon(provider = server.provider, size = 50.dp)
                        Column(
                            modifier = Modifier.weight(1f),
                            verticalArrangement = Arrangement.spacedBy(3.dp)
                        ) {
                            Text(
                                text = server.name,
                                color = Color.White,
                                fontSize = 21.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Text(server.provider.displayName, color = OrbitStyle.muted, fontSize = 13.sp)
                                if (server.isSample) {
                                    Text(L10n.tr("common.sample"), color = OrbitStyle.muted, fontSize = 13.sp)
                                }
                                Text("·", color = OrbitStyle.muted, fontSize = 13.sp)
                                Text(
                                    text = probeState.badgeText,
                                    color = probeState.statusColor,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    fontFamily = FontFamily.Monospace
                                )
                            }
                        }
                        OrbitIconButton(
                            icon = Icons.Rounded.Close,
                            contentDescriptionText = L10n.tr("common.close"),
                            onClick = onDismiss
                        )
                    }

                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.LocationOn,
                            contentDescription = null,
                            tint = OrbitStyle.muted,
                            modifier = Modifier.size(16.dp)
                        )
                        Text(
                            text = server.localizedRegionName,
                            color = OrbitStyle.muted,
                            fontSize = 14.sp
                        )
                    }

                    if (probeState is ProbeState.Offline && !probeState.reason.isNullOrBlank()) {
                        Text(
                            text = probeState.reason,
                            color = OrbitStyle.critical,
                            fontSize = 13.sp
                        )
                    }

                    val countdown = server.renewalCountdownText()
                    if (server.isRenewalExpiringSoon() && countdown != null) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.EventBusy,
                                contentDescription = null,
                                tint = OrbitStyle.warning,
                                modifier = Modifier.size(15.dp)
                            )
                            Text(
                                text = L10n.tr("detail.renewal_alert", countdown),
                                color = OrbitStyle.warning,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.Medium
                            )
                        }
                    }
                }

                // Action Bar
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    OrbitActionButton(
                        onClick = {
                            HapticService.light(view)
                            viewModel.probeServer(server)
                        },
                        enabled = !probeState.isProbing,
                        modifier = Modifier.weight(1f)
                    ) {
                        if (probeState.isProbing) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(15.dp),
                                strokeWidth = 2.dp,
                                color = OrbitStyle.ink
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Rounded.MonitorHeart,
                                contentDescription = null,
                                modifier = Modifier.size(17.dp)
                            )
                        }
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = L10n.tr(if (probeState.isProbing) "detail.probing" else "detail.probe_now"),
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 14.sp
                        )
                    }

                    OrbitActionButton(
                        onClick = {
                            HapticService.light(view)
                            onEditServer(server)
                        },
                        primary = false,
                        modifier = Modifier.weight(1f)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Edit,
                            contentDescription = null,
                            modifier = Modifier.size(17.dp)
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = L10n.tr("common.edit"),
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 14.sp
                        )
                    }
                }

                // Network Section
                val relocating = server.id in viewModel.relocatingServerIDs
                OrbitPanel {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable {
                                copyTextToClipboard(context, "IP", server.ipAddress)
                                HapticService.success(view)
                                viewModel.showToast(
                                    L10n.tr("toast.copied_ip", server.ipAddress),
                                    icon = ToastIcon.COPY,
                                    tint = OrbitStyle.accent
                                )
                            },
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                            Text(L10n.tr("detail.public_ip"), color = OrbitStyle.muted, fontSize = 12.sp)
                            Text(
                                text = server.ipAddress,
                                color = Color.White,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                        Box(
                            modifier = Modifier
                                .size(42.dp)
                                .clip(CircleShape)
                                .background(OrbitStyle.accent.copy(alpha = 0.12f)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.ContentCopy,
                                contentDescription = L10n.tr("common.copy"),
                                tint = OrbitStyle.accent,
                                modifier = Modifier.size(19.dp)
                            )
                        }
                    }

                    HorizontalDivider(modifier = Modifier.padding(vertical = 12.dp), color = OrbitStyle.line)
                    DetailInfoRow(L10n.tr("detail.probe_port"), "TCP ${server.port}")
                    Spacer(Modifier.height(8.dp))
                    val lastCheckedText = probeRecord.checkedAtMillis?.let { ms ->
                        DateTimeFormatter.ofLocalizedTime(FormatStyle.MEDIUM)
                            .withLocale(languageManager.effectiveLocale)
                            .withZone(ZoneId.systemDefault())
                            .format(Instant.ofEpochMilli(ms))
                    } ?: L10n.tr("detail.never_checked")
                    DetailInfoRow(L10n.tr("detail.last_checked"), lastCheckedText)

                    HorizontalDivider(modifier = Modifier.padding(vertical = 12.dp), color = OrbitStyle.line)

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 44.dp)
                            .clickable(enabled = !relocating) {
                                HapticService.light(view)
                                scope.launch { viewModel.relocateServerByIP(server) }
                            },
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        if (relocating) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(18.dp),
                                strokeWidth = 2.dp,
                                color = OrbitStyle.accent
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Rounded.TravelExplore,
                                contentDescription = null,
                                tint = OrbitStyle.accent,
                                modifier = Modifier.size(20.dp)
                            )
                        }
                        Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                            Text(
                                text = L10n.tr(if (relocating) "detail.relocating_ip" else "detail.relocate_ip"),
                                color = OrbitStyle.accent,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = server.formattedCoordinate,
                                color = OrbitStyle.muted,
                                fontSize = 12.sp,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                    }
                }

                // Hardware Section
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("detail.section.hardware"), icon = Icons.Rounded.Memory)
                    OrbitPanel {
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            HardwareMetric(
                                label = L10n.tr("detail.cpu"),
                                value = L10n.tr("detail.cpu_value", server.cpuCores),
                                modifier = Modifier.weight(1f)
                            )
                            HardwareMetric(
                                label = L10n.tr("detail.memory"),
                                value = server.formattedMemory,
                                modifier = Modifier.weight(1f)
                            )
                        }
                        Spacer(Modifier.height(16.dp))
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            HardwareMetric(
                                label = L10n.tr("detail.disk"),
                                value = "${server.diskGB} GB",
                                modifier = Modifier.weight(1f)
                            )
                            HardwareMetric(
                                label = L10n.tr("detail.traffic"),
                                value = server.monthlyTrafficGB?.let { "$it GB" } ?: L10n.tr("detail.traffic_unlimited"),
                                modifier = Modifier.weight(1f)
                            )
                        }
                    }
                }

                // Billing Section
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("detail.section.billing"), icon = Icons.Rounded.CreditCard)
                    OrbitPanel {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(
                                text = server.formattedPrice,
                                color = Color.White,
                                fontSize = 22.sp,
                                fontWeight = FontWeight.Bold,
                                fontFamily = FontFamily.Monospace
                            )
                            Spacer(Modifier.weight(1f))
                            Text(
                                text = server.billingCycle.displayName,
                                color = OrbitStyle.muted,
                                fontSize = 14.sp
                            )
                        }
                        HorizontalDivider(modifier = Modifier.padding(vertical = 12.dp), color = OrbitStyle.line)
                        val renewalText = server.renewalDateMillis?.let { ms ->
                            DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM)
                                .withLocale(languageManager.effectiveLocale)
                                .withZone(ZoneId.systemDefault())
                                .format(Instant.ofEpochMilli(ms))
                        } ?: L10n.tr("detail.no_renewal")
                        DetailInfoRow(L10n.tr("detail.next_renewal"), renewalText)

                        val countdown = server.renewalCountdownText()
                        if (countdown != null) {
                            Spacer(Modifier.height(8.dp))
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.CalendarMonth,
                                    contentDescription = null,
                                    tint = if (server.isRenewalExpiringSoon()) OrbitStyle.warning else OrbitStyle.muted,
                                    modifier = Modifier.size(15.dp)
                                )
                                Text(
                                    text = countdown,
                                    color = if (server.isRenewalExpiringSoon()) OrbitStyle.warning else OrbitStyle.muted,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium,
                                    fontFamily = FontFamily.Monospace
                                )
                            }
                        }
                    }
                }

                // Notes Section
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    OrbitHeading(title = L10n.tr("detail.section.notes"), icon = Icons.Rounded.Description)
                    OrbitPanel {
                        val isEmpty = server.notes.trim().isEmpty()
                        SelectionContainer {
                            Text(
                                text = if (isEmpty) L10n.tr("detail.notes_empty") else server.localizedNotes,
                                color = if (isEmpty) OrbitStyle.muted else Color.White,
                                fontSize = 14.sp,
                                lineHeight = 20.sp
                            )
                        }
                    }
                }

                // Delete Button
                TextButton(
                    onClick = {
                        HapticService.impact(view)
                        showDeleteConfirm = true
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 48.dp)
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Delete,
                        contentDescription = null,
                        tint = OrbitStyle.critical,
                        modifier = Modifier.size(18.dp)
                    )
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = L10n.tr("detail.delete_a11y"),
                        color = OrbitStyle.critical,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }

        // Toast inside sheet
        ToastBannerHost(
            item = viewModel.toastItem,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 8.dp, start = 18.dp, end = 18.dp)
        )
    }

    if (showDeleteConfirm && server != null) {
        AlertDialog(
            onDismissRequest = { showDeleteConfirm = false },
            containerColor = OrbitStyle.panel,
            titleContentColor = Color.White,
            textContentColor = OrbitStyle.muted,
            title = { Text(L10n.tr("detail.delete_confirm_title")) },
            text = { Text(L10n.tr("detail.delete_confirm_msg", server.name)) },
            confirmButton = {
                TextButton(onClick = {
                    showDeleteConfirm = false
                    viewModel.deleteServer(server.id)
                    onDismiss()
                }) {
                    Text(L10n.tr("common.delete"), color = OrbitStyle.critical)
                }
            },
            dismissButton = {
                TextButton(onClick = { showDeleteConfirm = false }) {
                    Text(L10n.tr("common.cancel"), color = OrbitStyle.muted)
                }
            }
        )
    }
}

@Composable
private fun DetailInfoRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(text = label, color = OrbitStyle.muted, fontSize = 14.sp)
        Spacer(Modifier.weight(1f))
        Text(
            text = value,
            color = Color.White,
            fontSize = 14.sp,
            fontWeight = FontWeight.Medium,
            fontFamily = FontFamily.Monospace
        )
    }
}

@Composable
private fun HardwareMetric(label: String, value: String, modifier: Modifier = Modifier) {
    Column(modifier = modifier, verticalArrangement = Arrangement.spacedBy(4.dp)) {
        Text(text = label, color = OrbitStyle.muted, fontSize = 12.sp)
        Text(
            text = value,
            color = Color.White,
            fontSize = 16.sp,
            fontWeight = FontWeight.SemiBold,
            fontFamily = FontFamily.Monospace
        )
    }
}

fun copyTextToClipboard(context: Context, label: String, text: String) {
    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return
    cm.setPrimaryClip(ClipData.newPlainText(label, text))
}

fun readTextFromClipboard(context: Context): String? {
    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager ?: return null
    val clip = cm.primaryClip ?: return null
    if (clip.itemCount <= 0) return null
    return clip.getItemAt(0).coerceToText(context)?.toString()
}
