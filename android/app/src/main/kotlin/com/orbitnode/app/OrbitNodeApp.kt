package com.orbitnode.app

import android.app.Application
import android.provider.Settings
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewModelScope
import androidx.lifecycle.viewmodel.compose.viewModel
import com.orbitnode.app.services.AndroidDeviceLocationService
import com.orbitnode.app.services.AndroidKeystoreService
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.services.ServerStorageService
import com.orbitnode.app.services.SharedPreferencesStore
import com.orbitnode.app.ui.components.LaunchSplashOverlay
import com.orbitnode.app.ui.screens.MainGlobeScreen
import com.orbitnode.app.ui.theme.OrbitNodeTheme
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.OrbitViewModel
import java.io.File

/**
 * Retained application-level state container for OrbitNode Android.
 * Survives configuration changes cleanly and flushes persisted globe camera on lifecycle pause/stop.
 */
class OrbitAppStore(application: Application) : AndroidViewModel(application) {
    val keyValueStore = SharedPreferencesStore(application)
    val languageManager = LanguageManager(keyValueStore)
    val storageService = ServerStorageService(
        file = File(File(application.filesDir, "OrbitNode"), "servers.json"),
        keyValueStore = keyValueStore
    )
    val secretStore = AndroidKeystoreService(application)
    val deviceLocationService = AndroidDeviceLocationService(application)

    val orbitViewModel = OrbitViewModel(
        storageService = storageService,
        deviceLocationProvider = deviceLocationService,
        keyValueStore = keyValueStore,
        scope = viewModelScope
    )

    val billingViewModel = CloudBillingViewModel(
        secretStore = secretStore,
        keyValueStore = keyValueStore
    )

    var hasCompletedColdLaunch by mutableStateOf(false)
}

@Composable
fun OrbitNodeApp(
    appStore: OrbitAppStore = viewModel()
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current

    val reduceMotion = remember(context) {
        runCatching {
            Settings.Global.getFloat(
                context.contentResolver,
                Settings.Global.ANIMATOR_DURATION_SCALE,
                1f
            ) == 0f
        }.getOrDefault(false)
    }

    var markBounds by remember { mutableStateOf<Rect?>(null) }

    // Persist last globe camera whenever the activity moves to background
    DisposableEffect(lifecycleOwner, appStore) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_PAUSE || event == Lifecycle.Event.ON_STOP) {
                appStore.orbitViewModel.flushObservedCamera()
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
        }
    }

    val isLaunching = !appStore.hasCompletedColdLaunch

    OrbitNodeTheme {
        Box(modifier = Modifier.fillMaxSize()) {
            MainGlobeScreen(
                orbitViewModel = appStore.orbitViewModel,
                billingViewModel = appStore.billingViewModel,
                languageManager = appStore.languageManager,
                isLaunching = isLaunching && !reduceMotion,
                reduceMotion = reduceMotion,
                onMarkBoundsChanged = { rect ->
                    if (rect.width > 0f && rect.height > 0f) {
                        markBounds = rect
                    }
                }
            )

            if (isLaunching) {
                LaunchSplashOverlay(
                    destinationRect = markBounds,
                    reduceMotion = reduceMotion,
                    onFinished = { appStore.hasCompletedColdLaunch = true }
                )
            }
        }
    }
}
