import CoreLocation
import Foundation

enum UserLocationMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case off = "off"
    case deviceGPS = "device_gps"
    case localIP = "local_ip"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .off: return L10n.tr("location.mode.off")
        case .deviceGPS: return L10n.tr("location.mode.gps")
        case .localIP: return L10n.tr("location.mode.ip")
        }
    }

    var symbolName: String {
        switch self {
        case .off: return "location.slash"
        case .deviceGPS: return "location.fill"
        case .localIP: return "network"
        }
    }
}

enum UserLocationSource: String, Codable, Equatable, Sendable {
    case deviceGPS = "device_gps"
    case localIP = "local_ip"

    var badgeText: String {
        switch self {
        case .deviceGPS: return L10n.tr("location.source.gps")
        case .localIP: return L10n.tr("location.source.ip")
        }
    }

    var symbolName: String {
        switch self {
        case .deviceGPS: return "location.fill"
        case .localIP: return "network"
        }
    }
}

struct UserLocationSnapshot: Codable, Equatable, Sendable {
    let latitude: Double
    let longitude: Double
    let regionName: String
    let source: UserLocationSource
    let ipAddress: String?
    let isp: String?
    let accuracyMeters: Double?
    let updatedAt: Date

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var isValid: Bool {
        latitude.isFinite && longitude.isFinite
            && (-90.0...90.0).contains(latitude)
            && (-180.0...180.0).contains(longitude)
    }

    var localizedRegionName: String {
        let localized = RegionPreset.localizeRegionName(regionName)
        return localized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? L10n.tr("location.pin_title")
            : localized
    }

    /// 地球仪标签短名称（例如 "Shanghai" 或 "上海"），避免标签过长
    var shortPinLabel: String {
        let full = localizedRegionName
        let firstPart = full.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? full
        return firstPart.isEmpty ? L10n.tr("location.pin_title") : firstPart
    }

    var formattedCoordinate: String {
        let latDir = latitude >= 0 ? "N" : "S"
        let lonDir = longitude >= 0 ? "E" : "W"
        return String(format: "%.2f°%@  %.2f°%@", abs(latitude), latDir, abs(longitude), lonDir)
    }

    /// 与任意经纬度之间的大圆距离（单位：公里）
    func distanceKilometers(toLatitude targetLat: Double, longitude targetLon: Double) -> Double {
        Self.haversineKilometers(
            lat1: latitude, lon1: longitude,
            lat2: targetLat, lon2: targetLon
        )
    }

    func nearestServer(in servers: [ServerNode]) -> (server: ServerNode, distanceKm: Double)? {
        var best: (server: ServerNode, distanceKm: Double)?
        for server in servers {
            let km = distanceKilometers(toLatitude: server.latitude, longitude: server.longitude)
            if let current = best {
                if km < current.distanceKm {
                    best = (server, km)
                }
            } else {
                best = (server, km)
            }
        }
        return best
    }

    static func haversineKilometers(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let earthRadiusKm = 6_371.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let rLat1 = lat1 * .pi / 180.0
        let rLat2 = lat2 * .pi / 180.0
        let a = sin(dLat / 2) * sin(dLat / 2)
            + cos(rLat1) * cos(rLat2) * sin(dLon / 2) * sin(dLon / 2)
        let c = 2 * atan2(sqrt(a), sqrt(max(0, 1 - a)))
        return earthRadiusKm * c
    }

    static func formatPlacemarkRegion(
        city: String?,
        administrativeArea: String?,
        country: String?,
        isoCountryCode: String?
    ) -> String {
        let geo = IPGeoLocationResult(
            resolvedIP: "",
            latitude: 0,
            longitude: 0,
            city: city ?? "",
            region: administrativeArea ?? "",
            country: (isoCountryCode?.count == 2 ? isoCountryCode : country) ?? "",
            isp: nil
        )
        let formatted = geo.displayRegionName
        return formatted == L10n.tr("geo.fallback_name") ? L10n.tr("location.source.gps") : formatted
    }
}

enum UserLocationError: LocalizedError, Equatable {
    case permissionDenied
    case servicesDisabled
    case timeout
    case failed(String)

    var errorDescription: String? {
        switch self {
        case .permissionDenied:
            return L10n.tr("location.err.denied")
        case .servicesDisabled:
            return L10n.tr("location.err.disabled")
        case .timeout:
            return L10n.tr("location.err.timeout")
        case .failed(let detail):
            return L10n.tr("location.err.failed", detail)
        }
    }
}

protocol DeviceLocationProviding: Sendable {
    func requestCurrentLocation() async throws -> UserLocationSnapshot
}

/// 基于 Apple 原生 CoreLocation 的单次定位服务（仅使用 WhenInUse，零第三方依赖，支持免费 Apple ID 签名）
struct CoreLocationService: DeviceLocationProviding, Sendable {
    func requestCurrentLocation() async throws -> UserLocationSnapshot {
        let location = try await MainActor.run {
            OneShotCoreLocationRequest()
        }.fetch(timeoutSeconds: 12)

        let regionName = await Self.reverseGeocode(location)
        let accuracy = location.horizontalAccuracy >= 0 ? location.horizontalAccuracy : nil
        return UserLocationSnapshot(
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            regionName: regionName,
            source: .deviceGPS,
            ipAddress: nil,
            isp: nil,
            accuracyMeters: accuracy,
            updatedAt: Date()
        )
    }

    private static func reverseGeocode(_ location: CLLocation) async -> String {
        let geocoder = CLGeocoder()
        let locale = L10n.currentLanguage.effectiveLocale
        do {
            let placemarks = try await geocoder.reverseGeocodeLocation(location, preferredLocale: locale)
            if let place = placemarks.first {
                return UserLocationSnapshot.formatPlacemarkRegion(
                    city: place.locality ?? place.subAdministrativeArea,
                    administrativeArea: place.administrativeArea,
                    country: place.country,
                    isoCountryCode: place.isoCountryCode
                )
            }
        } catch {
            // 离线或限流时安静回退，不影响经纬度展示
        }
        return L10n.tr("location.source.gps")
    }
}

@MainActor
private final class OneShotCoreLocationRequest: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?
    private var timeoutTask: Task<Void, Never>?
    private var didStartLocationRequest = false

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func fetch(timeoutSeconds: Double) async throws -> CLLocation {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<CLLocation, Error>) in
                self.continuation = continuation

                self.timeoutTask = Task { [weak self] in
                    try? await Task.sleep(for: .seconds(timeoutSeconds))
                    guard let self, !Task.isCancelled else { return }
                    self.finish(with: .failure(UserLocationError.timeout))
                }

                self.handleAuthorization(self.manager.authorizationStatus)
            }
        } onCancel: {
            Task { @MainActor [weak self] in
                self?.finish(with: .failure(CancellationError()))
            }
        }
    }

    private func handleAuthorization(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            guard !didStartLocationRequest else { return }
            didStartLocationRequest = true
            manager.requestLocation()
        case .denied, .restricted:
            finish(with: .failure(UserLocationError.permissionDenied))
        @unknown default:
            finish(with: .failure(UserLocationError.permissionDenied))
        }
    }

    private func finish(with result: Result<CLLocation, Error>) {
        timeoutTask?.cancel()
        timeoutTask = nil
        manager.stopUpdatingLocation()
        manager.delegate = nil
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            self?.handleAuthorization(status)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task { @MainActor [weak self] in
            self?.finish(with: .success(location))
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor [weak self] in
            if let clError = error as? CLError {
                switch clError.code {
                case .denied:
                    self?.finish(with: .failure(UserLocationError.permissionDenied))
                    return
                case .locationUnknown:
                    // CoreLocation 可能短暂返回 locationUnknown 后紧接着成功，继续等待直到超时
                    return
                default:
                    break
                }
            }
            self?.finish(with: .failure(UserLocationError.failed(error.localizedDescription)))
        }
    }
}
