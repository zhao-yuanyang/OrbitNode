package com.orbitnode.app.ui.screens

import android.Manifest
import android.content.pm.PackageManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import com.orbitnode.app.globe.GlobeDetail
import com.orbitnode.app.globe.OrbitGlobeView
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.services.UserLocationMode
import com.orbitnode.app.ui.components.DrawerLayout
import com.orbitnode.app.ui.components.ProviderIcon
import com.orbitnode.app.ui.components.ServerDrawer
import com.orbitnode.app.ui.components.ToastBannerHost
import com.orbitnode.app.ui.components.TopStatusBar
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.DrawerPosition
import com.orbitnode.app.viewmodels.OrbitViewModel
import com.orbitnode.app.viewmodels.ServerFormViewModel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MainGlobeScreen(
    orbitViewModel: OrbitViewModel,
    billingViewModel: CloudBillingViewModel,
    languageManager: LanguageManager,
    isLaunching: Boolean,
    reduceMotion: Boolean,
    onMarkBoundsChanged: (Rect) -> Unit
) {
    // Observe language live across the root HUD
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current
    val density = LocalDensity.current
    val scope = rememberCoroutineScope()

    // Full-screen modal navigation states
    var addServerForm by remember { mutableStateOf<ServerFormViewModel?>(null) }
    var editServerForm by remember { mutableStateOf<ServerFormViewModel?>(null) }
    var showBilling by remember { mutableStateOf(false) }
    var showSettings by remember { mutableStateOf(false) }
    var showCredentials by remember { mutableStateOf(false) }
    var credentialsProvider by remember { mutableStateOf(CloudProvider.AWS) }
    var showGuide by remember { mutableStateOf(false) }
    var guideProvider by remember { mutableStateOf(CloudProvider.AWS) }
    var showLocationChooser by remember { mutableStateOf(false) }
    var pendingGPSFocus by remember { mutableStateOf(true) }

    val locationPermissionLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.RequestMultiplePermissions()
    ) { _ ->
        // Even if denied, invoke setUserLocationMode so ViewModel surfaces permission guidance & Settings shortcut cleanly
        orbitViewModel.setUserLocationMode(
            mode = UserLocationMode.DEVICE_GPS,
            focusOnGlobe = pendingGPSFocus,
            autoRefresh = true
        )
    }

    fun requestGPSMode(focusOnGlobe: Boolean) {
        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        if (fine || coarse) {
            orbitViewModel.setUserLocationMode(UserLocationMode.DEVICE_GPS, focusOnGlobe = focusOnGlobe)
        } else {
            pendingGPSFocus = focusOnGlobe
            locationPermissionLauncher.launch(
                arrayOf(
                    Manifest.permission.ACCESS_COARSE_LOCATION,
                    Manifest.permission.ACCESS_FINE_LOCATION
                )
            )
        }
    }

    // Delayed passive user-location refresh after cold launch settles (matches iOS v1.1.1)
    LaunchedEffect(Unit) {
        delay(950)
        orbitViewModel.refreshUserLocationIfNeeded()
    }

    val navBottomDp = WindowInsets.navigationBars.asPaddingValues().calculateBottomPadding().value
    val isAnyFullscreenModalOpen = addServerForm != null || editServerForm != null ||
        showBilling || showSettings || showCredentials || showGuide

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
    ) {
        val screenWidthDp = maxWidth.value.coerceAtLeast(320f)
        val screenHeightDp = maxHeight.value.coerceAtLeast(480f)
        val viewportAspectRatio = (screenWidthDp / screenHeightDp).toDouble()

        val drawerLayout = DrawerLayout(
            height = screenHeightDp,
            bottom = navBottomDp,
            largeText = density.fontScale > 1.25f,
            serverCount = orbitViewModel.filteredServers.size
        )

        // 1. Native OpenGL ES 3.0 3D Satellite Globe with synchronized Compose pins
        OrbitGlobeView(
            camera = orbitViewModel.globeCamera,
            activeFlight = orbitViewModel.cameraFlight,
            reduceMotion = reduceMotion,
            servers = orbitViewModel.filteredServers,
            probeStateFor = { id -> orbitViewModel.probeState(id) },
            selectedServerId = orbitViewModel.selectedServerId,
            userLocation = if (orbitViewModel.userLocationMode != UserLocationMode.OFF) {
                orbitViewModel.userLocation
            } else {
                null
            },
            onServerTap = { server ->
                HapticService.light(view)
                orbitViewModel.focusOnServer(server, openDetail = true)
            },
            onUserLocationTap = {
                HapticService.light(view)
                orbitViewModel.focusOnUserLocation(openDetail = true)
            },
            onCameraChanged = { cam -> orbitViewModel.onLiveCameraChanged(cam) },
            onCameraSettled = { cam -> orbitViewModel.recordObservedCamera(cam) },
            onFlightFinished = { flight -> orbitViewModel.finishFlight(flight, presentDetails = true) },
            modifier = Modifier.fillMaxSize()
        )

        // 2. Top scrim & HUD Status Bar + Secondary Controls
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .align(Alignment.TopCenter)
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(
                        Brush.verticalGradient(
                            colorStops = arrayOf(
                                0.0f to OrbitStyle.ink.copy(alpha = 0.94f),
                                0.62f to OrbitStyle.ink.copy(alpha = 0.66f),
                                1.0f to Color.Transparent
                            )
                        )
                    )
                    .statusBarsPadding()
                    .padding(horizontal = 16.dp)
                    .padding(top = 8.dp, bottom = 14.dp)
            ) {
                TopStatusBar(
                    onlineCount = orbitViewModel.onlineCount,
                    totalCount = orbitViewModel.totalCount,
                    expiringSoonCount = orbitViewModel.expiringSoonCount,
                    isProbingAll = orbitViewModel.isProbingAll,
                    isLoading = orbitViewModel.hasPendingActivity ||
                        billingViewModel.isRefreshingAny ||
                        billingViewModel.syncingProvider != null,
                    isLaunching = isLaunching,
                    reduceMotion = reduceMotion,
                    onMarkBoundsChanged = onMarkBoundsChanged,
                    onProbeAll = { orbitViewModel.probeAllServers() },
                    onOpenBilling = { showBilling = true },
                    onOpenSettings = { showSettings = true }
                )
            }

            // Second HUD row: active filter pill (left) + right-hand vertical map action strip
            val showFloatingMapActions = orbitViewModel.drawerPosition != DrawerPosition.EXPANDED &&
                orbitViewModel.presentedDetail == null

            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp),
                verticalAlignment = Alignment.Top
            ) {
                val activeFilter = orbitViewModel.selectedProviderFilter
                if (activeFilter != null) {
                    Row(
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(OrbitStyle.panel.copy(alpha = 0.86f))
                            .border(1.dp, activeFilter.tintColor.copy(alpha = 0.45f), CircleShape)
                            .clickable(role = Role.Button) {
                                HapticService.light(view)
                                orbitViewModel.selectedProviderFilter = null
                            }
                            .padding(horizontal = 12.dp, vertical = 7.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        ProviderIcon(provider = activeFilter, size = 14.dp)
                        Text(
                            text = activeFilter.displayName,
                            color = Color.White,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                        Icon(
                            imageVector = Icons.Rounded.Close,
                            contentDescription = L10n.tr("common.close"),
                            tint = OrbitStyle.muted,
                            modifier = Modifier.size(14.dp)
                        )
                    }
                }

                Spacer(modifier = Modifier.weight(1f))

                AnimatedVisibility(
                    visible = showFloatingMapActions,
                    enter = fadeIn(),
                    exit = fadeOut()
                ) {
                    MapActionStrip(
                        userLocationMode = orbitViewModel.userLocationMode,
                        isLocatingUser = orbitViewModel.isLocatingUser,
                        onLocationTap = {
                            HapticService.light(view)
                            when {
                                orbitViewModel.userLocationMode == UserLocationMode.OFF -> {
                                    showLocationChooser = true
                                }
                                orbitViewModel.userLocation != null -> {
                                    orbitViewModel.focusOnUserLocation(openDetail = true)
                                }
                                orbitViewModel.userLocationMode == UserLocationMode.DEVICE_GPS -> {
                                    requestGPSMode(focusOnGlobe = true)
                                }
                                else -> {
                                    scope.launch {
                                        orbitViewModel.refreshUserLocation(focusOnGlobe = true, showSuccessToast = true)
                                    }
                                }
                            }
                        },
                        onResetGlobeTap = {
                            HapticService.light(view)
                            orbitViewModel.resetGlobeCamera(viewportAspectRatio)
                        }
                    )
                }
            }
        }

        // 3. Toast Banner (when no modal/sheet overlays the globe)
        if (!isAnyFullscreenModalOpen && orbitViewModel.presentedDetail == null) {
            ToastBannerHost(
                item = orbitViewModel.toastItem,
                modifier = Modifier
                    .align(Alignment.TopCenter)
                    .statusBarsPadding()
                    .padding(top = 66.dp, start = 20.dp, end = 20.dp)
            )
        }

        // 4. 3-Detent Server Drawer
        ServerDrawer(
            viewModel = orbitViewModel,
            layout = drawerLayout,
            reduceMotion = reduceMotion,
            onAddServer = {
                addServerForm = orbitViewModel.makeServerForm(null)
            },
            modifier = Modifier.align(Alignment.BottomCenter)
        )
    }

    // 5. Detail Bottom Sheets (Server Detail / User Location Detail)
    val detail = orbitViewModel.presentedDetail
    if (detail != null) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = false)
        ModalBottomSheet(
            onDismissRequest = { orbitViewModel.presentedDetail = null },
            sheetState = sheetState,
            containerColor = OrbitStyle.ink,
            contentColor = Color.White,
            dragHandle = {
                Box(
                    modifier = Modifier
                        .padding(top = 10.dp, bottom = 6.dp)
                        .width(38.dp)
                        .height(4.dp)
                        .clip(CircleShape)
                        .background(Color.White.copy(alpha = 0.28f))
                )
            }
        ) {
            when (detail) {
                is GlobeDetail.Server -> {
                    ServerDetailSheetContent(
                        serverId = detail.serverId,
                        viewModel = orbitViewModel,
                        languageManager = languageManager,
                        onEditServer = { server ->
                            editServerForm = orbitViewModel.makeServerForm(server)
                        },
                        onDismiss = { orbitViewModel.presentedDetail = null }
                    )
                }
                is GlobeDetail.UserLocation -> {
                    UserLocationSheetContent(
                        viewModel = orbitViewModel,
                        languageManager = languageManager,
                        onRequestGPSMode = { focus -> requestGPSMode(focus) },
                        onDismiss = { orbitViewModel.presentedDetail = null }
                    )
                }
            }
        }
    }

    // 6. Location Mode Chooser AlertDialog (when user taps My Location while mode == OFF)
    if (showLocationChooser) {
        AlertDialog(
            onDismissRequest = { showLocationChooser = false },
            containerColor = OrbitStyle.panel,
            titleContentColor = Color.White,
            textContentColor = OrbitStyle.muted,
            title = { Text(L10n.tr("location.chooser.title"), fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(L10n.tr("location.chooser.message"), fontSize = 13.sp, lineHeight = 19.sp)
                    Spacer(modifier = Modifier.height(2.dp))
                    LocationChoiceButton(
                        title = L10n.tr("location.chooser.gps"),
                        tint = OrbitStyle.beaconBlue,
                        onClick = {
                            showLocationChooser = false
                            requestGPSMode(focusOnGlobe = true)
                        }
                    )
                    LocationChoiceButton(
                        title = L10n.tr("location.chooser.ip"),
                        tint = OrbitStyle.accent,
                        onClick = {
                            showLocationChooser = false
                            orbitViewModel.setUserLocationMode(UserLocationMode.LOCAL_IP, focusOnGlobe = true)
                        }
                    )
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { showLocationChooser = false }) {
                    Text(L10n.tr("common.cancel"), color = OrbitStyle.muted)
                }
            }
        )
    }

    // 7. Stacked Full-Screen Modals (order preserves natural z-stacking: Editor/Billing/Settings -> Credentials -> API Guide)
    val fullscreenDialogProps = DialogProperties(
        usePlatformDefaultWidth = false,
        decorFitsSystemWindows = false
    )

    addServerForm?.let { form ->
        Dialog(
            onDismissRequest = { addServerForm = null },
            properties = fullscreenDialogProps
        ) {
            ServerEditorScreen(
                formViewModel = form,
                billingViewModel = billingViewModel,
                languageManager = languageManager,
                onOpenCredentials = { provider ->
                    credentialsProvider = provider
                    showCredentials = true
                },
                onSave = { node ->
                    orbitViewModel.addServer(node)
                    addServerForm = null
                },
                onDismiss = { addServerForm = null }
            )
        }
    }

    editServerForm?.let { form ->
        Dialog(
            onDismissRequest = { editServerForm = null },
            properties = fullscreenDialogProps
        ) {
            ServerEditorScreen(
                formViewModel = form,
                billingViewModel = null,
                languageManager = languageManager,
                onSave = { updated ->
                    orbitViewModel.updateServer(updated)
                    editServerForm = null
                },
                onDismiss = { editServerForm = null }
            )
        }
    }

    if (showSettings) {
        Dialog(
            onDismissRequest = { showSettings = false },
            properties = fullscreenDialogProps
        ) {
            SettingsScreen(
                viewModel = orbitViewModel,
                billingViewModel = billingViewModel,
                languageManager = languageManager,
                onRequestGPSMode = { focus -> requestGPSMode(focus) },
                onOpenBilling = { showBilling = true },
                onOpenCredentials = {
                    credentialsProvider = CloudProvider.AWS
                    showCredentials = true
                },
                onOpenGuide = {
                    guideProvider = CloudProvider.AWS
                    showGuide = true
                },
                onDismiss = { showSettings = false }
            )
        }
    }

    if (showBilling) {
        Dialog(
            onDismissRequest = { showBilling = false },
            properties = fullscreenDialogProps
        ) {
            BillingDashboardScreen(
                orbitViewModel = orbitViewModel,
                billingViewModel = billingViewModel,
                languageManager = languageManager,
                onOpenCredentials = { provider ->
                    credentialsProvider = provider
                    showCredentials = true
                },
                onOpenGuide = { provider ->
                    guideProvider = provider
                    showGuide = true
                },
                onDismiss = { showBilling = false }
            )
        }
    }

    if (showCredentials) {
        Dialog(
            onDismissRequest = { showCredentials = false },
            properties = fullscreenDialogProps
        ) {
            CloudCredentialsScreen(
                billingViewModel = billingViewModel,
                languageManager = languageManager,
                initialProvider = credentialsProvider,
                onOpenGuide = { provider ->
                    guideProvider = provider
                    showGuide = true
                },
                onDismiss = { showCredentials = false }
            )
        }
    }

    if (showGuide) {
        Dialog(
            onDismissRequest = { showGuide = false },
            properties = fullscreenDialogProps
        ) {
            CloudAPIGuideScreen(
                languageManager = languageManager,
                initialProvider = guideProvider,
                onDismiss = { showGuide = false }
            )
        }
    }
}

@Composable
private fun MapActionStrip(
    userLocationMode: UserLocationMode,
    isLocatingUser: Boolean,
    onLocationTap: () -> Unit,
    onResetGlobeTap: () -> Unit
) {
    Column(
        modifier = Modifier
            .clip(CircleShape)
            .background(OrbitStyle.panel.copy(alpha = 0.78f))
            .border(1.dp, OrbitStyle.line, CircleShape)
            .padding(vertical = 3.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        val locLabel = L10n.tr("hud.a11y.my_location")
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .clickable(role = Role.Button, onClick = onLocationTap)
                .semantics { contentDescription = locLabel },
            contentAlignment = Alignment.Center
        ) {
            if (isLocatingUser) {
                CircularProgressIndicator(
                    modifier = Modifier.size(18.dp),
                    strokeWidth = 2.dp,
                    color = OrbitStyle.beaconBlue
                )
            } else {
                Icon(
                    imageVector = Icons.Rounded.MyLocation,
                    contentDescription = null,
                    tint = if (userLocationMode == UserLocationMode.OFF) {
                        Color.White.copy(alpha = 0.88f)
                    } else {
                        OrbitStyle.beaconBlue
                    },
                    modifier = Modifier.size(20.dp)
                )
            }
        }

        Box(
            modifier = Modifier
                .width(18.dp)
                .height(1.dp)
                .background(OrbitStyle.line)
        )

        val fitLabel = L10n.tr("hud.a11y.fit_all")
        Box(
            modifier = Modifier
                .size(44.dp)
                .clip(CircleShape)
                .clickable(role = Role.Button, onClick = onResetGlobeTap)
                .semantics { contentDescription = fitLabel },
            contentAlignment = Alignment.Center
        ) {
            Icon(
                imageVector = Icons.Rounded.Public,
                contentDescription = null,
                tint = Color.White.copy(alpha = 0.92f),
                modifier = Modifier.size(20.dp)
            )
        }
    }
}

@Composable
private fun LocationChoiceButton(
    title: String,
    tint: Color,
    onClick: () -> Unit
) {
    val shape = RoundedCornerShape(12.dp)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(tint.copy(alpha = 0.14f))
            .border(1.dp, tint.copy(alpha = 0.35f), shape)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 12.dp)
    ) {
        Text(
            text = title,
            color = tint,
            fontSize = 14.sp,
            fontWeight = FontWeight.SemiBold
        )
    }
}
