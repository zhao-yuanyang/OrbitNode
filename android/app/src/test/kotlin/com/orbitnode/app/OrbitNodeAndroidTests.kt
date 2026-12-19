package com.orbitnode.app

import androidx.compose.ui.geometry.Rect
import com.orbitnode.app.globe.GlobeCamera
import com.orbitnode.app.globe.GlobeDetail
import com.orbitnode.app.globe.GlobeFlight
import com.orbitnode.app.globe.GlobeMath
import com.orbitnode.app.models.AWSBillingSummary
import com.orbitnode.app.models.AWSCredentials
import com.orbitnode.app.models.AliyunCredentials
import com.orbitnode.app.models.AzureBillingLineItem
import com.orbitnode.app.models.AzureBillingSummary
import com.orbitnode.app.models.AzureCloudEnvironment
import com.orbitnode.app.models.AzureCredentials
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.DigitalOceanBillingSummary
import com.orbitnode.app.models.GCPBillingConfig
import com.orbitnode.app.models.GCPBillingSummary
import com.orbitnode.app.models.GCPServiceAccountKey
import com.orbitnode.app.models.ProbeState
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.AWSClient
import com.orbitnode.app.services.AWSService
import com.orbitnode.app.services.AliyunService
import com.orbitnode.app.services.AppLanguage
import com.orbitnode.app.services.AzureClient
import com.orbitnode.app.services.AzureService
import com.orbitnode.app.services.DeviceLocationProviding
import com.orbitnode.app.services.DigitalOceanClient
import com.orbitnode.app.services.DigitalOceanService
import com.orbitnode.app.services.GCPBillingClient
import com.orbitnode.app.services.GCPBillingService
import com.orbitnode.app.services.GCPComputeService
import com.orbitnode.app.services.HttpRequestSpec
import com.orbitnode.app.services.HttpResponseData
import com.orbitnode.app.services.HttpTransport
import com.orbitnode.app.services.IPGeoLocating
import com.orbitnode.app.services.IPGeoLocationException
import com.orbitnode.app.services.IPGeoLocationResult
import com.orbitnode.app.services.IPGeoLocationService
import com.orbitnode.app.services.InMemoryKeyValueStore
import com.orbitnode.app.services.InMemorySecretStore
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.SampleServers
import com.orbitnode.app.services.ServerStorageService
import com.orbitnode.app.services.TCPProbing
import com.orbitnode.app.services.UserLocationException
import com.orbitnode.app.services.UserLocationMode
import com.orbitnode.app.services.UserLocationSnapshot
import com.orbitnode.app.services.UserLocationSource
import com.orbitnode.app.services.VultrService
import com.orbitnode.app.ui.components.DrawerLayout
import com.orbitnode.app.ui.components.LaunchFrame
import com.orbitnode.app.ui.components.PinAnchorMetrics
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.DrawerPosition
import com.orbitnode.app.viewmodels.FormBuildResult
import com.orbitnode.app.viewmodels.ImportMode
import com.orbitnode.app.viewmodels.OrbitViewModel
import com.orbitnode.app.viewmodels.ServerFormValidationError
import com.orbitnode.app.viewmodels.ServerFormViewModel
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.async
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.fail
import org.junit.Test
import java.io.File
import java.nio.file.Files
import java.security.KeyPairGenerator
import java.security.Signature
import java.time.Instant
import java.time.ZoneOffset
import java.time.ZonedDateTime
import java.util.Base64
import java.util.concurrent.atomic.AtomicInteger
import kotlin.math.abs

class OrbitNodeAndroidTests {

    private fun withLanguage(lang: AppLanguage, block: () -> Unit) {
        val original = L10n.currentLanguage
        try {
            L10n.currentLanguage = lang
            block()
        } finally {
            L10n.currentLanguage = original
        }
    }

    private fun makeTempStorage(): Pair<ServerStorageService, File> {
        val dir = Files.createTempDirectory("orbitnode-android-tests").toFile()
        val file = File(dir, "servers.json")
        val kv = InMemoryKeyValueStore()
        return ServerStorageService(file = file, keyValueStore = kv, seededKey = "seeded") to dir
    }

    // MARK: - Renewal, Storage & JSON Import Tests

    @Test
    fun testRenewalExpiringSoonBoundary() = withLanguage(AppLanguage.ZH_HANS) {
        val zone = ZoneOffset.UTC
        val ref = ZonedDateTime.of(2026, 12, 16, 12, 0, 0, 0, zone)
        val refMillis = ref.toInstant().toEpochMilli()

        fun makeNode(daysOffset: Long): ServerNode = ServerNode(
            name = "Test",
            provider = CloudProvider.GCP,
            regionName = "Tokyo",
            latitude = 35.67,
            longitude = 139.65,
            ipAddress = "1.1.1.1",
            renewalDateMillis = ref.plusDays(daysOffset).toInstant().toEpochMilli()
        )

        assertTrue(makeNode(-2).isRenewalExpiringSoon(refMillis, zone))
        assertEquals("已逾期 2 天", makeNode(-2).renewalCountdownText(refMillis, zone))

        assertTrue(makeNode(0).isRenewalExpiringSoon(refMillis, zone))
        assertEquals("今日到期", makeNode(0).renewalCountdownText(refMillis, zone))

        assertTrue(makeNode(7).isRenewalExpiringSoon(refMillis, zone))
        assertEquals("剩余 7 天", makeNode(7).renewalCountdownText(refMillis, zone))

        assertFalse(makeNode(8).isRenewalExpiringSoon(refMillis, zone))
        assertEquals("剩余 8 天", makeNode(8).renewalCountdownText(refMillis, zone))
    }

    @Test
    fun testFirstLaunchSeedsSampleServersAndPersistsAfterClearing() {
        val (storage, dir) = makeTempStorage()
        try {
            val initial = storage.loadInitialServers()
            assertEquals(4, initial.size)
            assertTrue(initial.all { it.isSample })

            storage.saveServers(emptyList())
            val afterClear = storage.loadInitialServers()
            assertTrue(afterClear.isEmpty())
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun testFlexibleJSONImportSupportsMarkdownFencesAndDigitalOcean() {
        val (storage, dir) = makeTempStorage()
        try {
            val aiGenerated = """
                ```json
                [
                  {
                    "name": "SG Edge",
                    "provider": "Google Cloud",
                    "regionName": "新加坡",
                    "latitude": 1.3521,
                    "longitude": 103.8198,
                    "ipAddress": "8.8.8.8",
                    "billingCycle": "monthly",
                    "currency": "$",
                    "price": 5,
                    "renewalDate": "2027-01-10"
                  },
                  {
                    "name": "DO NYC",
                    "provider": "digital ocean",
                    "regionName": "DigitalOcean NYC3 纽约",
                    "latitude": 40.7128,
                    "longitude": -74.0060,
                    "ipAddress": "142.93.1.10"
                  }
                ]
                ```
            """.trimIndent()

            val imported = storage.parseImportJSON(aiGenerated)
            assertEquals(2, imported.size)
            assertEquals(CloudProvider.GCP, imported[0].provider)
            withLanguage(AppLanguage.ZH_HANS) {
                assertEquals("$5/月", imported[0].formattedPrice)
            }
            withLanguage(AppLanguage.ENGLISH) {
                assertEquals("$5/mo", imported[0].formattedPrice)
            }
            assertEquals(CloudProvider.DIGITAL_OCEAN, imported[1].provider)
            assertEquals(22, imported[1].port)
            assertNotNull(imported[0].renewalDateMillis)
        } finally {
            dir.deleteRecursively()
        }
    }

    @Test
    fun testExportAndReimportRoundTripAndInvalidCoordinateRejection() {
        val (storage, dir) = makeTempStorage()
        try {
            val originals = SampleServers.makeDefault()
            val exported = storage.exportJSON(originals)
            val reimported = storage.parseImportJSON(exported)
            assertEquals(originals.size, reimported.size)
            assertEquals(originals.map { it.name }, reimported.map { it.name })
            assertEquals(originals.map { it.ipAddress }, reimported.map { it.ipAddress })

            val badJSON = """[{"name":"Bad Node","latitude":120.0,"longitude":10.0,"ipAddress":"1.1.1.1"}]"""
            try {
                storage.parseImportJSON(badJSON)
                fail("Expected exception for out-of-range latitude")
            } catch (_: Exception) {
                // Expected
            }
        } finally {
            dir.deleteRecursively()
        }
    }

    // MARK: - Form, Drawer, OrbitViewModel & LaunchFrame Tests

    @Test
    fun testServerFormValidationPresetAndIPGeoLocation() = runBlocking {
        withLanguage(AppLanguage.ENGLISH) {
            val form = ServerFormViewModel()
            assertEquals(FormBuildResult.Failure(ServerFormValidationError.EMPTY_NAME), form.buildServerNode())

            form.name = "My DO SGP"
            form.ipAddress = "128.199.10.20"
            form.portText = "443"
            val preset = RegionPreset.allPresets.first { it.id == "do-sgp1" }
            form.applyPreset(preset)

            assertEquals(CloudProvider.DIGITAL_OCEAN, form.provider)
            assertEquals(preset.localizedDisplayName, form.regionName)

            val built = form.buildServerNode()
            assertTrue(built is FormBuildResult.Success)
            val node = (built as FormBuildResult.Success).node
            assertEquals("My DO SGP", node.name)
            assertEquals(CloudProvider.DIGITAL_OCEAN, node.provider)
            assertEquals(443, node.port)
            assertEquals(preset.latitude, node.latitude, 0.001)
            assertEquals(preset.longitude, node.longitude, 0.001)
            assertFalse(node.isSample)
        }

        val mockGeo = object : IPGeoLocating {
            override suspend fun locate(hostOrIP: String): IPGeoLocationResult {
                if (hostOrIP == "45.76.10.20") {
                    return IPGeoLocationResult(hostOrIP, 35.6895, 139.6917, "Tokyo", "Tokyo", "Japan", "Vultr")
                }
                throw IPGeoLocationException.LookupFailed("not found")
            }

            override suspend fun locateCurrentDeviceIP(): IPGeoLocationResult =
                throw IPGeoLocationException.LookupFailed("noop")
        }

        val original = L10n.currentLanguage
        try {
            L10n.currentLanguage = AppLanguage.ENGLISH
            val geoForm = ServerFormViewModel(geoLocator = mockGeo)
            geoForm.name = "Tokyo Node"
            geoForm.ipAddress = "45.76.10.20"
            assertFalse(geoForm.hasCoordinatesFilled)
            assertTrue(geoForm.locateFromIPAddress())
            assertTrue(geoForm.hasCoordinatesFilled)
            assertEquals("Tokyo, Japan", geoForm.regionName)
            assertEquals("35.6895", geoForm.latitudeText)
            assertEquals("139.6917", geoForm.longitudeText)
        } finally {
            L10n.currentLanguage = original
        }
    }

    @Test
    fun testDrawerDetentsAndDragThresholds() {
        val regular = DrawerLayout(height = 810f, bottom = 34f, largeText = false, serverCount = 4)
        val small = DrawerLayout(height = 647f, bottom = 12f, largeText = false, serverCount = 4)
        val enlarged = DrawerLayout(height = 810f, bottom = 34f, largeText = true, serverCount = 4)
        val single = DrawerLayout(height = 810f, bottom = 34f, largeText = false, serverCount = 1)

        assertEquals(2f * regular.row, regular.preview - regular.compact, 0.001f)
        for (layout in listOf(regular, small, enlarged, single)) {
            assertEquals(layout.compact, layout.mapAttributionInset, 0.001f)
        }
        for (layout in listOf(small, enlarged, single)) {
            assertEquals(layout.row, layout.preview - layout.compact, 0.001f)
            assertTrue(layout.preview < layout.expanded)
            assertTrue(layout.expanded < layout.height)
        }
        assertEquals(DrawerPosition.PREVIEW, regular.target(DrawerPosition.COMPACT, -120f))
        assertEquals(DrawerPosition.EXPANDED, regular.target(DrawerPosition.PREVIEW, -120f))
        assertEquals(DrawerPosition.EXPANDED, regular.target(DrawerPosition.EXPANDED, -120f))
        assertEquals(DrawerPosition.PREVIEW, regular.target(DrawerPosition.EXPANDED, 120f))
        assertEquals(DrawerPosition.PREVIEW, regular.target(DrawerPosition.PREVIEW, 12f))
        assertEquals(DrawerPosition.COMPACT, regular.target(DrawerPosition.PREVIEW, 120f))
        assertEquals(DrawerPosition.COMPACT, regular.target(DrawerPosition.COMPACT, 120f))
    }

    @Test
    fun testOrbitViewModelSamplesFocusFilterAndPendingActivity() = runBlocking {
        val (storage, dir) = makeTempStorage()
        val testScope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        try {
            val mockProber = object : TCPProbing {
                override suspend fun probe(host: String, port: Int, timeoutMs: Int): ProbeState =
                    ProbeState.Online(25)
            }
            val vm = OrbitViewModel(
                storageService = storage,
                probeService = mockProber,
                keyValueStore = InMemoryKeyValueStore(),
                scope = testScope
            )
            assertEquals(4, vm.totalCount)
            assertEquals(4, vm.sampleServerCount)

            val custom = ServerNode(
                name = "User Custom VPS",
                provider = CloudProvider.VULTR,
                regionName = "东京",
                latitude = 35.6762,
                longitude = 139.6503,
                ipAddress = "203.0.113.5",
                port = 22,
                isSample = false
            )
            vm.addServer(custom)
            assertEquals(5, vm.totalCount)

            // Focus filtered server collapses drawer without losing filter
            vm.drawerPosition = DrawerPosition.EXPANDED
            vm.selectedProviderFilter = CloudProvider.GCP
            val gcpNode = vm.filteredServers.first()
            vm.focusOnServer(gcpNode)
            val flight1 = vm.cameraFlight
            assertNotNull(flight1)
            assertEquals(gcpNode.latitude, flight1!!.target.latitude, 0.0001)
            assertEquals(DrawerPosition.COMPACT, vm.drawerPosition)
            assertEquals(gcpNode.id, vm.selectedServerId)
            assertEquals(CloudProvider.GCP, vm.selectedProviderFilter)

            vm.finishFlight(flight1)
            assertEquals(GlobeDetail.Server(gcpNode.id), vm.presentedDetail)

            // Clear samples preserves user nodes
            vm.clearSampleServers()
            assertEquals(1, vm.totalCount)
            assertEquals("User Custom VPS", vm.servers.first().name)
            assertFalse(vm.hasSampleServers)

            // Overlapping lookups keep hasPendingActivity true until both finish
            val editorGate = CompletableDeferred<Unit>()
            val detailGate = CompletableDeferred<Unit>()
            val startedCount = AtomicInteger(0)
            val bothStarted = CompletableDeferred<Unit>()
            val pendingGeo = object : IPGeoLocating {
                override suspend fun locate(hostOrIP: String): IPGeoLocationResult {
                    if (startedCount.incrementAndGet() == 2) bothStarted.complete(Unit)
                    if (hostOrIP == "editor.example") editorGate.await() else detailGate.await()
                    throw IPGeoLocationException.LookupFailed("timeout")
                }

                override suspend fun locateCurrentDeviceIP(): IPGeoLocationResult =
                    throw IPGeoLocationException.LookupFailed("noop")
            }
            val vm2 = OrbitViewModel(
                storageService = storage,
                probeService = mockProber,
                geoLocator = pendingGeo,
                keyValueStore = InMemoryKeyValueStore(),
                scope = testScope
            )
            val node = vm2.servers.first()
            assertFalse(vm2.hasPendingActivity)
            val form = vm2.makeServerForm(node)
            form.ipAddress = "editor.example"

            val editorJob = async(Dispatchers.Default) { form.locateFromIPAddress() }
            val detailJob = async(Dispatchers.Default) { vm2.relocateServerByIP(node) }
            bothStarted.await()
            assertTrue(vm2.hasPendingActivity)
            assertTrue(node.id in vm2.relocatingServerIDs)

            detailJob.cancel()
            runCatching { detailJob.await() }
            assertTrue(vm2.relocatingServerIDs.isEmpty())
            assertTrue(vm2.hasPendingActivity)

            editorGate.complete(Unit)
            editorJob.await()
            assertFalse(vm2.hasPendingActivity)

            vm2.applyImportedServers(emptyList(), ImportMode.REPLACE)
            assertFalse(vm2.hasPendingActivity)
        } finally {
            testScope.cancel()
            dir.deleteRecursively()
        }
    }

    @Test
    fun testLaunchSplashPhasesAndReduceMotion() {
        assertTrue(LaunchFrame.DURATION_SEC < 0.95)
        assertTrue(LaunchFrame.REDUCED_DURATION_SEC < LaunchFrame.DURATION_SEC)

        val first = LaunchFrame(0.0, reduceMotion = false)
        assertEquals(0.0, first.orbit, 1e-6)
        assertEquals(0.0, first.sky, 1e-6)
        assertEquals(1.0, first.opacity, 1e-6)

        val mid = LaunchFrame(0.5, reduceMotion = false)
        assertEquals(1.0, mid.orbit, 1e-6)
        assertEquals(0.0, mid.flight, 1e-6)

        val last = LaunchFrame(1.0, reduceMotion = false)
        assertEquals(1.0, last.flight, 1e-6)
        assertEquals(0.0, last.opacity, 1e-6)

        val target = Rect(20f, 74.5f, 59f, 113.5f)
        val expectedLaunch = Rect(149f, 385f, 253f, 489f)
        assertEquals(expectedLaunch, mid.markRect(402f, 874f, 104f, target))
        assertEquals(target, last.markRect(402f, 874f, 104f, target))

        var prev = first
        var prevReducedOpacity = 1.0
        for (step in 0..100) {
            val p = step / 100.0
            val f = LaunchFrame(p, reduceMotion = false)
            assertTrue(f.orbit >= prev.orbit - 1e-9)
            assertTrue(f.flight >= prev.flight - 1e-9)
            assertTrue(f.opacity <= prev.opacity + 1e-9)
            if (f.flight > 0.0) assertEquals(1.0, f.orbit, 1e-6)
            prev = f

            val r = LaunchFrame(p, reduceMotion = true)
            assertEquals(0.0, r.orbit, 1e-6)
            assertEquals(0.0, r.flight, 1e-6)
            assertEquals(0.0, r.sky, 1e-6)
            assertTrue(r.opacity <= prevReducedOpacity + 1e-9)
            prevReducedOpacity = r.opacity
        }
        assertEquals(0.0, prevReducedOpacity, 1e-6)
    }

    // MARK: - 3D Globe Math, Flight, Overview Camera & Pin Anchor Tests

    @Test
    fun testGlobeFlightOverviewCameraAnd3DProjection() {
        // Cross-dateline shortest path
        assertEquals(239.0, GlobeFlight.nearestAngle(-121.0, 139.0), 1e-6)
        assertEquals(-221.0, GlobeFlight.nearestAngle(139.0, -121.0), 1e-6)
        assertEquals(360.0, GlobeFlight.nearestAngle(0.0, 355.0), 1e-6)
        assertEquals(20.0, GlobeFlight.nearestAngle(20.0, 30.0), 1e-6)

        val west = GlobeCamera(latitude = 45.0, longitude = -121.0, distance = 3_400_000.0)
        val east = GlobeCamera(latitude = 35.0, longitude = 139.0, distance = 4_200_000.0)
        assertTrue(GlobeFlight.peakDistance(west, east) > east.distance)
        assertEquals(west.distance, GlobeFlight.peakDistance(west, west), 1.0)
        assertEquals(GlobeCamera.DEFAULT.distance, GlobeFlight.peakDistance(west, GlobeCamera.DEFAULT), 1.0)

        val plainFlight = GlobeFlight(target = west, durationSec = 0.9, detail = null)
        assertEquals(west.latitude, plainFlight.framedTarget.latitude, 0.0001)
        val detailFlight = GlobeFlight(target = west, durationSec = 0.9, detail = GlobeDetail.UserLocation)
        assertTrue(detailFlight.framedTarget.latitude < west.latitude)
        assertEquals(west.longitude, detailFlight.framedTarget.longitude, 0.0001)

        // Exact dot-center anchors
        assertEquals(
            (PinAnchorMetrics.SERVER_DOT_FRAME_DP / 2f) / PinAnchorMetrics.SERVER_TOTAL_HEIGHT_DP,
            PinAnchorMetrics.SERVER_DOT_ANCHOR_Y,
            0.0001f
        )
        assertEquals(
            (PinAnchorMetrics.USER_DOT_FRAME_DP / 2f) / PinAnchorMetrics.USER_TOTAL_HEIGHT_DP,
            PinAnchorMetrics.USER_DOT_ANCHOR_Y,
            0.0001f
        )

        // 3D GlobeMath projection & back-hemisphere horizon culling
        val camTokyo = GlobeCamera(latitude = 35.6762, longitude = 139.6503, distance = 12_000_000.0, pitch = 0.0)
        val matrices = GlobeMath.buildCameraMatrices(camTokyo, 1080, 2400)
        val tokyoProj = GlobeMath.projectToScreen(35.6762, 139.6503, matrices, 1080, 2400)
        assertTrue("Camera target must be visible", tokyoProj.visible)
        assertEquals(540f, tokyoProj.xPx, 6f)
        assertEquals(1200f, tokyoProj.yPx, 6f)
        assertTrue(tokyoProj.horizonAlpha > 0.9f)

        // Antipode of Tokyo (-35.6762, -40.3497) must be culled behind the globe
        val antipodeProj = GlobeMath.projectToScreen(-35.6762, -40.3497, matrices, 1080, 2400)
        assertFalse("Antipode on far hemisphere must be hidden", antipodeProj.visible)

        // Web Mercator spherical tile mesh & visible frustum culling validity
        val visibleTiles = GlobeMath.visibleTiles(z = 3, matrices = matrices, viewportWidthPx = 1080, viewportHeightPx = 2400)
        assertTrue("Visible tiles at z=3 should cull far hemisphere (1..63)", visibleTiles.size in 1 until 64)
        val (tileVerts, tileIdx) = GlobeMath.buildTileMesh(2, 1, 1, gridSteps = 4)
        assertEquals(5 * 5 * 5, tileVerts.size)
        assertEquals(4 * 4 * 6, tileIdx.size)

        // Spherical centroid overview camera (trans-Pacific, regional, Pacific rim, single, empty)
        val tokyo = ServerNode(name = "Tokyo", provider = CloudProvider.VULTR, regionName = "Tokyo", latitude = 35.6762, longitude = 139.6503, ipAddress = "45.76.1.1")
        val oregon = ServerNode(name = "Oregon", provider = CloudProvider.GCP, regionName = "Oregon", latitude = 45.5946, longitude = -121.1787, ipAddress = "34.82.1.1")
        val transPacific = GlobeCamera.makeOverviewCamera(listOf(tokyo, oregon))
        assertTrue(abs(transPacific.longitude) > 150.0)
        assertTrue(transPacific.distance > 25_000_000.0)
        assertTrue(transPacific.distance <= GlobeCamera.FULL_GLOBE_DISTANCE)

        val la = ServerNode(name = "LA", provider = CloudProvider.VULTR, regionName = "LA", latitude = 34.0522, longitude = -118.2437, ipAddress = "45.76.2.2")
        val regional = GlobeCamera.makeOverviewCamera(listOf(oregon, la))
        assertTrue(regional.distance < 20_000_000.0)
        assertTrue(regional.distance >= GlobeCamera.MIN_OVERVIEW_DISTANCE)

        val single = GlobeCamera.makeOverviewCamera(listOf(oregon))
        assertEquals(oregon.latitude, single.latitude, 0.001)
        assertEquals(10_000_000.0, single.distance, 1.0)

        val empty = GlobeCamera.makeOverviewCamera(emptyList())
        assertEquals(GlobeCamera.DEFAULT.latitude, empty.latitude, 0.001)
        assertEquals(GlobeCamera.DEFAULT.distance, empty.distance, 1.0)

        // Camera persistence across relaunch
        val (storage, dir) = makeTempStorage()
        val kv = InMemoryKeyValueStore()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        try {
            val vm1 = OrbitViewModel(storageService = storage, keyValueStore = kv, scope = scope, cameraStorageKey = "test.cam")
            val customCam = GlobeCamera(45.5946, -121.1787, 11_250_000.0, 18.5, 22.0)
            vm1.recordObservedCamera(customCam, persistImmediately = true)

            val vm2 = OrbitViewModel(storageService = storage, keyValueStore = kv, scope = scope, cameraStorageKey = "test.cam")
            assertEquals(45.5946, vm2.globeCamera.latitude, 0.0001)
            assertEquals(-121.1787, vm2.globeCamera.longitude, 0.0001)
            assertEquals(11_250_000.0, vm2.globeCamera.distance, 1.0)
            assertEquals(18.5, vm2.globeCamera.heading, 0.01)
            assertEquals(22.0, vm2.globeCamera.pitch, 0.01)
        } finally {
            scope.cancel()
            dir.deleteRecursively()
        }
    }

    // MARK: - User Location & IP GeoLocation Tests

    @Test
    fun testUserLocationHaversineModesFallbackAndPersistence() = runBlocking {
        val shanghai = UserLocationSnapshot(
            latitude = 31.2304,
            longitude = 121.4737,
            regionName = "Shanghai, 中国",
            source = UserLocationSource.DEVICE_GPS,
            accuracyMeters = 50.0
        )
        val tokyo = ServerNode(name = "Tokyo", provider = CloudProvider.VULTR, regionName = "Tokyo", latitude = 35.6762, longitude = 139.6503, ipAddress = "45.76.1.1")
        val oregon = ServerNode(name = "Oregon", provider = CloudProvider.GCP, regionName = "Oregon", latitude = 45.5946, longitude = -121.1787, ipAddress = "34.82.1.1")

        val kmToTokyo = shanghai.distanceKilometers(tokyo.latitude, tokyo.longitude)
        assertTrue(kmToTokyo in 1700.0..1820.0)
        assertEquals(tokyo.id, shanghai.nearestServer(listOf(oregon, tokyo))?.first?.id)

        withLanguage(AppLanguage.ZH_HANS) {
            assertEquals("新加坡", UserLocationSnapshot.formatPlacemarkRegion("Singapore", "Central Singapore", "Singapore", "SG"))
        }
        withLanguage(AppLanguage.ENGLISH) {
            assertEquals("Singapore", UserLocationSnapshot.formatPlacemarkRegion("Singapore", "Central Singapore", "Singapore", "SG"))
        }

        // Mock HTTP transport for self-IP fallback: ipinfo 429 -> api.ipapi.is 200
        val requests = mutableListOf<HttpRequestSpec>()
        val queue = ArrayDeque(
            listOf(
                HttpResponseData(429, "{}".toByteArray()),
                HttpResponseData(
                    200,
                    """{"ip":"203.0.113.88","company":{"name":"China Telecom"},"location":{"city":"Shanghai","state":"Shanghai","country":"China","latitude":31.2304,"longitude":121.4737}}""".toByteArray()
                )
            )
        )
        val mockTransport = object : HttpTransport {
            override suspend fun execute(request: HttpRequestSpec): HttpResponseData {
                requests.add(request)
                assertTrue("GeoIP requests must bypass cache", request.bypassCache)
                return queue.removeFirst()
            }
        }
        var gpsResult: Result<UserLocationSnapshot> = Result.failure(UserLocationException.PermissionDenied())
        val mockGPS = object : DeviceLocationProviding {
            override suspend fun requestCurrentLocation(): UserLocationSnapshot = gpsResult.getOrThrow()
        }

        val (storage, dir) = makeTempStorage()
        val kv = InMemoryKeyValueStore()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        val originalLang = L10n.currentLanguage
        try {
            L10n.currentLanguage = AppLanguage.ZH_HANS
            val locator = IPGeoLocationService(transport = mockTransport)
            val vm = OrbitViewModel(
                storageService = storage,
                geoLocator = locator,
                deviceLocationProvider = mockGPS,
                keyValueStore = kv,
                scope = scope
            )
            assertEquals(UserLocationMode.OFF, vm.userLocationMode)
            assertNull(vm.userLocation)

            vm.setUserLocationMode(UserLocationMode.LOCAL_IP, autoRefresh = false)
            vm.refreshUserLocation(focusOnGlobe = false, showSuccessToast = false)

            assertEquals(listOf("https://ipinfo.io/json", "https://api.ipapi.is/"), requests.map { it.url })
            assertEquals(UserLocationMode.LOCAL_IP, vm.userLocationMode)
            assertEquals(UserLocationSource.LOCAL_IP, vm.userLocation?.source)
            assertEquals("203.0.113.88", vm.userLocation?.ipAddress)
            assertEquals("Shanghai, 中国", vm.userLocation?.regionName)
            assertEquals("China Telecom", vm.userLocation?.isp)

            // Relaunch restores mode & snapshot
            val relaunched = OrbitViewModel(
                storageService = storage,
                geoLocator = locator,
                deviceLocationProvider = mockGPS,
                keyValueStore = kv,
                scope = scope
            )
            assertEquals(UserLocationMode.LOCAL_IP, relaunched.userLocationMode)
            assertEquals("203.0.113.88", relaunched.userLocation?.ipAddress)

            // GPS permission denied sets guidance flag
            vm.setUserLocationMode(UserLocationMode.DEVICE_GPS, autoRefresh = false)
            vm.refreshUserLocation(focusOnGlobe = false, showSuccessToast = false)
            assertTrue(vm.isUserLocationPermissionDenied)
            assertNotNull(vm.userLocationError)

            // GPS success updates snapshot
            gpsResult = Result.success(
                UserLocationSnapshot(35.6895, 139.6917, "Tokyo, 日本", UserLocationSource.DEVICE_GPS, accuracyMeters = 25.0)
            )
            vm.refreshUserLocation(focusOnGlobe = true, showSuccessToast = false)
            assertFalse(vm.isUserLocationPermissionDenied)
            assertNull(vm.userLocationError)
            assertEquals(UserLocationSource.DEVICE_GPS, vm.userLocation?.source)
            assertEquals(35.6895, vm.userLocation?.latitude ?: 0.0, 0.0001)

            // Turn off clears snapshot
            vm.setUserLocationMode(UserLocationMode.OFF)
            assertEquals(UserLocationMode.OFF, vm.userLocationMode)
            assertNull(vm.userLocation)
        } finally {
            L10n.currentLanguage = originalLang
            scope.cancel()
            dir.deleteRecursively()
        }
    }

    @Test
    fun testIPGeoLocationParsersSourcePriorityAndDeduplication() = runBlocking {
        assertTrue(IPGeoLocationService.isPrivateOrReservedIP("10.0.0.1"))
        assertTrue(IPGeoLocationService.isPrivateOrReservedIP("192.168.1.5"))
        assertTrue(IPGeoLocationService.isPrivateOrReservedIP("172.16.20.1"))
        assertTrue(IPGeoLocationService.isPrivateOrReservedIP("198.51.100.42"))
        assertTrue(IPGeoLocationService.isPrivateOrReservedIP("::1"))
        assertFalse(IPGeoLocationService.isPrivateOrReservedIP("8.8.8.8"))
        assertFalse(IPGeoLocationService.isPrivateOrReservedIP("34.82.10.20"))

        withLanguage(AppLanguage.ENGLISH) {
            val whois = IPGeoLocationService.parseIPWhoisResponse(
                """{"ip":"34.82.10.20","success":true,"country":"United States","region":"Oregon","city":"The Dalles","latitude":45.5945645,"longitude":-121.1786823,"connection":{"isp":"Google LLC"}}""",
                "34.82.10.20"
            )
            assertEquals("The Dalles, Oregon, United States", whois.displayRegionName)
            assertEquals("Google LLC", whois.isp)

            val ipinfo = IPGeoLocationService.parseIPInfoResponse(
                """{"ip":"34.82.10.20","city":"The Dalles","region":"Oregon","country":"US","loc":"45.5946,-121.1787","org":"AS396982 Google LLC"}""",
                "34.82.10.20"
            )
            assertEquals(45.5946, ipinfo.latitude, 0.0001)
            assertEquals(-121.1787, ipinfo.longitude, 0.0001)

            val ipapi = IPGeoLocationService.parseIPAPIIsResponse(
                """{"ip":"34.82.10.20","is_bogon":false,"location":{"country":"United States","country_code":"US","state":"Oregon","city":"The Dalles","latitude":45.5946,"longitude":-121.1787},"company":{"name":"Google LLC"}}""",
                "34.82.10.20"
            )
            assertEquals("The Dalles, Oregon, United States", ipapi.displayRegionName)

            val geojs = IPGeoLocationService.parseGeoJSResponse(
                """{"ip":"128.199.10.20","city":"Singapore","region":"Central Singapore","country":"Singapore","latitude":"1.2897","longitude":"103.8501","organization_name":"DigitalOcean, LLC"}""",
                "128.199.10.20"
            )
            assertEquals("Singapore", geojs.displayRegionName)

            try {
                IPGeoLocationService.parseIPWhoisResponse("""{"ip":"1.2.3.4","success":true,"latitude":0.0,"longitude":0.0}""", "1.2.3.4")
                fail("Null Island (0, 0) must be rejected")
            } catch (_: Exception) {
                // Expected
            }
        }

        // City-state deduplication vs distinct city & state (York, New York)
        val sg = IPGeoLocationService.parseIPInfoResponse("""{"city":"Singapore","region":"Central Singapore","country":"SG","loc":"1.29,103.85"}""", "128.199.10.20")
        val york = IPGeoLocationService.parseIPInfoResponse("""{"city":"York","region":"New York","country":"US","loc":"42.87,-77.89"}""", "1.1.1.1")
        withLanguage(AppLanguage.ZH_HANS) {
            assertEquals("新加坡", sg.displayRegionName)
            assertEquals("York, New York, 美国", york.displayRegionName)
        }
        withLanguage(AppLanguage.ENGLISH) {
            assertEquals("Singapore", sg.displayRegionName)
            assertEquals("York, New York, United States", york.displayRegionName)
        }

        // Strict 4-source priority order: ipinfo.io -> api.ipapi.is -> ipwho.is -> get.geojs.io
        val ip = "34.82.10.20"
        val visitedUrls = mutableListOf<String>()
        val responses = ArrayDeque(
            listOf(
                HttpResponseData(429, "{}".toByteArray()),
                HttpResponseData(200, """{"location":{"latitude":0,"longitude":0}}""".toByteArray()),
                HttpResponseData(200, """{"success":false}""".toByteArray()),
                HttpResponseData(200, """{"latitude":"45.6","longitude":"-121.2","city":"The Dalles"}""".toByteArray())
            )
        )
        val transport = object : HttpTransport {
            override suspend fun execute(request: HttpRequestSpec): HttpResponseData {
                visitedUrls.add(request.url)
                return responses.removeFirst()
            }
        }
        val locator = IPGeoLocationService(transport = transport)
        val fallback = locator.locate(ip)
        assertEquals("The Dalles", fallback.city)
        assertEquals(-121.2, fallback.longitude, 0.001)
        assertEquals(
            listOf(
                "https://ipinfo.io/$ip/json",
                "https://api.ipapi.is/?q=$ip",
                "https://ipwho.is/$ip",
                "https://get.geojs.io/v1/ip/geo/$ip.json"
            ),
            visitedUrls
        )
    }

    // MARK: - All 6 Cloud Provider Tests

    @Test
    fun testDigitalOceanBalanceDropletsAndSmartMerge() {
        val balanceJSON = """{"month_to_date_balance":"24.50","account_balance":"-10.00","month_to_date_usage":"14.50","generated_at":"2026-12-16T02:00:00Z"}"""
        val bal = DigitalOceanService.parseBalanceResponse(balanceJSON)
        assertEquals(14.50, bal.monthToDateUsage, 0.001)
        assertEquals(-10.00, bal.accountBalance, 0.001)
        assertNotNull(bal.generatedAtMillis)

        val dropletsJSON = """
            {
              "droplets": [{
                "id": 9876543,
                "name": "do-sgp-api",
                "memory": 2048,
                "vcpus": 2,
                "disk": 50,
                "status": "active",
                "tags": ["prod", "api"],
                "size_slug": "s-2vcpu-2gb",
                "image": {"distribution": "Ubuntu", "name": "24.04 x64"},
                "size": {"price_monthly": 18.0, "transfer": 3.0},
                "region": {"name": "Singapore 1", "slug": "sgp1"},
                "networks": {
                  "v4": [
                    {"ip_address": "10.130.0.2", "type": "private"},
                    {"ip_address": "128.199.10.20", "type": "public"}
                  ],
                  "v6": []
                }
              }]
            }
        """.trimIndent()
        val page = DigitalOceanService.parseDropletsPage(dropletsJSON)
        assertEquals(1, page.nodes.size)
        val node = page.nodes[0]
        assertEquals("do-sgp-api", node.name)
        assertEquals("128.199.10.20", node.ipAddress)
        assertEquals(2, node.cpuCores)
        assertEquals(2.0, node.memoryGB, 0.001)
        assertEquals(50, node.diskGB)
        assertEquals(3000, node.monthlyTrafficGB)
        assertEquals(18.0, node.price, 0.001)
        assertTrue(node.notes.contains("DO Droplet #9876543"))

        // Smart merge preserves custom port & renewalDate
        val (storage, dir) = makeTempStorage()
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Unconfined)
        try {
            val vm = OrbitViewModel(storageService = storage, keyValueStore = InMemoryKeyValueStore(), scope = scope)
            vm.clearSampleServers()
            val customRenewal = 1_800_000_000_000L
            val existing = ServerNode(
                name = "old-name",
                provider = CloudProvider.DIGITAL_OCEAN,
                regionName = "DigitalOcean SGP1 新加坡",
                latitude = 1.3521,
                longitude = 103.8198,
                ipAddress = "128.199.10.20",
                port = 2222,
                renewalDateMillis = customRenewal,
                notes = "DO Droplet #9876543 | 旧备注"
            )
            vm.addServer(existing)
            val syncedNew = ServerNode(
                name = "do-fra-worker",
                provider = CloudProvider.DIGITAL_OCEAN,
                regionName = "DigitalOcean FRA1 法兰克福",
                latitude = 50.1109,
                longitude = 8.6821,
                ipAddress = "164.92.1.5",
                notes = "DO Droplet #112233"
            )
            val (added, updated) = vm.mergeSyncedServers(listOf(node, syncedNew), CloudProvider.DIGITAL_OCEAN)
            assertEquals(1, added)
            assertEquals(1, updated)
            val merged = vm.servers.first { it.id == existing.id }
            assertEquals("do-sgp-api", merged.name)
            assertEquals(2222, merged.port)
            assertEquals(customRenewal, merged.renewalDateMillis)
        } finally {
            scope.cancel()
            dir.deleteRecursively()
        }
    }

    @Test
    fun testGCPRS256JWTSigningBigQueryAndComputeParsing() {
        // Dynamically generate a real 2048-bit RSA keypair and test PKCS#8 PEM -> RS256 JWT cryptographic verification
        val kpg = KeyPairGenerator.getInstance("RSA")
        kpg.initialize(2048)
        val kp = kpg.generateKeyPair()
        val pem = buildString {
            appendLine("-----BEGIN PRIVATE KEY-----")
            appendLine(Base64.getEncoder().encodeToString(kp.private.encoded))
            appendLine("-----END PRIVATE KEY-----")
        }

        val saKey = GCPServiceAccountKey(
            clientEmail = "billing-reader@demo-project.iam.gserviceaccount.com",
            privateKey = pem,
            projectId = "demo-project"
        )
        val jwt = GCPBillingService.makeSignedJWT(saKey)
        val parts = jwt.split(".")
        assertEquals(3, parts.size)

        val signingInput = "${parts[0]}.${parts[1]}".toByteArray(Charsets.UTF_8)
        val sigBytes = Base64.getUrlDecoder().decode(parts[2])
        val verifier = Signature.getInstance("SHA256withRSA")
        verifier.initVerify(kp.public)
        verifier.update(signingInput)
        assertTrue("RS256 JWT signature must cryptographically verify", verifier.verify(sigBytes))

        // BigQuery table validation & response parsing
        val cleaned = GCPBillingService.sanitizeAndValidateTableFQN("`my-proj-123.billing_export.gcp_billing_export_v1_012345_6789AB_CDEF01`")
        assertEquals("my-proj-123.billing_export.gcp_billing_export_v1_012345_6789AB_CDEF01", cleaned)
        try {
            GCPBillingService.sanitizeAndValidateTableFQN("invalid; DROP TABLE x")
            fail("Expected SQL injection table FQN rejection")
        } catch (_: Exception) {
            // Expected
        }

        val bqResp = """
            {
              "jobComplete": true,
              "rows": [
                {"f": [{"v":"Compute Engine"},{"v":"us-west1"},{"v":"7.50"},{"v":"-7.50"},{"v":"0.00"},{"v":"USD"}]},
                {"f": [{"v":"Networking"},{"v":"asia-east1"},{"v":"2.35"},{"v":"0"},{"v":"2.35"},{"v":"USD"}]}
              ]
            }
        """.trimIndent()
        val summary = GCPBillingService.parseBigQueryResponse(bqResp, "my-proj-123", cleaned)
        assertEquals(2, summary.items.size)
        assertEquals(9.85, summary.grossCost, 0.001)
        assertEquals(-7.50, summary.creditsTotal, 0.001)
        assertEquals(2.35, summary.netCost, 0.001)
        assertEquals("USD", summary.currency)

        // Compute Engine machine specs & aggregated instances
        assertEquals(2 to 1.0, GCPComputeService.parseMachineTypeSpecs("e2-micro"))
        assertEquals(4 to 8.0, GCPComputeService.parseMachineTypeSpecs("e2-custom-4-8192"))
        assertEquals(2 to 8.0, GCPComputeService.parseMachineTypeSpecs("n2-standard-2"))

        val computeJSON = """
            {
              "items": {
                "zones/us-west1-b": {
                  "instances": [{
                    "id": "555123456",
                    "name": "oregon-free",
                    "zone": "https://www.googleapis.com/compute/v1/projects/demo/zones/us-west1-b",
                    "machineType": "https://www.googleapis.com/compute/v1/projects/demo/machineTypes/e2-micro",
                    "status": "RUNNING",
                    "disks": [{"diskSizeGb": "30"}],
                    "networkInterfaces": [{"networkIP": "10.138.0.2", "accessConfigs": [{"natIP": "34.82.10.20"}]}],
                    "labels": {"env": "prod"}
                  }]
                }
              }
            }
        """.trimIndent()
        val parsed = GCPComputeService.parseAggregatedInstancesResponse(computeJSON, "demo")
        assertEquals(1, parsed.nodes.size)
        assertEquals("oregon-free", parsed.nodes[0].name)
        assertEquals("34.82.10.20", parsed.nodes[0].ipAddress)
        assertEquals(30, parsed.nodes[0].diskGB)
        assertEquals(BillingCycle.FREE_TIER, parsed.nodes[0].billingCycle)
        assertTrue(parsed.nodes[0].notes.contains("GCP VM #555123456"))
    }

    @Test
    fun testVultrAWSAliyunSigningAndParsing() = runBlocking {
        // Vultr
        val acct = VultrService.parseAccountResponse("""{"account":{"balance":-15.0,"pending_charges":6.42,"last_payment_amount":-20.0,"last_payment_date":"2026-12-01T00:00:00Z"}}""")
        assertEquals(-15.0, acct.balance, 0.001)
        assertEquals(6.42, acct.pendingCharges, 0.001)

        val vultrNodes = VultrService.parseInstancesResponse(
            """{"instances":[{"id":"cb676a46-66fd-4dfb-b839-443f2e6c0b60","os":"Ubuntu 24.04 LTS x64","ram":2048,"disk":55,"main_ip":"45.76.10.20","vcpu_count":2,"region":"nrt","plan":"vc2-2c-2gb","label":"tokyo-vultr","status":"active","power_status":"running","allowed_bandwidth":2000}]}""",
            planMonthlyCost = mapOf("vc2-2c-2gb" to 12.0)
        )
        assertEquals(1, vultrNodes.size)
        assertEquals("tokyo-vultr", vultrNodes[0].name)
        assertEquals(12.0, vultrNodes[0].price, 0.001)
        assertEquals(35.6762, vultrNodes[0].latitude, 0.01)

        // AWS SigV4 + Cost Explorer + EC2 XML
        val awsReq = AWSService.signRequest(
            url = "https://ce.us-east-1.amazonaws.com/",
            method = "POST",
            region = "us-east-1",
            service = "ce",
            headers = mapOf(
                "Content-Type" to "application/x-amz-json-1.1",
                "X-Amz-Target" to "AWSInsightsIndexService.GetCostAndUsage"
            ),
            body = "{}".toByteArray(),
            credentials = AWSCredentials("AKIATESTKEY", "secret-test-key"),
            instant = Instant.ofEpochSecond(1_700_000_000L)
        )
        val awsAuth = awsReq.headers["Authorization"].orEmpty()
        assertTrue(awsAuth.startsWith("AWS4-HMAC-SHA256 Credential=AKIATESTKEY/"))
        assertTrue(awsAuth.contains("SignedHeaders=content-type;host;x-amz-date;x-amz-target"))
        assertTrue(awsAuth.contains("Signature="))

        val ceSummary = AWSService.parseCostExplorerResponse(
            """{"ResultsByTime":[{"Groups":[{"Keys":["Amazon Lightsail"],"Metrics":{"UnblendedCost":{"Amount":"10.00","Unit":"USD"}}},{"Keys":["AWS Data Transfer"],"Metrics":{"UnblendedCost":{"Amount":"1.25","Unit":"USD"}}}]}]}""",
            "2026-12-01",
            "2026-12-17"
        )
        assertEquals(11.25, ceSummary.totalCost, 0.001)
        assertEquals(2, ceSummary.items.size)

        val ec2XML = """
            <?xml version="1.0" encoding="UTF-8"?>
            <DescribeInstancesResponse>
              <reservationSet><item><instancesSet>
                <item>
                  <instanceId>i-0abc123456</instanceId>
                  <instanceState><name>running</name></instanceState>
                  <instanceType>t3.small</instanceType>
                  <placement><availabilityZone>ap-northeast-1a</availabilityZone></placement>
                  <privateIpAddress>172.31.0.10</privateIpAddress>
                  <ipAddress>54.65.10.20</ipAddress>
                  <tagSet><item><key>Name</key><value>tokyo-ec2</value></item></tagSet>
                </item>
                <item>
                  <instanceId>i-0terminated</instanceId>
                  <instanceState><name>terminated</name></instanceState>
                  <instanceType>t3.micro</instanceType>
                </item>
              </instancesSet></item></reservationSet>
            </DescribeInstancesResponse>
        """.trimIndent().toByteArray()
        val ec2Nodes = AWSService.parseEC2DescribeInstancesXML(ec2XML, "ap-northeast-1")
        assertEquals(1, ec2Nodes.size)
        assertEquals("tokyo-ec2", ec2Nodes[0].name)
        assertEquals("54.65.10.20", ec2Nodes[0].ipAddress)
        assertEquals(2.0, ec2Nodes[0].memoryGB, 0.001)
        assertTrue(ec2Nodes[0].notes.contains("AWS EC2 #i-0abc123456"))

        // Verify refreshAllFreeBilling NEVER calls paid AWS Cost Explorer!
        var awsBillingCalled = false
        val awsSpy = object : AWSClient {
            override suspend fun fetchCurrentMonthBilling(credentials: AWSCredentials): AWSBillingSummary {
                awsBillingCalled = true
                error("Paid AWS Cost Explorer must never be invoked by refreshAllFreeBilling()")
            }

            override suspend fun fetchInstances(credentials: AWSCredentials, regions: List<String>): List<ServerNode> = emptyList()
        }
        val billingVM = CloudBillingViewModel(secretStore = InMemorySecretStore(), awsClient = awsSpy, keyValueStore = InMemoryKeyValueStore())
        billingVM.saveAWSCredentials("AKIATEST12345678", "secret", "ap-northeast-1")
        billingVM.refreshAllFreeBilling()
        assertFalse("refreshAllFreeBilling must skip paid AWS Cost Explorer", awsBillingCalled)

        // Aliyun ACS3 + balance + ECS
        val aliReq = AliyunService.makeSignedRequest(
            host = "business.aliyuncs.com",
            action = "QueryAccountBalance",
            version = "2017-12-14",
            queryParams = emptyMap(),
            credentials = AliyunCredentials("LTAITEST", "test-secret"),
            nonce = "fixed-nonce-123"
        )
        val aliAuth = aliReq.headers["Authorization"].orEmpty()
        assertTrue(aliAuth.startsWith("ACS3-HMAC-SHA256 Credential=LTAITEST,SignedHeaders="))
        assertTrue(aliAuth.contains(",Signature="))
        assertEquals("QueryAccountBalance", aliReq.headers["x-acs-action"])

        val aliBal = AliyunService.parseAccountBalanceResponse("""{"Success":true,"Data":{"AvailableAmount":"1,234.56","Currency":"CNY"}}""")
        assertEquals(1234.56, aliBal.availableAmount, 0.001)
        assertEquals("CNY", aliBal.currency)

        val ecsNodes = AliyunService.parseECSInstancesResponse(
            """{"Instances":{"Instance":[{"InstanceId":"i-j6c123456","InstanceName":"hk-ecs-prod","RegionId":"cn-hongkong","InstanceType":"ecs.e-c1m2.large","Status":"Running","Cpu":2,"Memory":4096,"ExpiredTime":"2026-12-20T16:00Z","InstanceChargeType":"PrePaid","PublicIpAddress":{"IpAddress":["47.57.10.20"]}}]}}""",
            "cn-hongkong"
        )
        assertEquals(1, ecsNodes.size)
        assertEquals("hk-ecs-prod", ecsNodes[0].name)
        assertEquals("47.57.10.20", ecsNodes[0].ipAddress)
        assertEquals(4.0, ecsNodes[0].memoryGB, 0.001)
        assertNotNull(ecsNodes[0].renewalDateMillis)
        assertTrue(ecsNodes[0].notes.contains("Aliyun ECS #i-j6c123456"))
    }

    @Test
    fun testAzureGlobalAndChinaOAuthBillingVMSyncAndCoexistence() = runBlocking {
        assertEquals(CloudProvider.AZURE, CloudProvider.parseFlexible("Azure"))
        assertEquals(CloudProvider.AZURE, CloudProvider.parseFlexible("Microsoft Azure"))
        assertEquals(CloudProvider.AZURE, CloudProvider.parseFlexible("Azure China"))
        assertEquals(CloudProvider.AZURE, CloudProvider.parseFlexible("21Vianet"))
        assertEquals(CloudProvider.AZURE, CloudProvider.parseFlexible("世纪互联"))
        assertEquals(CloudProvider.AZURE, CloudProvider.parseFlexible("微软云"))

        assertEquals("https://login.microsoftonline.com", AzureCloudEnvironment.GLOBAL.authorityHost)
        assertEquals("https://management.azure.com", AzureCloudEnvironment.GLOBAL.managementBaseURL)
        assertEquals("USD", AzureCloudEnvironment.GLOBAL.defaultCurrency)
        assertEquals("https://login.chinacloudapi.cn", AzureCloudEnvironment.CHINA.authorityHost)
        assertEquals("https://management.chinacloudapi.cn", AzureCloudEnvironment.CHINA.managementBaseURL)
        assertEquals("CNY", AzureCloudEnvironment.CHINA.defaultCurrency)

        val globalCreds = AzureCredentials(
            AzureCloudEnvironment.GLOBAL,
            "tenant-global-1",
            "client-global-1",
            "sec+ret/with=special&chars",
            "sub-1, sub-2, sub-1"
        )
        assertEquals(listOf("sub-1", "sub-2"), globalCreds.subscriptionIds)

        val globalTokenReq = AzureService.makeOAuthTokenRequest(globalCreds)
        assertEquals("https://login.microsoftonline.com/tenant-global-1/oauth2/v2.0/token", globalTokenReq.url)
        val globalBody = String(globalTokenReq.body!!, Charsets.UTF_8)
        assertTrue(globalBody.contains("grant_type=client_credentials"))
        assertTrue(globalBody.contains("client_secret=sec%2Bret%2Fwith%3Dspecial%26chars"))

        val chinaCreds = AzureCredentials(AzureCloudEnvironment.CHINA, "tenant-cn-1", "client-cn-1", "cn-secret", "sub-cn-1")
        val chinaTokenReq = AzureService.makeOAuthTokenRequest(chinaCreds)
        assertEquals("https://login.chinacloudapi.cn/tenant-cn-1/oauth2/v2.0/token", chinaTokenReq.url)

        // Cost Management Cost & PreTaxCost parsing
        val globalCost = AzureService.parseCostManagementResponse(
            """{"properties":{"columns":[{"name":"Cost","type":"Number"},{"name":"ServiceName","type":"String"},{"name":"Currency","type":"String"}],"rows":[[4.25,"Storage","USD"],[18.75,"Virtual Machines","USD"]]}}""",
            "USD"
        )
        assertEquals(23.0, globalCost.total, 0.001)
        assertEquals("Virtual Machines", globalCost.items.first().serviceName)

        val chinaCost = AzureService.parseCostManagementResponse(
            """{"properties":{"columns":[{"name":"PreTaxCost","type":"Number"},{"name":"ServiceName","type":"String"},{"name":"Currency","type":"String"}],"rows":[[128.50,"Virtual Machines","CNY"],[19.50,"Bandwidth","CNY"]]}}""",
            "CNY"
        )
        assertEquals(148.0, chinaCost.total, 0.001)
        assertEquals("CNY", chinaCost.currency)

        // ARM VM + NIC + PIP parsing (Global Linux + China Windows)
        withLanguage(AppLanguage.ZH_HANS) {
            val globalNodes = AzureService.parseVirtualMachinesResponse(
                vmJson = """{"value":[{"id":"/subscriptions/sub-1/rg/vm/az-jp-edge","name":"az-jp-edge","location":"japaneast","properties":{"vmId":"vm-global-001","hardwareProfile":{"vmSize":"Standard_B2s"},"storageProfile":{"imageReference":{"offer":"ubuntu-24_04-lts","sku":"server"},"osDisk":{"osType":"Linux","diskSizeGB":64}},"networkProfile":{"networkInterfaces":[{"id":"/subscriptions/sub-1/nic-1","properties":{"primary":true}}]},"instanceView":{"statuses":[{"code":"PowerState/running","displayStatus":"VM running"}]}}}]}""",
                nicJson = """{"value":[{"id":"/subscriptions/sub-1/nic-1","properties":{"ipConfigurations":[{"properties":{"privateIPAddress":"10.0.0.4","publicIPAddress":{"id":"/subscriptions/sub-1/pip-1"}}}]}}]}""",
                publicIPJson = """{"value":[{"id":"/subscriptions/sub-1/pip-1","properties":{"ipAddress":"20.210.10.20"}}]}""",
                environment = AzureCloudEnvironment.GLOBAL,
                subscriptionId = "sub-1-abcdef"
            )
            assertEquals(1, globalNodes.size)
            assertEquals("20.210.10.20", globalNodes[0].ipAddress)
            assertEquals(22, globalNodes[0].port)
            assertEquals(2, globalNodes[0].cpuCores)
            assertEquals(4.0, globalNodes[0].memoryGB, 0.001)
            assertEquals(64, globalNodes[0].diskGB)
            assertEquals("Azure 日本东部 东京", globalNodes[0].regionName)
            assertTrue(globalNodes[0].notes.contains("Azure VM #vm-global-001"))

            val chinaNodes = AzureService.parseVirtualMachinesResponse(
                vmJson = """{"value":[{"id":"/subscriptions/sub-cn-1/vm/az-sh-win","name":"az-sh-win","location":"chinaeast2","properties":{"vmId":"vm-cn-888","hardwareProfile":{"vmSize":"Standard_D4s_v5"},"storageProfile":{"osDisk":{"osType":"Windows"}},"networkProfile":{"networkInterfaces":[{"id":"/subscriptions/sub-cn-1/nic-cn-1"}]}}}]}""",
                nicJson = """{"value":[{"id":"/subscriptions/sub-cn-1/nic-cn-1","properties":{"ipConfigurations":[{"properties":{"privateIPAddress":"10.1.0.8"}}]}}]}""",
                publicIPJson = """{"value":[]}""",
                environment = AzureCloudEnvironment.CHINA,
                subscriptionId = "sub-cn-1"
            )
            assertEquals(1, chinaNodes.size)
            assertEquals("10.1.0.8", chinaNodes[0].ipAddress)
            assertEquals(3389, chinaNodes[0].port)
            assertEquals(4, chinaNodes[0].cpuCores)
            assertEquals(16.0, chinaNodes[0].memoryGB, 0.001)
            assertEquals(127, chinaNodes[0].diskGB)
            assertEquals(BillingCurrency.CNY, chinaNodes[0].currency)
            assertEquals("Azure 中国东部 2 上海", chinaNodes[0].regionName)
            assertTrue(chinaNodes[0].notes.contains("Azure CN VM #vm-cn-888"))
        }

        assertEquals(8 to 64.0, AzureService.estimateSpecs("Standard_E8as_v5"))

        // Global & China coexistence in CloudBillingViewModel
        val mockAzure = object : AzureClient {
            override suspend fun fetchCurrentMonthBilling(credentials: AzureCredentials): AzureBillingSummary =
                if (credentials.environment == AzureCloudEnvironment.GLOBAL) {
                    AzureBillingSummary(
                        AzureCloudEnvironment.GLOBAL,
                        credentials.subscriptionIds.size,
                        25.50,
                        "USD",
                        listOf(AzureBillingLineItem("VM", "Virtual Machines", 25.50, "USD")),
                        System.currentTimeMillis()
                    )
                } else {
                    AzureBillingSummary(
                        AzureCloudEnvironment.CHINA,
                        credentials.subscriptionIds.size,
                        180.00,
                        "CNY",
                        listOf(AzureBillingLineItem("VM", "Virtual Machines", 180.00, "CNY")),
                        System.currentTimeMillis()
                    )
                }

            override suspend fun fetchInstances(credentials: AzureCredentials): List<ServerNode> =
                if (credentials.environment == AzureCloudEnvironment.GLOBAL) {
                    listOf(ServerNode(name = "az-us-vm", provider = CloudProvider.AZURE, regionName = "Azure East US Virginia", latitude = 37.37, longitude = -79.81, ipAddress = "20.1.2.3", notes = "Azure VM #global-vm-1 | Region: eastus"))
                } else {
                    listOf(ServerNode(name = "az-cn-vm", provider = CloudProvider.AZURE, regionName = "Azure China East 2 Shanghai", latitude = 31.23, longitude = 121.47, ipAddress = "139.217.1.2", currency = BillingCurrency.CNY, notes = "Azure CN VM #china-vm-1 | Region: chinaeast2"))
                }
        }
        val noopGeo = object : IPGeoLocating {
            override suspend fun locate(hostOrIP: String): IPGeoLocationResult = throw IPGeoLocationException.LookupFailed("noop")
            override suspend fun locateCurrentDeviceIP(): IPGeoLocationResult = throw IPGeoLocationException.LookupFailed("noop")
        }

        val billingVM = CloudBillingViewModel(
            secretStore = InMemorySecretStore(),
            azureClient = mockAzure,
            geoLocator = noopGeo,
            keyValueStore = InMemoryKeyValueStore()
        )
        billingVM.saveAzureCredentials(AzureCloudEnvironment.GLOBAL, "t-g", "c-global-12345678", "s-g", "sub-g-1")
        billingVM.saveAzureCredentials(AzureCloudEnvironment.CHINA, "t-c", "c-china-87654321", "s-c", "sub-c-1")
        assertTrue(billingVM.isAzureGlobalConfigured)
        assertTrue(billingVM.isAzureChinaConfigured)

        // Blank secret keeps existing secret while updating subscriptions
        billingVM.saveAzureCredentials(AzureCloudEnvironment.GLOBAL, "t-g", "c-global-12345678", "", "sub-g-1,sub-g-2")
        assertEquals("sub-g-1,sub-g-2", billingVM.azureGlobalSubscriptions)

        billingVM.refreshAllFreeBilling()
        assertEquals(25.50, billingVM.azureGlobalSummary?.totalCost ?: 0.0, 0.001)
        assertEquals(2, billingVM.azureGlobalSummary?.subscriptionCount)
        assertEquals(180.00, billingVM.azureChinaSummary?.totalCost ?: 0.0, 0.001)

        val totals = billingVM.combinedMonthTotalsByCurrency.toMap()
        assertEquals(25.50, totals["USD"] ?: 0.0, 0.001)
        assertEquals(180.00, totals["CNY"] ?: 0.0, 0.001)

        val existingGlobal = ServerNode(name = "custom", provider = CloudProvider.AZURE, regionName = "East US", latitude = 37.37, longitude = -79.81, ipAddress = "20.1.2.3", port = 2222, notes = "Azure VM #global-vm-1")
        val preview = billingVM.fetchInstancesPreview(CloudProvider.AZURE, listOf(existingGlobal))
        assertEquals(2, preview?.importedNodes?.size)
        assertEquals(1, preview?.matchedExistingCount)
        assertEquals(1, preview?.newlyAddedCount)

        billingVM.clearAzureCredentials(AzureCloudEnvironment.CHINA)
        assertFalse(billingVM.isAzureChinaConfigured)
        assertNull(billingVM.azureChinaSummary)
        assertTrue(billingVM.isAzureGlobalConfigured)
        assertNotNull(billingVM.azureGlobalSummary)
    }

    // MARK: - Bilingual Localization Completeness & Provider Order Tests

    @Test
    fun testBilingualLocalizationParityZeroCJKInEnglishAndBidirectionalLiveLocalization() {
        val zhKeys = L10n.allZhKeys()
        val enKeys = L10n.allEnKeys()
        assertTrue("Expected > 200 localized strings", zhKeys.size > 200)
        assertEquals("zh-Hans and en dictionaries must have identical keys", zhKeys, enKeys)

        for ((key, value) in L10n.enMap()) {
            val hasCJK = value.any { ch -> ch.code in 0x4E00..0x9FFF }
            assertFalse("English key '$key' unexpectedly contains CJK characters: $value", hasCJK)
        }

        // Provider ordering matches v1.1.1
        assertEquals(
            listOf(CloudProvider.AWS, CloudProvider.GCP, CloudProvider.AZURE, CloudProvider.ALIYUN, CloudProvider.DIGITAL_OCEAN, CloudProvider.VULTR),
            CloudProvider.integratedProviders
        )

        val legacyGCP = ServerNode(
            name = "oregon-vm",
            provider = CloudProvider.GCP,
            regionName = "The Dalles, Oregon, 美国",
            latitude = 45.5946,
            longitude = -121.1787,
            ipAddress = "34.82.10.20",
            notes = "GCP VM #555123456 | 项目：demo-proj | 可用区：us-west1-b | 机型：e2-micro | 状态：RUNNING | 标签：env=prod"
        )
        val legacyDO = ServerNode(
            name = "sgp-droplet",
            provider = CloudProvider.DIGITAL_OCEAN,
            regionName = "DigitalOcean SGP1 新加坡",
            latitude = 1.3521,
            longitude = 103.8198,
            ipAddress = "128.199.10.20",
            notes = "DO Droplet #9876543 | 系统：Ubuntu 24.04 x64 | 规格：s-2vcpu-2gb | 状态：active | 标签：prod, api"
        )

        withLanguage(AppLanguage.ENGLISH) {
            assertEquals("Alibaba Cloud", CloudProvider.ALIYUN.displayName)
            assertEquals("Monthly", BillingCycle.MONTHLY.displayName)
            assertEquals("Online", ProbeState.Online(25).statusLabel)
            assertEquals("The Dalles, Oregon, United States", legacyGCP.localizedRegionName)
            assertEquals(
                "GCP VM #555123456 | Project: demo-proj | Zone: us-west1-b | Machine: e2-micro | Status: RUNNING | Tags: env=prod",
                legacyGCP.localizedNotes
            )
            assertEquals("DigitalOcean SGP1 Singapore", legacyDO.localizedRegionName)
            assertEquals(
                "DO Droplet #9876543 | OS: Ubuntu 24.04 x64 | Spec: s-2vcpu-2gb | Status: active | Tags: prod, api",
                legacyDO.localizedNotes
            )
            assertEquals("GCP VM #555123456", CloudBillingViewModel.extractCloudInstanceTag(legacyGCP.localizedNotes))

            // Sample servers in English mode must have zero CJK characters
            for (sample in SampleServers.makeDefault()) {
                assertFalse("Sample region has CJK: ${sample.localizedRegionName}", sample.localizedRegionName.any { it.code in 0x4E00..0x9FFF })
                assertFalse("Sample notes has CJK: ${sample.localizedNotes}", sample.localizedNotes.any { it.code in 0x4E00..0x9FFF })
            }
        }

        withLanguage(AppLanguage.ZH_HANS) {
            assertEquals("阿里云", CloudProvider.ALIYUN.displayName)
            val enSaved = ServerNode(
                name = "en-vm",
                provider = CloudProvider.GCP,
                regionName = "The Dalles, Oregon, United States",
                latitude = 45.5946,
                longitude = -121.1787,
                ipAddress = "34.82.10.20",
                notes = "GCP VM #555123456 | Project: demo-proj | Zone: us-west1-b | Machine: e2-micro | Status: RUNNING | Tags: env=prod"
            )
            assertEquals("The Dalles, Oregon, 美国", enSaved.localizedRegionName)
            assertEquals(
                "GCP VM #555123456 | 项目：demo-proj | 可用区：us-west1-b | 机型：e2-micro | 状态：RUNNING | 标签：env=prod",
                enSaved.localizedNotes
            )
        }
    }
}
