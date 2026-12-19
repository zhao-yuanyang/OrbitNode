package com.orbitnode.app.ui.components

import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectVerticalDragGestures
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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.EventBusy
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.ProbeState
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.ui.theme.OrbitActionButton
import com.orbitnode.app.ui.theme.OrbitIconButton
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.viewmodels.DrawerPosition
import com.orbitnode.app.viewmodels.OrbitViewModel
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min

/**
 * Pure 3-detent drawer layout math (compact / preview / expanded) ported from iOS OrbitNode v1.1.1.
 */
data class DrawerLayout(
    val height: Float,
    val bottom: Float,
    val largeText: Boolean,
    val serverCount: Int
) {
    val header: Float get() = if (largeText) 92f else 80f
    val row: Float get() = if (largeText) 98f else 74f
    val previewRows: Float get() = if (height < 660f || largeText || serverCount == 1) 1f else 2f
    val compact: Float get() = header + bottom
    val preview: Float get() = header + previewRows * row + bottom
    val expanded: Float get() = max(preview + 72f, min(height - (if (largeText) 155f else 105f), 640f))
    val mapAttributionInset: Float get() = compact

    fun target(from: DrawerPosition, travelDp: Float): DrawerPosition {
        if (abs(travelDp) <= 48f) return from
        val next = from.level + if (travelDp < 0f) 1 else -1
        return DrawerPosition.fromLevel(next) ?: from
    }

    fun heightAt(position: DrawerPosition): Float = when (position) {
        DrawerPosition.COMPACT -> compact
        DrawerPosition.PREVIEW -> preview
        DrawerPosition.EXPANDED -> expanded
    }
}

@Composable
fun ServerDrawer(
    viewModel: OrbitViewModel,
    layout: DrawerLayout,
    reduceMotion: Boolean,
    onAddServer: () -> Unit,
    modifier: Modifier = Modifier
) {
    val view = LocalView.current
    val density = LocalDensity.current
    var dragDeltaDp by remember { mutableFloatStateOf(0f) }
    var isDragging by remember { mutableStateOf(false) }
    var confirmClearSamples by remember { mutableStateOf(false) }

    val expanded = viewModel.drawerPosition == DrawerPosition.EXPANDED
    val baseHeightDp = layout.heightAt(viewModel.drawerPosition)
    val rawTargetDp = (baseHeightDp - dragDeltaDp).coerceIn(layout.compact, layout.expanded)
    val animatedHeight by animateDpAsState(
        targetValue = rawTargetDp.dp,
        animationSpec = if (isDragging || reduceMotion) tween(0) else tween(280),
        label = "drawerHeight"
    )

    fun moveTo(pos: DrawerPosition) {
        if (pos != viewModel.drawerPosition) {
            HapticService.light(view)
            viewModel.drawerPosition = pos
        }
    }

    val shape = RoundedCornerShape(topStart = 32.dp, topEnd = 32.dp)

    Column(
        modifier = modifier
            .fillMaxWidth()
            .height(animatedHeight)
            .shadow(22.dp, shape)
            .clip(shape)
            .background(OrbitStyle.ink.copy(alpha = 0.92f))
            .border(1.dp, OrbitStyle.line, shape)
    ) {
        // Draggable header
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(layout.header.dp)
                .pointerInput(viewModel.drawerPosition, layout) {
                    detectVerticalDragGestures(
                        onDragStart = {
                            isDragging = true
                            dragDeltaDp = 0f
                        },
                        onVerticalDrag = { change, dragAmountPx ->
                            change.consume()
                            dragDeltaDp += with(density) { dragAmountPx.toDp().value }
                        },
                        onDragEnd = {
                            val next = layout.target(viewModel.drawerPosition, dragDeltaDp)
                            isDragging = false
                            dragDeltaDp = 0f
                            moveTo(next)
                        },
                        onDragCancel = {
                            isDragging = false
                            dragDeltaDp = 0f
                        }
                    )
                }
                .padding(horizontal = 20.dp),
            verticalArrangement = Arrangement.Center
        ) {
            // Grabber handle
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(top = 6.dp, bottom = 6.dp),
                contentAlignment = Alignment.Center
            ) {
                Box(
                    modifier = Modifier
                        .width(38.dp)
                        .height(4.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.28f))
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Row(
                    modifier = Modifier
                        .weight(1f)
                        .heightIn(min = 44.dp)
                        .clickable {
                            moveTo(if (expanded) DrawerPosition.PREVIEW else DrawerPosition.EXPANDED)
                        },
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(7.dp)
                ) {
                    Text(
                        text = L10n.tr("drawer.title"),
                        color = Color.White,
                        fontSize = 19.sp,
                        fontWeight = FontWeight.Bold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                    Text(
                        text = viewModel.filteredServers.size.toString(),
                        color = OrbitStyle.muted,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        fontFamily = FontFamily.Monospace
                    )
                    Icon(
                        imageVector = if (expanded) Icons.Rounded.KeyboardArrowDown else Icons.Rounded.KeyboardArrowUp,
                        contentDescription = L10n.tr(if (expanded) "drawer.collapse" else "drawer.expand"),
                        tint = OrbitStyle.muted,
                        modifier = Modifier.size(18.dp)
                    )
                }

                OrbitActionButton(
                    onClick = {
                        HapticService.impact(view)
                        viewModel.probeAllServers()
                    },
                    primary = false,
                    compact = true,
                    enabled = !viewModel.isProbingAll && viewModel.totalCount > 0
                ) {
                    if (viewModel.isProbingAll) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(14.dp),
                            strokeWidth = 2.dp,
                            color = OrbitStyle.accent
                        )
                    } else {
                        Icon(
                            imageVector = Icons.Rounded.MonitorHeart,
                            contentDescription = null,
                            modifier = Modifier.size(16.dp)
                        )
                    }
                    if (!layout.largeText) {
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = L10n.tr(if (viewModel.isProbingAll) "probe.probing" else "drawer.probe"),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1
                        )
                    }
                }

                OrbitIconButton(
                    icon = Icons.Rounded.Add,
                    contentDescriptionText = L10n.tr("hud.a11y.add"),
                    highlighted = true,
                    onClick = {
                        HapticService.light(view)
                        onAddServer()
                    }
                )
            }
        }

        // Content area visible when height > compact
        val contentHeightDp = (animatedHeight.value - layout.compact).coerceAtLeast(0f)
        if (contentHeightDp > 1f) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f)
                    .padding(bottom = layout.bottom.dp)
            ) {
                if (expanded) {
                    ProviderFilterStrip(viewModel = viewModel)
                }
                if (viewModel.filteredServers.isEmpty()) {
                    EmptyServerListState(
                        filtered = viewModel.selectedProviderFilter != null,
                        onClearFilter = { viewModel.selectedProviderFilter = null },
                        onAddServer = onAddServer
                    )
                } else {
                    LazyColumn(
                        modifier = Modifier
                            .fillMaxSize()
                            .padding(horizontal = 20.dp)
                    ) {
                        items(viewModel.filteredServers, key = { it.id }) { server ->
                            HorizontalDivider(
                                modifier = Modifier.padding(start = 54.dp),
                                color = OrbitStyle.line
                            )
                            ServerRowItem(
                                server = server,
                                state = viewModel.probeState(server.id),
                                expanded = expanded,
                                minRowHeightDp = layout.row,
                                onClick = {
                                    HapticService.light(view)
                                    viewModel.focusOnServer(server, openDetail = true)
                                }
                            )
                        }
                        if (expanded && viewModel.hasSampleServers) {
                            item(key = "sample_footer") {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(top = 10.dp, bottom = 12.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Text(
                                        text = L10n.tr("drawer.sample_banner", viewModel.sampleServerCount),
                                        color = OrbitStyle.muted,
                                        fontSize = 13.sp,
                                        fontWeight = FontWeight.Medium
                                    )
                                    Spacer(Modifier.weight(1f))
                                    TextButton(onClick = { confirmClearSamples = true }) {
                                        Text(
                                            text = L10n.tr("drawer.clear_sample"),
                                            color = OrbitStyle.accent,
                                            fontSize = 13.sp,
                                            fontWeight = FontWeight.SemiBold
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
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
private fun ProviderFilterStrip(viewModel: OrbitViewModel) {
    val view = LocalView.current
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .horizontalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 6.dp),
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        FilterChipPill(
            label = L10n.tr("common.all"),
            count = viewModel.totalCount,
            selected = viewModel.selectedProviderFilter == null,
            onClick = {
                HapticService.selection(view)
                viewModel.selectedProviderFilter = null
            }
        )
        for (provider in CloudProvider.entries) {
            FilterChipPill(
                label = provider.displayName,
                count = viewModel.count(provider),
                selected = viewModel.selectedProviderFilter == provider,
                onClick = {
                    HapticService.selection(view)
                    viewModel.selectedProviderFilter = provider
                }
            )
        }
    }
}

@Composable
private fun FilterChipPill(
    label: String,
    count: Int,
    selected: Boolean,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .heightIn(min = 34.dp)
            .clip(CircleShape)
            .background(if (selected) OrbitStyle.accent else Color.White.copy(alpha = 0.08f))
            .clickable(onClick = onClick)
            .padding(horizontal = 13.dp, vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Text(
            text = label,
            color = if (selected) OrbitStyle.ink else Color.White,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold
        )
        Text(
            text = count.toString(),
            color = (if (selected) OrbitStyle.ink else Color.White).copy(alpha = 0.76f),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            fontFamily = FontFamily.Monospace
        )
    }
}

@Composable
private fun ServerRowItem(
    server: ServerNode,
    state: ProbeState,
    expanded: Boolean,
    minRowHeightDp: Float,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = minRowHeightDp.dp)
            .clickable(onClick = onClick)
            .padding(vertical = if (expanded) 12.dp else 8.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        ProviderIcon(provider = server.provider, size = 42.dp)

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(3.dp)
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                Text(
                    text = server.name,
                    color = Color.White,
                    fontSize = 15.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = if (expanded) 2 else 1,
                    overflow = TextOverflow.Ellipsis
                )
                if (server.isSample && expanded) {
                    Text(
                        text = L10n.tr("common.sample"),
                        color = OrbitStyle.muted,
                        fontSize = 11.sp
                    )
                }
            }
            Text(
                text = server.endpointDisplay,
                color = OrbitStyle.muted,
                fontSize = 12.sp,
                fontFamily = FontFamily.Monospace,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (expanded) {
                Text(
                    text = server.localizedRegionName,
                    color = OrbitStyle.muted,
                    fontSize = 12.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }

        Column(
            horizontalAlignment = Alignment.End,
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (state.isProbing) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(11.dp),
                        strokeWidth = 1.6.dp,
                        color = state.statusColor
                    )
                } else {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(state.statusColor)
                    )
                }
                Text(
                    text = state.badgeText,
                    color = state.statusColor,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    fontFamily = FontFamily.Monospace
                )
            }
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp)
            ) {
                if (server.isRenewalExpiringSoon()) {
                    Icon(
                        imageVector = Icons.Rounded.EventBusy,
                        contentDescription = server.renewalCountdownText(),
                        tint = OrbitStyle.warning,
                        modifier = Modifier.size(13.dp)
                    )
                }
                Text(
                    text = server.formattedPrice,
                    color = OrbitStyle.muted,
                    fontSize = 12.sp,
                    fontFamily = FontFamily.Monospace
                )
            }
        }
    }
}

@Composable
private fun EmptyServerListState(
    filtered: Boolean,
    onClearFilter: () -> Unit,
    onAddServer: () -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Text(
            text = L10n.tr(if (filtered) "drawer.empty_filtered" else "drawer.empty_all"),
            color = OrbitStyle.muted,
            fontSize = 14.sp
        )
        TextButton(onClick = { if (filtered) onClearFilter() else onAddServer() }) {
            Text(
                text = L10n.tr(if (filtered) "drawer.view_all" else "drawer.add_first"),
                color = OrbitStyle.accent,
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold
            )
        }
    }
}
