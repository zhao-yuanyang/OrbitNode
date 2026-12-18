import MapKit
import SwiftUI
import UIKit

enum ImportMode: String, CaseIterable, Identifiable {
    case append = "append"
    case replace = "replace"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .append: return L10n.tr("settings.import_append")
        case .replace: return L10n.tr("settings.import_replace")
        }
    }
}

struct ToastItem: Equatable, Identifiable {
    let id = UUID()
    let message: String
    let icon: String
    let tint: Color

    static func == (lhs: ToastItem, rhs: ToastItem) -> Bool {
        lhs.id == rhs.id
    }
}

struct PersistedGlobeCamera: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    let distance: Double
    let heading: Double
    let pitch: Double

    init(camera: MapCamera) {
        self.latitude = camera.centerCoordinate.latitude
        self.longitude = camera.centerCoordinate.longitude
        self.distance = camera.distance
        self.heading = camera.heading
        self.pitch = camera.pitch
    }

    init(latitude: Double, longitude: Double, distance: Double, heading: Double = 0, pitch: Double = 0) {
        self.latitude = latitude
        self.longitude = longitude
        self.distance = distance
        self.heading = heading
        self.pitch = pitch
    }

    var isValid: Bool {
        latitude.isFinite && longitude.isFinite && distance.isFinite && heading.isFinite && pitch.isFinite
            && (-90.0...90.0).contains(latitude)
            && (-180.0...180.0).contains(longitude)
            && distance >= 500
    }

    var mapCamera: MapCamera {
        MapCamera(
            centerCoordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            distance: distance,
            heading: heading,
            pitch: pitch
        )
    }
}

enum GlobeDetail: Hashable, Identifiable {
    case server(UUID)
    case userLocation

    var id: Self { self }
}

/// Trigger a new flight even when the user selects the same location after panning.
struct GlobeFlight: Equatable {
    let id = UUID()
    let target: MapCamera
    let duration: TimeInterval
    let detail: GlobeDetail?

    /// 当即将弹出半屏详情 Sheet 时，将相机视角略微向南平移，使目标节点自然落在详情页上方的可见地球中心，而无需改变 MapKit 安全区导致卡顿。
    var framedTarget: MapCamera {
        guard detail != nil else { return target }
        let southOffset = min(5.0, target.distance / 1_350_000.0)
        let framedLat = max(-85.0, target.centerCoordinate.latitude - southOffset)
        return MapCamera(
            centerCoordinate: CLLocationCoordinate2D(latitude: framedLat, longitude: target.centerCoordinate.longitude),
            distance: target.distance,
            heading: target.heading,
            pitch: target.pitch
        )
    }

    // Pull back for long flights between two close-ups, but leave local pans at their current scale.
    static func peakDistance(from camera: MapCamera, to target: MapCamera) -> Double {
        let start = CLLocation(latitude: camera.centerCoordinate.latitude, longitude: camera.centerCoordinate.longitude)
        let end = CLLocation(latitude: target.centerCoordinate.latitude, longitude: target.centerCoordinate.longitude)
        let lift = min(26_000_000, start.distance(from: end) * 1.8)
        return max(camera.distance, target.distance, lift)
    }

    static func nearestAngle(_ target: Double, from start: Double) -> Double {
        start + (target - start).remainder(dividingBy: 360)
    }
}

@MainActor
final class OrbitViewModel: ObservableObject {
    enum DrawerPosition: Int { case compact, preview, expanded }

    static let fullGlobeDistance: Double = 40_000_000
    static let minOverviewDistance: Double = 8_000_000

    static let defaultGlobeCamera = MapCamera(
        centerCoordinate: CLLocationCoordinate2D(latitude: 12.0, longitude: 115.0),
        distance: OrbitViewModel.fullGlobeDistance,
        heading: 0,
        pitch: 0
    )

    nonisolated static let defaultCameraStorageKey = "com.orbitnode.lastGlobeCamera"
    nonisolated static let defaultUserLocationModeKey = "com.orbitnode.userLocationMode"
    nonisolated static let defaultUserLocationSnapshotKey = "com.orbitnode.userLocationSnapshot"

    @Published private(set) var servers: [ServerNode] = []
    @Published private(set) var probeRecords: [UUID: ProbeRecord] = [:]
    @Published var selectedProviderFilter: CloudProvider?
    @Published var cameraPosition: MapCameraPosition
    @Published private(set) var cameraFlight: GlobeFlight?
    @Published var presentedDetail: GlobeDetail?
    @Published var isProbingAll: Bool = false
    @Published var isRelocatingAll: Bool = false
    @Published private(set) var relocatingServerIDs: Set<UUID> = []
    @Published private var editorLookups = 0
    @Published var drawerPosition: DrawerPosition = .preview
    @Published var toastItem: ToastItem?

    // 用户自身地理位置（iPhone GPS 或本机公网 IP）
    @Published private(set) var userLocationMode: UserLocationMode = .off
    @Published private(set) var userLocation: UserLocationSnapshot?
    @Published private(set) var isLocatingUser: Bool = false
    @Published var userLocationError: String?
    @Published var isUserLocationPermissionDenied: Bool = false

    private let storageService: ServerStorageService
    private let probeService: TCPProbing
    private let geoLocator: IPGeoLocating
    private let deviceLocationProvider: DeviceLocationProviding
    private let userDefaults: UserDefaults
    private let cameraStorageKey: String
    private var latestObservedCamera: PersistedGlobeCamera?
    private var cameraSaveTask: Task<Void, Never>?
    private var globalProbeTask: Task<Void, Never>?
    private var singleProbeTasks: [UUID: Task<Void, Never>] = [:]
    private var userLocationTask: Task<Void, Never>?
    private var userLocationGeneration: UInt64 = 0
    private var toastDismissTask: Task<Void, Never>?

    init(
        storageService: ServerStorageService = ServerStorageService(),
        probeService: TCPProbing = TCPProbeService(),
        geoLocator: IPGeoLocating = IPGeoLocationService(),
        deviceLocationProvider: DeviceLocationProviding = CoreLocationService(),
        userDefaults: UserDefaults = .standard,
        cameraStorageKey: String = OrbitViewModel.defaultCameraStorageKey
    ) {
        self.storageService = storageService
        self.probeService = probeService
        self.geoLocator = geoLocator
        self.deviceLocationProvider = deviceLocationProvider
        self.userDefaults = userDefaults
        self.cameraStorageKey = cameraStorageKey

        let loadedServers = storageService.loadInitialServers()
        self.servers = loadedServers

        if let rawMode = userDefaults.string(forKey: Self.defaultUserLocationModeKey),
           let savedMode = UserLocationMode(rawValue: rawMode) {
            self.userLocationMode = savedMode
            if savedMode != .off,
               let snapshot = Self.loadUserLocation(from: userDefaults),
               snapshot.isValid {
                self.userLocation = snapshot
            }
        }

        if let savedCamera = Self.loadPersistedCamera(from: userDefaults, key: cameraStorageKey) {
            self.latestObservedCamera = savedCamera
            self.cameraPosition = .camera(savedCamera.mapCamera)
        } else {
            let overview = Self.makeOverviewCamera(for: loadedServers)
            self.latestObservedCamera = PersistedGlobeCamera(camera: overview)
            self.cameraPosition = .camera(overview)
        }
    }

    // MARK: - 计算属性

    var hasPendingActivity: Bool {
        isProbingAll || !singleProbeTasks.isEmpty || isLocatingUser ||
        isRelocatingAll || !relocatingServerIDs.isEmpty || editorLookups > 0
    }

    var filteredServers: [ServerNode] {
        guard let filter = selectedProviderFilter else {
            return servers
        }
        return servers.filter { $0.provider == filter }
    }

    var totalCount: Int {
        servers.count
    }

    var onlineCount: Int {
        servers.filter { probeState(for: $0.id).isOnline }.count
    }

    var offlineCount: Int {
        servers.filter { probeState(for: $0.id).isOffline }.count
    }

    var expiringSoonCount: Int {
        servers.filter { $0.isRenewalExpiringSoon() }.count
    }

    var sampleServerCount: Int {
        servers.filter(\.isSample).count
    }

    var hasSampleServers: Bool {
        sampleServerCount > 0
    }

    var selectedServerID: UUID? {
        guard case let .server(id) = cameraFlight?.detail ?? presentedDetail else { return nil }
        return id
    }

    func count(for provider: CloudProvider) -> Int {
        servers.filter { $0.provider == provider }.count
    }

    func probeRecord(for serverID: UUID) -> ProbeRecord {
        probeRecords[serverID] ?? .initial
    }

    func probeState(for serverID: UUID) -> ProbeState {
        probeRecord(for: serverID).state
    }

    // MARK: - 地球相机控制

    private struct UnitVec3 {
        let x: Double
        let y: Double
        let z: Double

        var norm: Double { sqrt(x * x + y * y + z * z) }

        func normalized() -> UnitVec3? {
            let n = norm
            guard n > 1e-7 else { return nil }
            return UnitVec3(x: x / n, y: y / n, z: z / n)
        }

        func dot(_ other: UnitVec3) -> Double {
            x * other.x + y * other.y + z * other.z
        }

        func subtracted(_ other: UnitVec3) -> UnitVec3 {
            UnitVec3(x: x - other.x, y: y - other.y, z: z - other.z)
        }

        func crossed(_ other: UnitVec3) -> UnitVec3 {
            UnitVec3(
                x: y * other.z - z * other.y,
                y: z * other.x - x * other.z,
                z: x * other.y - y * other.x
            )
        }

        var negated: UnitVec3 {
            UnitVec3(x: -x, y: -y, z: -z)
        }
    }

    /// Apple MapKit 竖屏 3D 地球的最大可拉远高度随中心纬度余弦衰减（≈ 40,000 km * cos(lat)，高纬度会被强制拉近）
    static func mapKitMaxDistance(atLatitudeDegrees latitude: Double) -> Double {
        let clampedLat = min(abs(latitude), 63.5)
        return fullGlobeDistance * cos(clampedLat * .pi / 180.0)
    }

    /// 按当前服务器分布计算「在 MapKit 竖屏真实可见视口内能容纳最多服务器」的最佳 3D 地球视角
    static func makeOverviewCamera(
        for nodes: [ServerNode],
        viewportAspectRatio: Double = 393.0 / 852.0
    ) -> MapCamera {
        guard !nodes.isEmpty else {
            return defaultGlobeCamera
        }

        if nodes.count == 1, let only = nodes.first {
            return MapCamera(
                centerCoordinate: only.coordinate,
                distance: 10_000_000,
                heading: 0,
                pitch: 0
            )
        }

        // 1. 将近乎重合的节点合并为带权点（避免多台同机房节点拉偏几何边界，同时保留真实节点总数权重）
        let mergeCosThreshold = cos(0.1 * .pi / 180.0)
        var groups: [(vec: UnitVec3, weight: Int)] = []
        for node in nodes {
            let latRad = node.latitude * .pi / 180.0
            let lonRad = node.longitude * .pi / 180.0
            let cosLat = cos(latRad)
            let v = UnitVec3(x: cosLat * cos(lonRad), y: cosLat * sin(lonRad), z: sin(latRad))

            if let idx = groups.firstIndex(where: { $0.vec.dot(v) >= mergeCosThreshold }) {
                groups[idx].weight += 1
            } else {
                groups.append((v, 1))
            }
        }

        if groups.count == 1, let only = groups.first {
            let lat = asin(min(max(only.vec.z, -1.0), 1.0)) * 180.0 / .pi
            let lon = atan2(only.vec.y, only.vec.x) * 180.0 / .pi
            return MapCamera(
                centerCoordinate: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                distance: 10_000_000,
                heading: 0,
                pitch: 0
            )
        }

        // 2. 生成候选视角中心：单点 + 两点大圆中点 + 三点球面外心 + 低中纬度全球网格（保证跨洋/全球场景能拿到 MapKit 最大全地球拉远高度）
        var candidates: [UnitVec3] = groups.map(\.vec)

        let pairLimit = min(groups.count, 40)
        for i in 0..<pairLimit {
            for j in (i + 1)..<pairLimit {
                let mid = UnitVec3(
                    x: groups[i].vec.x + groups[j].vec.x,
                    y: groups[i].vec.y + groups[j].vec.y,
                    z: groups[i].vec.z + groups[j].vec.z
                )
                if let normalizedMid = mid.normalized() {
                    candidates.append(normalizedMid)
                }
            }
        }

        let tripleLimit = min(groups.count, 25)
        for i in 0..<tripleLimit {
            for j in (i + 1)..<tripleLimit {
                for k in (j + 1)..<tripleLimit {
                    let e1 = groups[j].vec.subtracted(groups[i].vec)
                    let e2 = groups[k].vec.subtracted(groups[i].vec)
                    if let normal = e1.crossed(e2).normalized() {
                        let oriented = normal.dot(groups[i].vec) >= 0 ? normal : normal.negated
                        candidates.append(oriented)
                    }
                }
            }
        }

        for lonDeg in stride(from: -180.0, to: 180.0, by: 6.0) {
            let lonRad = lonDeg * .pi / 180.0
            let cosLon = cos(lonRad)
            let sinLon = sin(lonRad)
            for latDeg in [-25.0, -15.0, -5.0, 0.0, 5.0, 15.0, 25.0, 35.0, 45.0] {
                let latRad = latDeg * .pi / 180.0
                let cosLat = cos(latRad)
                candidates.append(UnitVec3(x: cosLat * cosLon, y: cosLat * sinLon, z: sin(latRad)))
            }
        }

        // 3. 结合 MapKit 真实竖屏视场与纬度最大拉远限制（40,000km * cos(lat)），直接最大化「真实落入屏幕内的服务器总数」
        let earthRadiusMeters = 6_371_000.0
        let safeAspect = min(max(viewportAspectRatio, 0.35), 1.0)
        let refAspect = 430.0 / 932.0
        let baseHalfTanH = 0.155 * (safeAspect / refAspect)
        let baseHalfTanV = baseHalfTanH / safeAspect
        let screenHalfTanH = baseHalfTanH * 0.90
        let screenHalfTanV = baseHalfTanV * 0.72
        let usableHalfTanH = baseHalfTanH * 0.76
        let usableHalfTanV = baseHalfTanV * 0.62
        let visibleCosThreshold = cos(75.0 * .pi / 180.0)

        var bestLat = 12.0
        var bestLon = 115.0
        var bestDistance = fullGlobeDistance
        var bestInScreenCount = 0
        var bestPenalty = Double.infinity

        for candidate in candidates {
            let centerLatRad = asin(min(max(candidate.z, -1.0), 1.0))
            let centerLat = centerLatRad * 180.0 / .pi
            if abs(centerLat) > 62.0 { continue }

            let centerLonRad = atan2(candidate.y, candidate.x)
            let centerLon = centerLonRad * 180.0 / .pi
            let maxAchievableDist = mapKitMaxDistance(atLatitudeDegrees: centerLat)

            let eastAxis = UnitVec3(x: -sin(centerLonRad), y: cos(centerLonRad), z: 0)
            let northAxis = UnitVec3(
                x: -sin(centerLatRad) * cos(centerLonRad),
                y: -sin(centerLatRad) * sin(centerLonRad),
                z: cos(centerLatRad)
            )

            var inScreenCount = 0
            var maxNormErr = 0.0
            var maxAngle = 0.0
            var requiredDist = minOverviewDistance

            for group in groups {
                let d = min(max(group.vec.dot(candidate), -1.0), 1.0)
                if d < visibleCosThreshold { continue }

                let xMeters = abs(group.vec.dot(eastAxis)) * earthRadiusMeters
                let yMeters = abs(group.vec.dot(northAxis)) * earthRadiusMeters
                let sagitta = (1.0 - d) * earthRadiusMeters

                let normX = xMeters / ((maxAchievableDist + sagitta) * screenHalfTanH)
                let normY = yMeters / ((maxAchievableDist + sagitta) * screenHalfTanV)
                if normX <= 1.0 && normY <= 1.0 {
                    inScreenCount += group.weight
                    maxNormErr = max(maxNormErr, normX, normY)
                    maxAngle = max(maxAngle, acos(d))

                    let distH = xMeters / usableHalfTanH - sagitta
                    let distV = yMeters / usableHalfTanV - sagitta
                    requiredDist = max(requiredDist, distH, distV)
                }
            }

            guard inScreenCount > 0 else { continue }

            let chosenDistance = inScreenCount < nodes.count
                ? maxAchievableDist
                : min(max(requiredDist, minOverviewDistance), maxAchievableDist)

            let penalty = maxNormErr + 0.65 * (maxAngle / .pi)
            if inScreenCount > bestInScreenCount ||
                (inScreenCount == bestInScreenCount && penalty < bestPenalty) {
                bestLat = centerLat
                bestLon = centerLon
                bestDistance = chosenDistance
                bestInScreenCount = inScreenCount
                bestPenalty = penalty
            }
        }

        return MapCamera(
            centerCoordinate: CLLocationCoordinate2D(latitude: bestLat, longitude: bestLon),
            distance: bestDistance,
            heading: 0,
            pitch: 0
        )
    }

    func recordObservedCamera(_ camera: MapCamera, persistImmediately: Bool = false) {
        let snapshot = PersistedGlobeCamera(camera: camera)
        guard snapshot.isValid else { return }
        latestObservedCamera = snapshot

        cameraSaveTask?.cancel()
        if persistImmediately {
            savePersistedCamera(snapshot)
        } else {
            cameraSaveTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(350))
                if Task.isCancelled { return }
                await MainActor.run {
                    self?.flushObservedCamera()
                }
            }
        }
    }

    func flushObservedCamera() {
        cameraSaveTask?.cancel()
        cameraSaveTask = nil
        if let latestObservedCamera, latestObservedCamera.isValid {
            savePersistedCamera(latestObservedCamera)
        }
    }

    private func savePersistedCamera(_ camera: PersistedGlobeCamera) {
        if let data = try? JSONEncoder().encode(camera) {
            userDefaults.set(data, forKey: cameraStorageKey)
        }
    }

    private static func loadPersistedCamera(from defaults: UserDefaults, key: String) -> PersistedGlobeCamera? {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode(PersistedGlobeCamera.self, from: data),
              decoded.isValid else {
            return nil
        }
        return decoded
    }

    func focusOnServer(_ server: ServerNode, openDetail: Bool = true) {
        HapticService.impact(.light)
        let targetCamera = MapCamera(
            centerCoordinate: server.coordinate,
            distance: 3_400_000,
            heading: 0,
            pitch: 36
        )
        fly(to: targetCamera, duration: 0.90, detail: openDetail ? .server(server.id) : nil)
        drawerPosition = .compact
    }

    func resetGlobeCamera(viewportAspectRatio: Double = 393.0 / 852.0) {
        HapticService.impact(.soft)
        let targets = filteredServers.isEmpty ? servers : filteredServers
        let targetCamera = Self.makeOverviewCamera(for: targets, viewportAspectRatio: viewportAspectRatio)
        fly(to: targetCamera, duration: 1.05)
    }

    func focusOnUserLocation(openDetail: Bool = false) {
        guard let userLocation else { return }
        HapticService.impact(.light)
        let targetCamera = MapCamera(
            centerCoordinate: userLocation.coordinate,
            distance: 4_200_000,
            heading: 0,
            pitch: 32
        )
        fly(to: targetCamera, duration: 0.88, detail: openDetail ? .userLocation : nil)
        drawerPosition = .compact
    }

    private func fly(to camera: MapCamera, duration: TimeInterval, detail: GlobeDetail? = nil) {
        // Recentring from an open sheet must not reopen it if dismissed during the flight.
        cameraFlight = GlobeFlight(target: camera, duration: duration, detail: detail == presentedDetail ? nil : detail)
    }

    func finishFlight(_ flight: GlobeFlight, presentDetails: Bool = true) {
        guard cameraFlight?.id == flight.id else { return }
        if presentDetails, let detail = flight.detail {
            presentedDetail = detail
        }
        cameraFlight = nil
    }

    private func clearServerSelection() {
        if case .server = cameraFlight?.detail { cameraFlight = nil }
        if case .server = presentedDetail { presentedDetail = nil }
    }

    // MARK: - 用户自身地理位置（iPhone GPS / 本机公网 IP）

    func setUserLocationMode(_ mode: UserLocationMode, focusOnGlobe: Bool = false, autoRefresh: Bool = true) {
        userLocationTask?.cancel()
        userLocationTask = nil
        userLocationGeneration &+= 1
        userLocationMode = mode
        userDefaults.set(mode.rawValue, forKey: Self.defaultUserLocationModeKey)
        userLocationError = nil
        isUserLocationPermissionDenied = false

        if mode == .off {
            isLocatingUser = false
            userLocation = nil
            userDefaults.removeObject(forKey: Self.defaultUserLocationSnapshotKey)
            return
        }

        guard autoRefresh else { return }
        userLocationTask = Task { [weak self] in
            await self?.refreshUserLocation(focusOnGlobe: focusOnGlobe, showSuccessToast: true)
        }
    }

    func refreshUserLocationIfNeeded(maxAgeSeconds: TimeInterval = 900) async {
        guard userLocationMode != .off, !isLocatingUser else { return }
        if let existing = userLocation,
           existing.source == (userLocationMode == .deviceGPS ? .deviceGPS : .localIP),
           Date().timeIntervalSince(existing.updatedAt) < maxAgeSeconds {
            return
        }
        await refreshUserLocation(focusOnGlobe: false, showSuccessToast: false)
    }

    func refreshUserLocation(focusOnGlobe: Bool = false, showSuccessToast: Bool = true) async {
        let activeMode = userLocationMode
        guard activeMode != .off else { return }

        userLocationGeneration &+= 1
        let generation = userLocationGeneration
        isLocatingUser = true
        userLocationError = nil
        isUserLocationPermissionDenied = false
        defer {
            if userLocationGeneration == generation {
                isLocatingUser = false
            }
        }

        do {
            let snapshot: UserLocationSnapshot
            switch activeMode {
            case .off:
                return
            case .deviceGPS:
                snapshot = try await deviceLocationProvider.requestCurrentLocation()
            case .localIP:
                let geo = try await geoLocator.locateCurrentDeviceIP()
                snapshot = UserLocationSnapshot(
                    latitude: geo.latitude,
                    longitude: geo.longitude,
                    regionName: RegionPreset.localizeRegionName(geo.displayRegionName),
                    source: .localIP,
                    ipAddress: geo.resolvedIP.isEmpty ? nil : geo.resolvedIP,
                    isp: geo.isp,
                    accuracyMeters: nil,
                    updatedAt: Date()
                )
            }

            guard !Task.isCancelled, userLocationGeneration == generation, userLocationMode == activeMode else { return }
            userLocation = snapshot
            saveUserLocation(snapshot)
            if focusOnGlobe {
                focusOnUserLocation()
            }
            if showSuccessToast {
                HapticService.notification(.success)
                showToast(
                    L10n.tr("location.toast.updated", snapshot.localizedRegionName),
                    icon: snapshot.source.symbolName,
                    tint: .accentColor
                )
            }
        } catch is CancellationError {
            return
        } catch let err as UserLocationError {
            guard !Task.isCancelled, userLocationGeneration == generation, userLocationMode == activeMode else { return }
            if err == .permissionDenied {
                isUserLocationPermissionDenied = true
            }
            userLocationError = err.localizedDescription
            if showSuccessToast {
                HapticService.notification(.error)
                showToast(err.localizedDescription, icon: "location.slash.fill", tint: .orange)
            }
        } catch {
            guard !Task.isCancelled, userLocationGeneration == generation, userLocationMode == activeMode else { return }
            userLocationError = error.localizedDescription
            if showSuccessToast {
                HapticService.notification(.error)
                showToast(error.localizedDescription, icon: "exclamationmark.triangle.fill", tint: .orange)
            }
        }
    }

    private func saveUserLocation(_ snapshot: UserLocationSnapshot) {
        if let data = try? JSONEncoder().encode(snapshot) {
            userDefaults.set(data, forKey: Self.defaultUserLocationSnapshotKey)
        }
    }

    private static func loadUserLocation(from defaults: UserDefaults) -> UserLocationSnapshot? {
        guard let data = defaults.data(forKey: Self.defaultUserLocationSnapshotKey) else { return nil }
        return try? JSONDecoder().decode(UserLocationSnapshot.self, from: data)
    }

    // MARK: - TCP 连通性探测

    func probeAllServers() {
        guard !servers.isEmpty else {
            showToast(L10n.tr("toast.no_servers_probe"), icon: "exclamationmark.circle.fill", tint: .orange)
            return
        }

        HapticService.impact(.medium)
        globalProbeTask?.cancel()
        for task in singleProbeTasks.values {
            task.cancel()
        }
        singleProbeTasks.removeAll()

        let snapshot = servers
        isProbingAll = true
        for node in snapshot {
            probeRecords[node.id] = ProbeRecord(state: .probing, checkedAt: probeRecords[node.id]?.checkedAt)
        }

        let service = probeService
        globalProbeTask = Task { [weak self] in
            await withTaskGroup(of: (UUID, ProbeState).self) { group in
                for node in snapshot {
                    group.addTask {
                        let result = await service.probe(
                            host: node.ipAddress,
                            port: node.port,
                            timeout: TCPProbeService.defaultTimeout
                        )
                        return (node.id, result)
                    }
                }

                for await (id, state) in group {
                    if Task.isCancelled { break }
                    await MainActor.run {
                        guard let self else { return }
                        self.probeRecords[id] = ProbeRecord(state: state, checkedAt: Date())
                    }
                }
            }

            await MainActor.run {
                guard let self else { return }
                if !Task.isCancelled {
                    self.isProbingAll = false
                    HapticService.notification(.success)
                    self.showToast(
                        L10n.tr("toast.probe_all_done", self.onlineCount, self.totalCount),
                        icon: "antenna.radiowaves.left.and.right",
                        tint: .accentColor
                    )
                }
            }
        }
    }

    func probeServer(_ server: ServerNode) {
        HapticService.impact(.light)
        singleProbeTasks[server.id]?.cancel()
        probeRecords[server.id] = ProbeRecord(
            state: .probing,
            checkedAt: probeRecords[server.id]?.checkedAt
        )

        let service = probeService
        singleProbeTasks[server.id] = Task { [weak self] in
            let state = await service.probe(
                host: server.ipAddress,
                port: server.port,
                timeout: TCPProbeService.defaultTimeout
            )
            if Task.isCancelled { return }
            await MainActor.run {
                guard let self else { return }
                self.probeRecords[server.id] = ProbeRecord(state: state, checkedAt: Date())
                self.singleProbeTasks[server.id] = nil
                switch state {
                case .online(let ms):
                    HapticService.notification(.success)
                    self.showToast(L10n.tr("toast.server_online", server.name, ms), icon: "checkmark.circle.fill", tint: state.statusColor)
                case .offline:
                    HapticService.notification(.warning)
                    self.showToast(L10n.tr("toast.server_offline", server.name), icon: "xmark.octagon.fill", tint: state.statusColor)
                default:
                    break
                }
            }
        }
    }

    // MARK: - 服务器增删改

    func addServer(_ server: ServerNode) {
        servers.append(server)
        persistServers()
        HapticService.notification(.success)
        showToast(L10n.tr("toast.added_node", server.name))
        focusOnServer(server, openDetail: false)
        probeServer(server)
    }

    func updateServer(_ updated: ServerNode) {
        guard let index = servers.firstIndex(where: { $0.id == updated.id }) else { return }
        let old = servers[index]
        servers[index] = updated
        if old.ipAddress != updated.ipAddress || old.port != updated.port {
            probeRecords[updated.id] = .initial
        }
        persistServers()
        HapticService.notification(.success)
        showToast(L10n.tr("toast.updated_node", updated.name))
    }

    func deleteServer(id: UUID) {
        guard let index = servers.firstIndex(where: { $0.id == id }) else { return }
        let removed = servers.remove(at: index)
        singleProbeTasks[id]?.cancel()
        singleProbeTasks[id] = nil
        probeRecords[id] = nil
        if selectedServerID == id {
            clearServerSelection()
        }
        persistServers()
        HapticService.notification(.warning)
        showToast(L10n.tr("toast.deleted_node", removed.name), icon: "trash.fill", tint: .orange)
    }

    // MARK: - 示例数据管理

    func clearSampleServers() {
        let removedIDs = Set(servers.filter(\.isSample).map(\.id))
        guard !removedIDs.isEmpty else {
            showToast(L10n.tr("toast.no_samples"), icon: "info.circle.fill", tint: .gray)
            return
        }

        servers.removeAll { $0.isSample }
        for id in removedIDs {
            singleProbeTasks[id]?.cancel()
            singleProbeTasks[id] = nil
            probeRecords[id] = nil
        }
        if let selectedServerID, removedIDs.contains(selectedServerID) {
            clearServerSelection()
        }
        persistServers()
        HapticService.notification(.success)
        showToast(L10n.tr("toast.cleared_samples", removedIDs.count), icon: "sparkles", tint: .accentColor)
    }

    func restoreSampleServers() {
        let existingNonSample = servers.filter { !$0.isSample }
        let samples = SampleServers.makeDefault()
        servers = existingNonSample + samples
        persistServers()
        HapticService.notification(.success)
        resetGlobeCamera()
        showToast(L10n.tr("toast.restored_samples", samples.count), icon: "globe.americas.fill", tint: .accentColor)
    }

    // MARK: - JSON 导入与导出

    func exportServersJSON() -> String {
        do {
            return try storageService.exportJSON(servers: servers)
        } catch {
            return "[]"
        }
    }

    func copyExportedJSON() {
        let json = exportServersJSON()
        UIPasteboard.general.string = json
        HapticService.notification(.success)
        showToast(L10n.tr("toast.copied_json", servers.count), icon: "doc.on.doc.fill", tint: .accentColor)
    }

    func previewImportJSON(_ rawText: String) -> Result<[ServerNode], Error> {
        do {
            let parsed = try storageService.parseImportJSON(rawText)
            return .success(parsed)
        } catch {
            return .failure(error)
        }
    }

    func applyImportedServers(_ incoming: [ServerNode], mode: ImportMode) {
        switch mode {
        case .replace:
            globalProbeTask?.cancel()
            isProbingAll = false
            for task in singleProbeTasks.values { task.cancel() }
            singleProbeTasks.removeAll()
            probeRecords.removeAll()
            clearServerSelection()
            servers = incoming
        case .append:
            var existingIDs = Set(servers.map(\.id))
            let deduplicated = incoming.map { node -> ServerNode in
                var copy = node
                if existingIDs.contains(copy.id) {
                    copy.id = UUID()
                }
                existingIDs.insert(copy.id)
                return copy
            }
            servers.append(contentsOf: deduplicated)
        }

        persistServers()
        HapticService.notification(.success)
        resetGlobeCamera()
        showToast(
            mode == .replace
                ? L10n.tr("toast.imported_replace", incoming.count)
                : L10n.tr("toast.imported_append", incoming.count),
            icon: "square.and.arrow.down.fill",
            tint: .green
        )
    }

    /// 智能合并从云厂商 API 同步的服务器实例（按实例 ID 或同厂商 IP 匹配，保留自定义端口、已填费用与续费日）
    @discardableResult
    func mergeSyncedServers(_ incoming: [ServerNode], provider: CloudProvider) -> (added: Int, updated: Int) {
        var added = 0
        var updated = 0

        for node in incoming {
            if let existingIndex = CloudBillingViewModel.findMatchingIndex(for: node, in: servers) {
                var merged = node
                let current = servers[existingIndex]
                merged.id = current.id
                merged.port = current.port
                if merged.renewalDate == nil {
                    merged.renewalDate = current.renewalDate
                }
                if merged.price <= 0 && current.price > 0 {
                    merged.price = current.price
                    merged.currency = current.currency
                    merged.billingCycle = current.billingCycle
                }
                servers[existingIndex] = merged
                updated += 1
            } else {
                servers.append(node)
                added += 1
            }
        }

        persistServers()
        HapticService.notification(.success)
        resetGlobeCamera()
        showToast(
            L10n.tr("toast.synced_provider", provider.displayName, added, updated),
            icon: provider.symbolName,
            tint: provider.tintColor
        )
        return (added, updated)
    }

    /// 兼容旧调用名称
    @discardableResult
    func mergeDigitalOceanDroplets(_ incoming: [ServerNode]) -> (added: Int, updated: Int) {
        mergeSyncedServers(incoming, provider: .digitalOcean)
    }

    /// 本地登记服务器的预估月费汇总（按币种分组，便于与云端真实账单核对）
    var estimatedLocalMonthlySpendByCurrency: [(currency: BillingCurrency, total: Double)] {
        var totals: [BillingCurrency: Double] = [:]
        for node in servers where node.billingCycle != .freeTier && node.price > 0 {
            let monthlyEquivalent: Double
            switch node.billingCycle {
            case .monthly: monthlyEquivalent = node.price
            case .quarterly: monthlyEquivalent = node.price / 3.0
            case .yearly: monthlyEquivalent = node.price / 12.0
            case .payAsYouGo: monthlyEquivalent = node.price
            case .freeTier: monthlyEquivalent = 0
            }
            totals[node.currency, default: 0] += monthlyEquivalent
        }
        return totals
            .map { ($0.key, $0.value) }
            .sorted { $0.currency.rawValue < $1.currency.rawValue }
    }

    // MARK: - 按公网 IP 自动地理定位

    func makeServerForm(server: ServerNode? = nil) -> ServerFormViewModel {
        ServerFormViewModel(server: server, geoLocator: geoLocator) { [weak self] locating in
            self?.editorLookups += locating ? 1 : -1
        }
    }

    func relocateServerByIP(_ server: ServerNode) async {
        guard relocatingServerIDs.insert(server.id).inserted else { return }
        defer { relocatingServerIDs.remove(server.id) }

        do {
            let geo = try await geoLocator.locate(hostOrIP: server.ipAddress)
            guard let index = servers.firstIndex(where: { $0.id == server.id }) else { return }
            let localizedRegion = RegionPreset.localizeRegionName(geo.displayRegionName)
            servers[index].latitude = geo.latitude
            servers[index].longitude = geo.longitude
            servers[index].regionName = localizedRegion
            persistServers()
            focusOnServer(servers[index], openDetail: selectedServerID == server.id)
            HapticService.notification(.success)
            showToast(
                L10n.tr("toast.relocated_one", localizedRegion),
                icon: "location.fill",
                tint: .accentColor
            )
        } catch {
            HapticService.notification(.error)
            showToast(
                error.localizedDescription,
                icon: "location.slash.fill",
                tint: Color(red: 0.96, green: 0.35, blue: 0.38)
            )
        }
    }

    func relocateAllServersByIP() async {
        guard !isRelocatingAll else { return }
        guard !servers.isEmpty else {
            showToast(L10n.tr("toast.no_servers_relocate"), icon: "exclamationmark.circle.fill", tint: .orange)
            return
        }

        isRelocatingAll = true
        defer { isRelocatingAll = false }

        let snapshot = servers
        let locator = geoLocator
        var resolvedMap: [UUID: IPGeoLocationResult] = [:]

        await withTaskGroup(of: (UUID, IPGeoLocationResult?).self) { group in
            for node in snapshot {
                group.addTask {
                    let result = try? await locator.locate(hostOrIP: node.ipAddress)
                    return (node.id, result)
                }
            }
            for await (id, result) in group {
                if let result {
                    resolvedMap[id] = result
                }
            }
        }

        guard !resolvedMap.isEmpty else {
            HapticService.notification(.warning)
            showToast(L10n.tr("toast.relocate_none_found"), icon: "location.slash.fill", tint: .orange)
            return
        }

        for index in servers.indices {
            let id = servers[index].id
            if let geo = resolvedMap[id] {
                servers[index].latitude = geo.latitude
                servers[index].longitude = geo.longitude
                servers[index].regionName = RegionPreset.localizeRegionName(geo.displayRegionName)
            }
        }

        persistServers()
        resetGlobeCamera()
        HapticService.notification(.success)
        showToast(
            L10n.tr("toast.relocated_all", resolvedMap.count, snapshot.count),
            icon: "location.fill",
            tint: .accentColor
        )
    }

    // MARK: - 快捷工具

    func copyIPAddress(of server: ServerNode) {
        UIPasteboard.general.string = server.ipAddress
        HapticService.notification(.success)
        showToast(L10n.tr("toast.copied_ip", server.ipAddress), icon: "doc.on.doc.fill", tint: .accentColor)
    }

    func showToast(
        _ message: String,
        icon: String = "checkmark.circle.fill",
        tint: Color = .accentColor
    ) {
        toastDismissTask?.cancel()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            toastItem = ToastItem(message: message, icon: icon, tint: tint)
        }
        toastDismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            if Task.isCancelled { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.25)) {
                    self?.toastItem = nil
                }
            }
        }
    }

    private func persistServers() {
        do {
            try storageService.saveServers(servers)
        } catch {
            showToast(L10n.tr("toast.save_failed", error.localizedDescription), icon: "exclamationmark.triangle.fill", tint: .red)
        }
    }
}
