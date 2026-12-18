import Foundation

enum ServerFormValidationError: LocalizedError, Equatable {
    case emptyName
    case emptyIP
    case invalidPort
    case invalidLatitude
    case invalidLongitude
    case invalidMemory
    case invalidDisk
    case invalidTraffic
    case invalidPrice

    var errorDescription: String? {
        switch self {
        case .emptyName:
            return L10n.tr("form.err.empty_name")
        case .emptyIP:
            return L10n.tr("form.err.empty_ip")
        case .invalidPort:
            return L10n.tr("form.err.invalid_port")
        case .invalidLatitude:
            return L10n.tr("form.err.invalid_lat")
        case .invalidLongitude:
            return L10n.tr("form.err.invalid_lon")
        case .invalidMemory:
            return L10n.tr("form.err.invalid_mem")
        case .invalidDisk:
            return L10n.tr("form.err.invalid_disk")
        case .invalidTraffic:
            return L10n.tr("form.err.invalid_traffic")
        case .invalidPrice:
            return L10n.tr("form.err.invalid_price")
        }
    }
}

@MainActor
final class ServerFormViewModel: ObservableObject {
    let editingID: UUID?
    let originalIsSample: Bool
    private let geoLocator: IPGeoLocating
    private let onLocationActivity: (Bool) -> Void

    @Published var name: String
    @Published var provider: CloudProvider
    @Published var regionName: String
    @Published var latitudeText: String
    @Published var longitudeText: String

    @Published var ipAddress: String
    @Published var portText: String

    @Published var cpuCores: Int
    @Published var memoryGBText: String
    @Published var diskGBText: String
    @Published var hasTrafficLimit: Bool
    @Published var monthlyTrafficGBText: String

    @Published var billingCycle: BillingCycle
    @Published var currency: BillingCurrency
    @Published var priceText: String
    @Published var hasRenewalDate: Bool
    @Published var renewalDate: Date

    @Published var notes: String
    @Published var validationMessage: String?
    @Published var isLocatingByIP: Bool = false
    @Published var geoStatusMessage: String?
    @Published var geoErrorMessage: String?

    var isEditing: Bool {
        editingID != nil
    }

    var hasCoordinatesFilled: Bool {
        !latitudeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !longitudeText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    init(
        server: ServerNode? = nil,
        geoLocator: IPGeoLocating = IPGeoLocationService(),
        onLocationActivity: @escaping (Bool) -> Void = { _ in }
    ) {
        self.editingID = server?.id
        self.originalIsSample = server?.isSample ?? false
        self.geoLocator = geoLocator
        self.onLocationActivity = onLocationActivity

        if let server {
            self.name = server.name
            self.provider = server.provider
            self.regionName = server.localizedRegionName
            self.latitudeText = String(format: "%.4f", server.latitude)
            self.longitudeText = String(format: "%.4f", server.longitude)
            self.ipAddress = server.ipAddress
            self.portText = "\(server.port)"
            self.cpuCores = server.cpuCores
            self.memoryGBText = server.memoryGB.truncatingRemainder(dividingBy: 1) == 0
                ? "\(Int(server.memoryGB))"
                : String(format: "%.1f", server.memoryGB)
            self.diskGBText = "\(server.diskGB)"
            self.hasTrafficLimit = server.monthlyTrafficGB != nil
            self.monthlyTrafficGBText = server.monthlyTrafficGB.map(String.init) ?? "1000"
            self.billingCycle = server.billingCycle
            self.currency = server.currency
            self.priceText = server.price == 0
                ? "0"
                : (server.price.truncatingRemainder(dividingBy: 1) == 0
                    ? "\(Int(server.price))"
                    : String(format: "%.2f", server.price))
            self.hasRenewalDate = server.renewalDate != nil
            self.renewalDate = server.renewalDate ?? Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
            self.notes = server.localizedNotes
        } else {
            self.name = ""
            self.provider = .aws
            self.regionName = ""
            self.latitudeText = ""
            self.longitudeText = ""
            self.ipAddress = ""
            self.portText = "22"
            self.cpuCores = 2
            self.memoryGBText = "2"
            self.diskGBText = "40"
            self.hasTrafficLimit = true
            self.monthlyTrafficGBText = "1000"
            self.billingCycle = .monthly
            self.currency = .usd
            self.priceText = "5"
            self.hasRenewalDate = true
            self.renewalDate = Calendar.current.date(byAdding: .month, value: 1, to: Date()) ?? Date()
            self.notes = ""
        }
    }

    func applyPreset(_ preset: RegionPreset) {
        regionName = preset.localizedDisplayName
        latitudeText = String(format: "%.4f", preset.latitude)
        longitudeText = String(format: "%.4f", preset.longitude)
        if let hint = preset.providerHint {
            provider = hint
        }
        geoErrorMessage = nil
        geoStatusMessage = L10n.tr("editor.preset_applied", preset.localizedDisplayName)
        HapticService.selection()
    }

    /// 根据当前输入的公网 IP / 域名自动获取真实经纬度与地区名称
    @discardableResult
    func locateFromIPAddress() async -> Bool {
        let host = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !host.isEmpty else {
            geoErrorMessage = IPGeoLocationError.emptyHost.localizedDescription
            geoStatusMessage = nil
            HapticService.notification(.warning)
            return false
        }

        isLocatingByIP = true
        onLocationActivity(true)
        geoErrorMessage = nil
        geoStatusMessage = nil
        defer {
            isLocatingByIP = false
            onLocationActivity(false)
        }

        do {
            let geo = try await geoLocator.locate(hostOrIP: host)
            let localizedRegion = RegionPreset.localizeRegionName(geo.displayRegionName)
            latitudeText = String(format: "%.4f", geo.latitude)
            longitudeText = String(format: "%.4f", geo.longitude)
            regionName = localizedRegion
            let ispSuffix = geo.isp.map { " · \($0)" } ?? ""
            geoStatusMessage = L10n.tr("editor.geo_located", "\(localizedRegion)\(ispSuffix)")
            HapticService.notification(.success)
            return true
        } catch {
            geoErrorMessage = error.localizedDescription
            HapticService.notification(.error)
            return false
        }
    }

    func buildServerNode() -> Result<ServerNode, ServerFormValidationError> {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else {
            return .failure(.emptyName)
        }

        let trimmedIP = ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedIP.isEmpty else {
            return .failure(.emptyIP)
        }

        guard let port = Int(portText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...65535).contains(port) else {
            return .failure(.invalidPort)
        }

        guard let latitude = Double(latitudeText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (-90.0...90.0).contains(latitude) else {
            return .failure(.invalidLatitude)
        }

        guard let longitude = Double(longitudeText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (-180.0...180.0).contains(longitude) else {
            return .failure(.invalidLongitude)
        }

        guard let memoryGB = Double(memoryGBText.trimmingCharacters(in: .whitespacesAndNewlines)),
              memoryGB > 0 else {
            return .failure(.invalidMemory)
        }

        guard let diskGB = Int(diskGBText.trimmingCharacters(in: .whitespacesAndNewlines)),
              diskGB > 0 else {
            return .failure(.invalidDisk)
        }

        var trafficGB: Int?
        if hasTrafficLimit {
            guard let parsedTraffic = Int(monthlyTrafficGBText.trimmingCharacters(in: .whitespacesAndNewlines)),
                  parsedTraffic > 0 else {
                return .failure(.invalidTraffic)
            }
            trafficGB = parsedTraffic
        }

        let price: Double
        if billingCycle == .freeTier {
            price = 0
        } else {
            guard let parsedPrice = Double(priceText.trimmingCharacters(in: .whitespacesAndNewlines)),
                  parsedPrice >= 0 else {
                return .failure(.invalidPrice)
            }
            price = parsedPrice
        }

        let trimmedRegion = regionName.trimmingCharacters(in: .whitespacesAndNewlines)
        let node = ServerNode(
            id: editingID ?? UUID(),
            name: trimmedName,
            provider: provider,
            regionName: trimmedRegion.isEmpty ? L10n.tr("editor.custom_location") : trimmedRegion,
            latitude: latitude,
            longitude: longitude,
            ipAddress: trimmedIP,
            port: port,
            cpuCores: max(1, cpuCores),
            memoryGB: memoryGB,
            diskGB: diskGB,
            monthlyTrafficGB: trafficGB,
            price: price,
            currency: currency,
            billingCycle: billingCycle,
            renewalDate: hasRenewalDate ? renewalDate : nil,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            isSample: editingID != nil ? false : originalIsSample
        )
        return .success(node)
    }
}
