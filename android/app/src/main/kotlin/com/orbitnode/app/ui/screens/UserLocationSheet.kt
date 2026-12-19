package com.orbitnode.app.ui.screens

import android.content.Intent
import android.net.Uri
import android.provider.Settings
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.LocationOff
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.PinDrop
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.services.UserLocationMode
import com.orbitnode.app.services.UserLocationSource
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
import java.util.Locale
import kotlin.math.roundToInt

@Composable
fun UserLocationSheetContent(
    viewModel: OrbitViewModel,
    languageManager: LanguageManager,
    onRequestGPSMode: (focusOnGlobe: Boolean) -> Unit,
    onDismiss: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    val snapshot = viewModel.userLocation

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(OrbitStyle.ink)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 18.dp)
                .padding(top = 8.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(18.dp)
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                Box(
                    modifier = Modifier
                        .size(48.dp)
                        .clip(RoundedCornerShape(15.dp))
                        .background(OrbitStyle.beaconBlue.copy(alpha = 0.16f)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        imageVector = if (snapshot?.source == UserLocationSource.LOCAL_IP) Icons.Rounded.Public else Icons.Rounded.MyLocation,
                        contentDescription = null,
                        tint = OrbitStyle.beaconBlue,
                        modifier = Modifier.size(22.dp)
                    )
                }

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(3.dp)
                ) {
                    Text(
                        text = snapshot?.localizedRegionName ?: L10n.tr("location.pin_title"),
                        color = Color.White,
                        fontSize = 19.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        Text(
                            text = snapshot?.source?.badgeText ?: viewModel.userLocationMode.displayName,
                            color = OrbitStyle.beaconBlue,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium
                        )
                        if (snapshot != null) {
                            Text("·", color = OrbitStyle.muted, fontSize = 12.sp)
                            val updatedText = DateTimeFormatter.ofLocalizedTime(FormatStyle.MEDIUM)
                                .withLocale(languageManager.effectiveLocale)
                                .withZone(ZoneId.systemDefault())
                                .format(Instant.ofEpochMilli(snapshot.updatedAtMillis))
                            Text(
                                text = L10n.tr("billing.updated_at", updatedText),
                                color = OrbitStyle.muted,
                                fontSize = 12.sp,
                                fontFamily = FontFamily.Monospace
                            )
                        }
                    }
                }

                OrbitIconButton(
                    icon = Icons.Rounded.Close,
                    contentDescriptionText = L10n.tr("common.close"),
                    onClick = onDismiss
                )
            }

            // Source Mode Switcher
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    LocationSourceTile(
                        mode = UserLocationMode.DEVICE_GPS,
                        selected = viewModel.userLocationMode == UserLocationMode.DEVICE_GPS,
                        onClick = {
                            HapticService.selection(view)
                            onRequestGPSMode(true)
                        },
                        modifier = Modifier.weight(1f)
                    )
                    LocationSourceTile(
                        mode = UserLocationMode.LOCAL_IP,
                        selected = viewModel.userLocationMode == UserLocationMode.LOCAL_IP,
                        onClick = {
                            HapticService.selection(view)
                            viewModel.setUserLocationMode(UserLocationMode.LOCAL_IP, focusOnGlobe = true)
                        },
                        modifier = Modifier.weight(1f)
                    )
                }

                if (viewModel.userLocationMode != UserLocationMode.OFF) {
                    OrbitActionButton(
                        onClick = {
                            HapticService.light(view)
                            if (viewModel.userLocationMode == UserLocationMode.DEVICE_GPS) {
                                onRequestGPSMode(true)
                            } else {
                                scope.launch { viewModel.refreshUserLocation(focusOnGlobe = true) }
                            }
                        },
                        enabled = !viewModel.isLocatingUser
                    ) {
                        if (viewModel.isLocatingUser) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(16.dp),
                                strokeWidth = 2.dp,
                                color = OrbitStyle.ink
                            )
                        } else {
                            Icon(
                                imageVector = Icons.Rounded.Refresh,
                                contentDescription = null,
                                modifier = Modifier.size(17.dp)
                            )
                        }
                        Spacer(Modifier.width(8.dp))
                        Text(
                            text = L10n.tr(if (viewModel.isLocatingUser) "location.locating" else "location.refresh_btn"),
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 14.sp
                        )
                    }
                }
            }

            // Error panel
            val errorMsg = viewModel.userLocationError
            if (errorMsg != null) {
                OrbitPanel {
                    Row(
                        verticalAlignment = Alignment.Top,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Warning,
                            contentDescription = null,
                            tint = OrbitStyle.warning,
                            modifier = Modifier.size(17.dp)
                        )
                        Text(
                            text = errorMsg,
                            color = OrbitStyle.warning,
                            fontSize = 13.sp,
                            lineHeight = 18.sp
                        )
                    }
                    if (viewModel.isUserLocationPermissionDenied) {
                        Spacer(Modifier.height(10.dp))
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            OrbitActionButton(
                                onClick = {
                                    HapticService.selection(view)
                                    viewModel.setUserLocationMode(UserLocationMode.LOCAL_IP, focusOnGlobe = true)
                                },
                                primary = false,
                                compact = true
                            ) {
                                Text(L10n.tr("location.switch_to_ip"), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                            }
                            TextButton(onClick = {
                                val intent = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS).apply {
                                    data = Uri.fromParts("package", context.packageName, null)
                                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                                }
                                runCatching { context.startActivity(intent) }
                            }) {
                                Text(L10n.tr("location.open_settings"), color = OrbitStyle.muted, fontSize = 13.sp)
                            }
                        }
                    }
                }
            }

            // Snapshot Details
            if (snapshot != null) {
                OrbitPanel {
                    OrbitHeading(title = L10n.tr("location.details_title"), icon = Icons.Rounded.PinDrop)
                    Spacer(Modifier.height(12.dp))
                    LocInfoRow(L10n.tr("location.coordinates"), snapshot.formattedCoordinate)

                    val ip = snapshot.ipAddress
                    if (!ip.isNullOrEmpty()) {
                        HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clickable {
                                    copyTextToClipboard(context, "Public IP", ip)
                                    HapticService.success(view)
                                    viewModel.showToast(
                                        L10n.tr("toast.copied_ip", ip),
                                        icon = ToastIcon.COPY,
                                        tint = OrbitStyle.accent
                                    )
                                },
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text(L10n.tr("location.public_ip"), color = OrbitStyle.muted, fontSize = 14.sp)
                            Spacer(Modifier.weight(1f))
                            Text(
                                text = ip,
                                color = Color.White,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = FontFamily.Monospace
                            )
                            Spacer(Modifier.width(8.dp))
                            Icon(
                                imageVector = Icons.Rounded.ContentCopy,
                                contentDescription = L10n.tr("common.copy"),
                                tint = OrbitStyle.accent,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }

                    val isp = snapshot.isp
                    if (!isp.isNullOrEmpty()) {
                        HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)
                        LocInfoRow(L10n.tr("location.network_isp"), isp)
                    }

                    val acc = snapshot.accuracyMeters
                    if (acc != null) {
                        HorizontalDivider(modifier = Modifier.padding(vertical = 10.dp), color = OrbitStyle.line)
                        val formattedAcc = if (acc >= 1000.0) {
                            String.format(Locale.US, "±%.1f km", acc / 1000.0)
                        } else {
                            String.format(Locale.US, "±%d m", acc.roundToInt())
                        }
                        LocInfoRow(L10n.tr("location.accuracy"), formattedAcc)
                    }
                }

                // Nearest server card
                val nearest = snapshot.nearestServer(viewModel.servers)
                if (nearest != null) {
                    val (server, distanceKm) = nearest
                    OrbitPanel(
                        modifier = Modifier.clickable {
                            HapticService.light(view)
                            onDismiss()
                            viewModel.focusOnServer(server, openDetail = true)
                        }
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(12.dp)
                        ) {
                            ProviderIcon(provider = server.provider, size = 40.dp)
                            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                                Text(L10n.tr("location.nearest_server"), color = OrbitStyle.muted, fontSize = 12.sp)
                                Text(
                                    text = server.name,
                                    color = Color.White,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            Text(
                                text = L10n.tr("location.distance_km", distanceKm.roundToInt()),
                                color = OrbitStyle.accent,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                fontFamily = FontFamily.Monospace
                            )
                            Icon(
                                imageVector = Icons.Rounded.ChevronRight,
                                contentDescription = null,
                                tint = OrbitStyle.muted,
                                modifier = Modifier.size(18.dp)
                            )
                        }
                    }
                }
            }

            if (viewModel.userLocationMode != UserLocationMode.OFF) {
                TextButton(
                    onClick = {
                        HapticService.light(view)
                        viewModel.setUserLocationMode(UserLocationMode.OFF)
                        onDismiss()
                    },
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(min = 46.dp)
                ) {
                    Icon(
                        imageVector = Icons.Rounded.LocationOff,
                        contentDescription = null,
                        tint = OrbitStyle.muted,
                        modifier = Modifier.size(17.dp)
                    )
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = L10n.tr("location.hide_action"),
                        color = OrbitStyle.muted,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }

        ToastBannerHost(
            item = viewModel.toastItem,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 8.dp, start = 18.dp, end = 18.dp)
        )
    }
}

@Composable
private fun LocationSourceTile(
    mode: UserLocationMode,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier
) {
    val shape = RoundedCornerShape(14.dp)
    Row(
        modifier = modifier
            .height(44.dp)
            .clip(shape)
            .background(if (selected) OrbitStyle.beaconBlue else OrbitStyle.panel)
            .border(1.dp, if (selected) Color.Transparent else OrbitStyle.line, shape)
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.Center
    ) {
        Icon(
            imageVector = if (mode == UserLocationMode.DEVICE_GPS) Icons.Rounded.MyLocation else Icons.Rounded.Public,
            contentDescription = null,
            tint = if (selected) OrbitStyle.ink else Color.White,
            modifier = Modifier.size(16.dp)
        )
        Spacer(Modifier.width(6.dp))
        Text(
            text = mode.displayName,
            color = if (selected) OrbitStyle.ink else Color.White,
            fontSize = 13.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
    }
}

@Composable
private fun LocInfoRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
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
