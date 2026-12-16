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

@MainActor
final class OrbitViewModel: ObservableObject {
    static let defaultGlobeCamera = MapCamera(
        centerCoordinate: CLLocationCoordinate2D(latitude: 24.0, longitude: 105.0),
        distance: 28_000_000,
        heading: 0,
        pitch: 0
    )

    @Published private(set) var servers: [ServerNode] = []
    @Published private(set) var probeRecords: [UUID: ProbeRecord] = [:]
    @Published var selectedProviderFilter: CloudProvider?
    @Published var cameraPosition: MapCameraPosition
    @Published var selectedServerID: UUID?
    @Published var isProbingAll: Bool = false
    @Published var isRelocatingAll: Bool = false
    @Published var relocatingServerID: UUID?
    @Published var isDrawerExpanded: Bool = false
    @Published var toastItem: ToastItem?

    private let storageService: ServerStorageService
    private let probeService: TCPProbing
    private let geoLocator: IPGeoLocating
    private var globalProbeTask: Task<Void, Never>?
    private var singleProbeTasks: [UUID: Task<Void, Never>] = [:]
    private var toastDismissTask: Task<Void, Never>?

    init(
        storageService: ServerStorageService = ServerStorageService(),
        probeService: TCPProbing = TCPProbeService(),
        geoLocator: IPGeoLocating = IPGeoLocationService()
    ) {
        self.storageService = storageService
        self.probeService = probeService
        self.geoLocator = geoLocator
        self.cameraPosition = .camera(Self.defaultGlobeCamera)
        self.servers = storageService.loadInitialServers()
    }

    // MARK: - 计算属性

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

    var selectedServer: ServerNode? {
        guard let selectedServerID else { return nil }
        return servers.first { $0.id == selectedServerID }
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

    func focusOnServer(_ server: ServerNode, openDetail: Bool = true) {
        HapticService.impact(.light)
        let targetCamera = MapCamera(
            centerCoordinate: server.coordinate,
            distance: 3_400_000,
            heading: 0,
            pitch: 36
        )
        withAnimation(.easeInOut(duration: 0.95)) {
            cameraPosition = .camera(targetCamera)
            isDrawerExpanded = false
        }
        if openDetail {
            selectedServerID = server.id
        }
    }

    func resetGlobeCamera() {
        HapticService.impact(.soft)
        withAnimation(.easeInOut(duration: 0.85)) {
            cameraPosition = .camera(Self.defaultGlobeCamera)
        }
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
                self.isProbingAll = false
                if !Task.isCancelled {
                    HapticService.notification(.success)
                    self.showToast(
                        L10n.tr("toast.probe_all_done", self.onlineCount, self.totalCount),
                        icon: "antenna.radiowaves.left.and.right",
                        tint: Color(red: 0.22, green: 0.74, blue: 0.97)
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
            selectedServerID = nil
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
            self.selectedServerID = nil
        }
        persistServers()
        HapticService.notification(.success)
        showToast(L10n.tr("toast.cleared_samples", removedIDs.count), icon: "sparkles", tint: .cyan)
    }

    func restoreSampleServers() {
        let existingNonSample = servers.filter { !$0.isSample }
        let samples = SampleServers.makeDefault()
        servers = existingNonSample + samples
        persistServers()
        HapticService.notification(.success)
        resetGlobeCamera()
        showToast(L10n.tr("toast.restored_samples", samples.count), icon: "globe.americas.fill", tint: .cyan)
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
        showToast(L10n.tr("toast.copied_json", servers.count), icon: "doc.on.doc.fill", tint: .cyan)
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
            for task in singleProbeTasks.values { task.cancel() }
            singleProbeTasks.removeAll()
            probeRecords.removeAll()
            selectedServerID = nil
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

    func relocateServerByIP(_ server: ServerNode) async {
        relocatingServerID = server.id
        defer { relocatingServerID = nil }

        do {
            let geo = try await geoLocator.locate(hostOrIP: server.ipAddress)
            guard let index = servers.firstIndex(where: { $0.id == server.id }) else { return }
            servers[index].latitude = geo.latitude
            servers[index].longitude = geo.longitude
            servers[index].regionName = geo.displayRegionName
            persistServers()
            focusOnServer(servers[index], openDetail: selectedServerID == server.id)
            HapticService.notification(.success)
            showToast(
                L10n.tr("toast.relocated_one", geo.displayRegionName),
                icon: "location.fill",
                tint: Color(red: 0.22, green: 0.74, blue: 0.97)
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
                servers[index].regionName = geo.displayRegionName
            }
        }

        persistServers()
        resetGlobeCamera()
        HapticService.notification(.success)
        showToast(
            L10n.tr("toast.relocated_all", resolvedMap.count, snapshot.count),
            icon: "location.fill",
            tint: Color(red: 0.22, green: 0.74, blue: 0.97)
        )
    }

    // MARK: - 快捷工具

    func copyIPAddress(of server: ServerNode) {
        UIPasteboard.general.string = server.ipAddress
        HapticService.notification(.success)
        showToast(L10n.tr("toast.copied_ip", server.ipAddress), icon: "doc.on.doc.fill", tint: .cyan)
    }

    func showToast(
        _ message: String,
        icon: String = "checkmark.circle.fill",
        tint: Color = Color(red: 0.13, green: 0.80, blue: 0.45)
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
