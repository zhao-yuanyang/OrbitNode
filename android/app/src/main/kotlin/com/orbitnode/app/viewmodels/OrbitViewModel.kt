package com.orbitnode.app.viewmodels

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.graphics.Color
import com.orbitnode.app.globe.GlobeCamera
import com.orbitnode.app.globe.GlobeDetail
import com.orbitnode.app.globe.GlobeFlight
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.ProbeRecord
import com.orbitnode.app.models.ProbeState
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.DeviceLocationProviding
import com.orbitnode.app.services.IPGeoLocating
import com.orbitnode.app.services.IPGeoLocationResult
import com.orbitnode.app.services.IPGeoLocationService
import com.orbitnode.app.services.InMemoryKeyValueStore
import com.orbitnode.app.services.KeyValueStore
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.SampleServers
import com.orbitnode.app.services.ServerStorageService
import com.orbitnode.app.services.TCPProbeService
import com.orbitnode.app.services.TCPProbing
import com.orbitnode.app.services.UserLocationException
import com.orbitnode.app.services.UserLocationMode
import com.orbitnode.app.services.UserLocationSnapshot
import com.orbitnode.app.services.UserLocationSource
import com.orbitnode.app.ui.theme.OrbitStyle
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import java.util.UUID

enum class ImportMode(val rawValue: String) {
    APPEND("append"),
    REPLACE("replace");

    val displayName: String
        get() = when (this) {
            APPEND -> L10n.tr("settings.import_append")
            REPLACE -> L10n.tr("settings.import_replace")
        }
}

enum class ToastIcon {
    CHECK, WARNING, ERROR, INFO, COPY, CLIPBOARD, SPARKLES, GLOBE, TRASH, LOCATION, RADAR, DOWNLOAD, CLOUD
}

data class ToastItem(
    val id: String = UUID.randomUUID().toString(),
    val message: String,
    val icon: ToastIcon = ToastIcon.CHECK,
    val tint: Color = OrbitStyle.accent
)

enum class DrawerPosition(val level: Int) {
    COMPACT(0),
    PREVIEW(1),
    EXPANDED(2);

    companion object {
        fun fromLevel(level: Int): DrawerPosition? = entries.firstOrNull { it.level == level }
    }
}

class OrbitViewModel(
    private val storageService: ServerStorageService,
    private val probeService: TCPProbing = TCPProbeService(),
    private val geoLocator: IPGeoLocating = IPGeoLocationService(),
    private val deviceLocationProvider: DeviceLocationProviding? = null,
    private val keyValueStore: KeyValueStore = InMemoryKeyValueStore(),
    private val scope: CoroutineScope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate),
    private val cameraStorageKey: String = DEFAULT_CAMERA_STORAGE_KEY
) {
    private val json = Json { ignoreUnknownKeys = true }

    var servers by mutableStateOf<List<ServerNode>>(emptyList())
        private set

    var probeRecords by mutableStateOf<Map<String, ProbeRecord>>(emptyMap())
        private set

    var selectedProviderFilter by mutableStateOf<CloudProvider?>(null)

    var globeCamera by mutableStateOf(GlobeCamera.DEFAULT)
        private set

    var cameraFlight by mutableStateOf<GlobeFlight?>(null)
        private set

    var presentedDetail by mutableStateOf<GlobeDetail?>(null)

    var isProbingAll by mutableStateOf(false)
        private set

    var isRelocatingAll by mutableStateOf(false)
        private set

    var relocatingServerIDs by mutableStateOf<Set<String>>(emptySet())
        private set

    private var editorLookups by mutableIntStateOf(0)

    var drawerPosition by mutableStateOf(DrawerPosition.PREVIEW)

    var toastItem by mutableStateOf<ToastItem?>(null)

    // User location state
    var userLocationMode by mutableStateOf(UserLocationMode.OFF)
        private set

    var userLocation by mutableStateOf<UserLocationSnapshot?>(null)
        private set

    var isLocatingUser by mutableStateOf(false)
        private set

    var userLocationError by mutableStateOf<String?>(null)

    var isUserLocationPermissionDenied by mutableStateOf(false)

    private var latestObservedCamera: GlobeCamera? = null
    private var cameraSaveJob: Job? = null
    private var globalProbeJob: Job? = null
    private val singleProbeJobs = mutableMapOf<String, Job>()
    private var userLocationJob: Job? = null
    private var userLocationGeneration: Long = 0L
    private var toastDismissJob: Job? = null

    init {
        val loaded = storageService.loadInitialServers()
        servers = loaded

        val savedMode = UserLocationMode.fromRawValue(keyValueStore.getString(DEFAULT_USER_LOCATION_MODE_KEY))
        if (savedMode != null) {
            userLocationMode = savedMode
            if (savedMode != UserLocationMode.OFF) {
                loadUserLocation()?.takeIf { it.isValid }?.let { userLocation = it }
            }
        }

        val savedCam = loadPersistedCamera()
        if (savedCam != null) {
            latestObservedCamera = savedCam
            globeCamera = savedCam
        } else {
            val overview = GlobeCamera.makeOverviewCamera(loaded)
            latestObservedCamera = overview
            globeCamera = overview
        }
    }

    // MARK: - Computed Properties

    val hasPendingActivity: Boolean
        get() = isProbingAll || singleProbeJobs.isNotEmpty() || isLocatingUser ||
            isRelocatingAll || relocatingServerIDs.isNotEmpty() || editorLookups > 0

    val filteredServers: List<ServerNode>
        get() {
            val filter = selectedProviderFilter ?: return servers
            return servers.filter { it.provider == filter }
        }

    val totalCount: Int get() = servers.size
    val onlineCount: Int get() = servers.count { probeState(it.id).isOnline }
    val offlineCount: Int get() = servers.count { probeState(it.id).isOffline }
    val expiringSoonCount: Int get() = servers.count { it.isRenewalExpiringSoon() }
    val sampleServerCount: Int get() = servers.count { it.isSample }
    val hasSampleServers: Boolean get() = sampleServerCount > 0

    val selectedServerId: String?
        get() = ((cameraFlight?.detail ?: presentedDetail) as? GlobeDetail.Server)?.serverId

    fun count(provider: CloudProvider): Int = servers.count { it.provider == provider }
    fun probeRecord(serverId: String): ProbeRecord = probeRecords[serverId] ?: ProbeRecord.INITIAL
    fun probeState(serverId: String): ProbeState = probeRecord(serverId).state

    // MARK: - Camera Control

    fun onLiveCameraChanged(camera: GlobeCamera) {
        if (!camera.isValid) return
        globeCamera = camera
        latestObservedCamera = camera
    }

    fun recordObservedCamera(camera: GlobeCamera, persistImmediately: Boolean = false) {
        if (!camera.isValid) return
        globeCamera = camera
        latestObservedCamera = camera
        cameraSaveJob?.cancel()
        if (persistImmediately) {
            savePersistedCamera(camera)
        } else {
            cameraSaveJob = scope.launch {
                delay(350)
                flushObservedCamera()
            }
        }
    }

    fun flushObservedCamera() {
        cameraSaveJob?.cancel()
        cameraSaveJob = null
        latestObservedCamera?.takeIf { it.isValid }?.let { savePersistedCamera(it) }
    }

    private fun savePersistedCamera(camera: GlobeCamera) {
        runCatching {
            keyValueStore.putString(cameraStorageKey, json.encodeToString(camera))
        }
    }

    private fun loadPersistedCamera(): GlobeCamera? {
        val raw = keyValueStore.getString(cameraStorageKey) ?: return null
        return runCatching {
            json.decodeFromString(GlobeCamera.serializer(), raw)
        }.getOrNull()?.takeIf { it.isValid }
    }

    fun focusOnServer(server: ServerNode, openDetail: Boolean = true) {
        val target = GlobeCamera(
            latitude = server.latitude,
            longitude = server.longitude,
            distance = 3_400_000.0,
            heading = 0.0,
            pitch = 36.0
        )
        fly(target, durationSec = 0.90, detail = if (openDetail) GlobeDetail.Server(server.id) else null)
        drawerPosition = DrawerPosition.COMPACT
    }

    fun resetGlobeCamera(viewportAspectRatio: Double = 393.0 / 852.0) {
        val targets = filteredServers.ifEmpty { servers }
        val target = GlobeCamera.makeOverviewCamera(targets, viewportAspectRatio)
        fly(target, durationSec = 1.05, detail = null)
    }

    fun focusOnUserLocation(openDetail: Boolean = false) {
        val loc = userLocation ?: return
        val target = GlobeCamera(
            latitude = loc.latitude,
            longitude = loc.longitude,
            distance = 4_200_000.0,
            heading = 0.0,
            pitch = 32.0
        )
        fly(target, durationSec = 0.88, detail = if (openDetail) GlobeDetail.UserLocation else null)
        drawerPosition = DrawerPosition.COMPACT
    }

    private fun fly(camera: GlobeCamera, durationSec: Double, detail: GlobeDetail?) {
        val resolvedDetail = if (detail == presentedDetail) null else detail
        cameraFlight = GlobeFlight(target = camera, durationSec = durationSec, detail = resolvedDetail)
    }

    fun finishFlight(flight: GlobeFlight, presentDetails: Boolean = true) {
        if (cameraFlight?.id != flight.id) return
        if (presentDetails && flight.detail != null) {
            presentedDetail = flight.detail
        }
        cameraFlight = null
    }

    private fun clearServerSelection() {
        if (cameraFlight?.detail is GlobeDetail.Server) cameraFlight = null
        if (presentedDetail is GlobeDetail.Server) presentedDetail = null
    }

    // MARK: - User Location (Device GPS / Local Public IP)

    fun setUserLocationMode(mode: UserLocationMode, focusOnGlobe: Boolean = false, autoRefresh: Boolean = true) {
        userLocationJob?.cancel()
        userLocationJob = null
        userLocationGeneration += 1
        userLocationMode = mode
        keyValueStore.putString(DEFAULT_USER_LOCATION_MODE_KEY, mode.rawValue)
        userLocationError = null
        isUserLocationPermissionDenied = false

        if (mode == UserLocationMode.OFF) {
            isLocatingUser = false
            userLocation = null
            keyValueStore.remove(DEFAULT_USER_LOCATION_SNAPSHOT_KEY)
            return
        }

        if (!autoRefresh) return
        userLocationJob = scope.launch {
            refreshUserLocation(focusOnGlobe = focusOnGlobe, showSuccessToast = true)
        }
    }

    suspend fun refreshUserLocationIfNeeded(maxAgeMs: Long = 900_000L) {
        if (userLocationMode == UserLocationMode.OFF || isLocatingUser) return
        val existing = userLocation
        val expectedSource = if (userLocationMode == UserLocationMode.DEVICE_GPS) {
            UserLocationSource.DEVICE_GPS
        } else {
            UserLocationSource.LOCAL_IP
        }
        if (existing != null &&
            existing.source == expectedSource &&
            System.currentTimeMillis() - existing.updatedAtMillis < maxAgeMs
        ) {
            return
        }
        refreshUserLocation(focusOnGlobe = false, showSuccessToast = false)
    }

    suspend fun refreshUserLocation(focusOnGlobe: Boolean = false, showSuccessToast: Boolean = true) {
        val activeMode = userLocationMode
        if (activeMode == UserLocationMode.OFF) return

        userLocationGeneration += 1
        val generation = userLocationGeneration
        isLocatingUser = true
        userLocationError = null
        isUserLocationPermissionDenied = false

        try {
            val snapshot = when (activeMode) {
                UserLocationMode.OFF -> return
                UserLocationMode.DEVICE_GPS -> {
                    val provider = deviceLocationProvider ?: throw UserLocationException.ServicesDisabled()
                    provider.requestCurrentLocation()
                }
                UserLocationMode.LOCAL_IP -> {
                    val geo = geoLocator.locateCurrentDeviceIP()
                    UserLocationSnapshot(
                        latitude = geo.latitude,
                        longitude = geo.longitude,
                        regionName = RegionPreset.localizeRegionName(geo.displayRegionName),
                        source = UserLocationSource.LOCAL_IP,
                        ipAddress = geo.resolvedIP.ifEmpty { null },
                        isp = geo.isp,
                        accuracyMeters = null,
                        updatedAtMillis = System.currentTimeMillis()
                    )
                }
            }

            if (userLocationGeneration != generation || userLocationMode != activeMode) return
            userLocation = snapshot
            saveUserLocation(snapshot)
            if (focusOnGlobe) {
                focusOnUserLocation(openDetail = false)
            }
            if (showSuccessToast) {
                showToast(
                    L10n.tr("location.toast.updated", snapshot.localizedRegionName),
                    icon = ToastIcon.LOCATION,
                    tint = OrbitStyle.accent
                )
            }
        } catch (_: CancellationException) {
            return
        } catch (err: UserLocationException) {
            if (userLocationGeneration != generation || userLocationMode != activeMode) return
            if (err is UserLocationException.PermissionDenied) {
                isUserLocationPermissionDenied = true
            }
            userLocationError = err.message
            if (showSuccessToast) {
                showToast(err.message ?: "Location error", icon = ToastIcon.WARNING, tint = OrbitStyle.warning)
            }
        } catch (err: Exception) {
            if (userLocationGeneration != generation || userLocationMode != activeMode) return
            userLocationError = err.message
            if (showSuccessToast) {
                showToast(err.message ?: "Location error", icon = ToastIcon.WARNING, tint = OrbitStyle.warning)
            }
        } finally {
            if (userLocationGeneration == generation) {
                isLocatingUser = false
            }
        }
    }

    private fun saveUserLocation(snapshot: UserLocationSnapshot) {
        runCatching {
            keyValueStore.putString(DEFAULT_USER_LOCATION_SNAPSHOT_KEY, json.encodeToString(snapshot))
        }
    }

    private fun loadUserLocation(): UserLocationSnapshot? {
        val raw = keyValueStore.getString(DEFAULT_USER_LOCATION_SNAPSHOT_KEY) ?: return null
        return runCatching { json.decodeFromString(UserLocationSnapshot.serializer(), raw) }.getOrNull()
    }

    // MARK: - TCP Probing

    fun probeAllServers() {
        if (servers.isEmpty()) {
            showToast(L10n.tr("toast.no_servers_probe"), icon = ToastIcon.WARNING, tint = OrbitStyle.warning)
            return
        }

        globalProbeJob?.cancel()
        singleProbeJobs.values.forEach { it.cancel() }
        singleProbeJobs.clear()

        val snapshot = servers
        isProbingAll = true
        val initialMap = probeRecords.toMutableMap()
        for (node in snapshot) {
            initialMap[node.id] = ProbeRecord(ProbeState.Probing, initialMap[node.id]?.checkedAtMillis)
        }
        probeRecords = initialMap

        globalProbeJob = scope.launch {
            coroutineScope {
                snapshot.map { node ->
                    async {
                        val result = probeService.probe(node.ipAddress, node.port, TCPProbeService.DEFAULT_TIMEOUT_MS)
                        probeRecords = probeRecords + (node.id to ProbeRecord(result, System.currentTimeMillis()))
                    }
                }.awaitAll()
            }
            isProbingAll = false
            showToast(
                L10n.tr("toast.probe_all_done", onlineCount, totalCount),
                icon = ToastIcon.RADAR,
                tint = OrbitStyle.accent
            )
        }
    }

    fun probeServer(server: ServerNode) {
        singleProbeJobs[server.id]?.cancel()
        probeRecords = probeRecords + (server.id to ProbeRecord(ProbeState.Probing, probeRecords[server.id]?.checkedAtMillis))

        singleProbeJobs[server.id] = scope.launch {
            try {
                val state = probeService.probe(server.ipAddress, server.port, TCPProbeService.DEFAULT_TIMEOUT_MS)
                probeRecords = probeRecords + (server.id to ProbeRecord(state, System.currentTimeMillis()))
                when (state) {
                    is ProbeState.Online -> showToast(
                        L10n.tr("toast.server_online", server.name, state.latencyMs),
                        icon = ToastIcon.CHECK,
                        tint = state.statusColor
                    )
                    is ProbeState.Offline -> showToast(
                        L10n.tr("toast.server_offline", server.name),
                        icon = ToastIcon.ERROR,
                        tint = state.statusColor
                    )
                    else -> Unit
                }
            } finally {
                singleProbeJobs.remove(server.id)
            }
        }
    }

    // MARK: - Server CRUD

    fun addServer(server: ServerNode) {
        servers = servers + server
        persistServers()
        showToast(L10n.tr("toast.added_node", server.name))
        focusOnServer(server, openDetail = false)
        probeServer(server)
    }

    fun updateServer(updated: ServerNode) {
        val index = servers.indexOfFirst { it.id == updated.id }
        if (index < 0) return
        val old = servers[index]
        val copy = servers.toMutableList()
        copy[index] = updated
        servers = copy
        if (old.ipAddress != updated.ipAddress || old.port != updated.port) {
            probeRecords = probeRecords + (updated.id to ProbeRecord.INITIAL)
        }
        persistServers()
        showToast(L10n.tr("toast.updated_node", updated.name))
    }

    fun deleteServer(id: String) {
        val index = servers.indexOfFirst { it.id == id }
        if (index < 0) return
        val removed = servers[index]
        servers = servers.filterNot { it.id == id }
        singleProbeJobs.remove(id)?.cancel()
        probeRecords = probeRecords - id
        if (selectedServerId == id) clearServerSelection()
        persistServers()
        showToast(L10n.tr("toast.deleted_node", removed.name), icon = ToastIcon.TRASH, tint = OrbitStyle.warning)
    }

    // MARK: - Sample Servers

    fun clearSampleServers() {
        val removedIds = servers.filter { it.isSample }.map { it.id }.toSet()
        if (removedIds.isEmpty()) {
            showToast(L10n.tr("toast.no_samples"), icon = ToastIcon.INFO, tint = OrbitStyle.muted)
            return
        }
        servers = servers.filterNot { it.isSample }
        for (id in removedIds) {
            singleProbeJobs.remove(id)?.cancel()
        }
        probeRecords = probeRecords - removedIds
        if (selectedServerId != null && selectedServerId in removedIds) {
            clearServerSelection()
        }
        persistServers()
        showToast(L10n.tr("toast.cleared_samples", removedIds.size), icon = ToastIcon.SPARKLES, tint = OrbitStyle.accent)
    }

    fun restoreSampleServers() {
        val nonSample = servers.filterNot { it.isSample }
        val samples = SampleServers.makeDefault()
        servers = nonSample + samples
        persistServers()
        resetGlobeCamera()
        showToast(L10n.tr("toast.restored_samples", samples.size), icon = ToastIcon.GLOBE, tint = OrbitStyle.accent)
    }

    // MARK: - JSON Backup & Import

    fun exportServersJSON(): String = runCatching { storageService.exportJSON(servers) }.getOrDefault("[]")

    fun previewImportJSON(rawText: String): Result<List<ServerNode>> =
        runCatching { storageService.parseImportJSON(rawText) }

    fun applyImportedServers(incoming: List<ServerNode>, mode: ImportMode) {
        when (mode) {
            ImportMode.REPLACE -> {
                globalProbeJob?.cancel()
                isProbingAll = false
                singleProbeJobs.values.forEach { it.cancel() }
                singleProbeJobs.clear()
                probeRecords = emptyMap()
                clearServerSelection()
                servers = incoming
            }
            ImportMode.APPEND -> {
                val existingIds = servers.map { it.id }.toMutableSet()
                val deduped = incoming.map { node ->
                    if (node.id in existingIds) {
                        val freshId = UUID.randomUUID().toString()
                        existingIds.add(freshId)
                        node.copy(id = freshId)
                    } else {
                        existingIds.add(node.id)
                        node
                    }
                }
                servers = servers + deduped
            }
        }
        persistServers()
        resetGlobeCamera()
        showToast(
            if (mode == ImportMode.REPLACE) L10n.tr("toast.imported_replace", incoming.size)
            else L10n.tr("toast.imported_append", incoming.size),
            icon = ToastIcon.DOWNLOAD,
            tint = OrbitStyle.accent
        )
    }

    /**
     * Smart merge preserving user-customized port, price (when incoming is 0), and renewalDate (when incoming is null).
     */
    fun mergeSyncedServers(incoming: List<ServerNode>, provider: CloudProvider): Pair<Int, Int> {
        var added = 0
        var updated = 0
        val mutable = servers.toMutableList()

        for (node in incoming) {
            val existingIndex = CloudBillingViewModel.findMatchingIndex(node, mutable)
            if (existingIndex != null) {
                val current = mutable[existingIndex]
                val merged = node.copy(
                    id = current.id,
                    port = current.port,
                    renewalDateMillis = node.renewalDateMillis ?: current.renewalDateMillis,
                    price = if (node.price <= 0.0 && current.price > 0.0) current.price else node.price,
                    currency = if (node.price <= 0.0 && current.price > 0.0) current.currency else node.currency,
                    billingCycle = if (node.price <= 0.0 && current.price > 0.0) current.billingCycle else node.billingCycle
                )
                mutable[existingIndex] = merged
                updated += 1
            } else {
                mutable.add(node)
                added += 1
            }
        }

        servers = mutable
        persistServers()
        resetGlobeCamera()
        showToast(
            L10n.tr("toast.synced_provider", provider.displayName, added, updated),
            icon = ToastIcon.CLOUD,
            tint = provider.tintColor
        )
        return added to updated
    }

    val estimatedLocalMonthlySpendByCurrency: List<Pair<BillingCurrency, Double>>
        get() {
            val totals = mutableMapOf<BillingCurrency, Double>()
            for (node in servers) {
                if (node.billingCycle == BillingCycle.FREE_TIER || node.price <= 0.0) continue
                val monthlyEq = when (node.billingCycle) {
                    BillingCycle.MONTHLY -> node.price
                    BillingCycle.QUARTERLY -> node.price / 3.0
                    BillingCycle.YEARLY -> node.price / 12.0
                    BillingCycle.PAY_AS_YOU_GO -> node.price
                    BillingCycle.FREE_TIER -> 0.0
                }
                totals[node.currency] = (totals[node.currency] ?: 0.0) + monthlyEq
            }
            return totals.entries.map { it.key to it.value }.sortedBy { it.first.rawValue }
        }

    // MARK: - IP Geolocation Calibration

    fun makeServerForm(server: ServerNode? = null): ServerFormViewModel =
        ServerFormViewModel(server = server, geoLocator = geoLocator) { locating ->
            editorLookups += if (locating) 1 else -1
        }

    suspend fun relocateServerByIP(server: ServerNode) {
        if (server.id in relocatingServerIDs) return
        relocatingServerIDs = relocatingServerIDs + server.id
        try {
            val geo = geoLocator.locate(server.ipAddress)
            val index = servers.indexOfFirst { it.id == server.id }
            if (index < 0) return
            val localizedRegion = RegionPreset.localizeRegionName(geo.displayRegionName)
            val copy = servers.toMutableList()
            copy[index] = copy[index].copy(
                latitude = geo.latitude,
                longitude = geo.longitude,
                regionName = localizedRegion
            )
            servers = copy
            persistServers()
            focusOnServer(copy[index], openDetail = selectedServerId == server.id)
            showToast(L10n.tr("toast.relocated_one", localizedRegion), icon = ToastIcon.LOCATION, tint = OrbitStyle.accent)
        } catch (e: CancellationException) {
            throw e
        } catch (e: Exception) {
            showToast(e.message ?: "Location failed", icon = ToastIcon.ERROR, tint = OrbitStyle.critical)
        } finally {
            relocatingServerIDs = relocatingServerIDs - server.id
        }
    }

    suspend fun relocateAllServersByIP() {
        if (isRelocatingAll) return
        if (servers.isEmpty()) {
            showToast(L10n.tr("toast.no_servers_relocate"), icon = ToastIcon.WARNING, tint = OrbitStyle.warning)
            return
        }

        isRelocatingAll = true
        try {
            val snapshot = servers
            val resolvedMap = mutableMapOf<String, IPGeoLocationResult>()
            coroutineScope {
                snapshot.map { node ->
                    async {
                        val res = runCatching { geoLocator.locate(node.ipAddress) }.getOrNull()
                        if (res != null) node.id to res else null
                    }
                }.awaitAll().filterNotNull().forEach { (id, geo) ->
                    resolvedMap[id] = geo
                }
            }

            if (resolvedMap.isEmpty()) {
                showToast(L10n.tr("toast.relocate_none_found"), icon = ToastIcon.WARNING, tint = OrbitStyle.warning)
                return
            }

            servers = servers.map { node ->
                val geo = resolvedMap[node.id]
                if (geo != null) {
                    node.copy(
                        latitude = geo.latitude,
                        longitude = geo.longitude,
                        regionName = RegionPreset.localizeRegionName(geo.displayRegionName)
                    )
                } else {
                    node
                }
            }
            persistServers()
            resetGlobeCamera()
            showToast(
                L10n.tr("toast.relocated_all", resolvedMap.size, snapshot.size),
                icon = ToastIcon.LOCATION,
                tint = OrbitStyle.accent
            )
        } finally {
            isRelocatingAll = false
        }
    }

    // MARK: - Toasts & Persistence

    fun showToast(
        message: String,
        icon: ToastIcon = ToastIcon.CHECK,
        tint: Color = OrbitStyle.accent
    ) {
        toastDismissJob?.cancel()
        toastItem = ToastItem(message = message, icon = icon, tint = tint)
        toastDismissJob = scope.launch {
            delay(2_200)
            toastItem = null
        }
    }

    private fun persistServers() {
        runCatching { storageService.saveServers(servers) }.onFailure { err ->
            showToast(L10n.tr("toast.save_failed", err.message ?: "IO error"), icon = ToastIcon.ERROR, tint = OrbitStyle.critical)
        }
    }

    companion object {
        const val DEFAULT_CAMERA_STORAGE_KEY = "com.orbitnode.lastGlobeCamera"
        const val DEFAULT_USER_LOCATION_MODE_KEY = "com.orbitnode.userLocationMode"
        const val DEFAULT_USER_LOCATION_SNAPSHOT_KEY = "com.orbitnode.userLocationSnapshot"
    }
}
