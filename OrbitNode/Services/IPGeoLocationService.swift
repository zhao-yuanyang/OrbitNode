import Darwin
import Foundation

struct IPGeoLocationResult: Equatable, Sendable {
    let resolvedIP: String
    let latitude: Double
    let longitude: Double
    let city: String
    let region: String
    let country: String
    let isp: String?

    var displayRegionName: String {
        let city = city.trimmingCharacters(in: .whitespacesAndNewlines)
        let region = region.trimmingCharacters(in: .whitespacesAndNewlines)
        let country = country.trimmingCharacters(in: .whitespacesAndNewlines)
        let code = country.count == 2 ? country.uppercased() : nil
        let countryName = code.flatMap { L10n.currentLanguage.effectiveLocale.localizedString(forRegionCode: $0) }
            ?? RegionPreset.localizeRegionName(country)

        // 城市、州省通常是英文，国家可能是 ISO 代码。比较时同时识别英文和界面语言。
        let englishName = code.flatMap { Locale(identifier: "en").localizedString(forRegionCode: $0) } ?? country
        func matchesCountry(_ name: String) -> Bool {
            !name.isEmpty && (name.caseInsensitiveCompare(englishName) == .orderedSame ||
                             name.caseInsensitiveCompare(countryName) == .orderedSame)
        }

        let cityIsCountry = matchesCountry(city)
        var parts: [String] = []
        if !city.isEmpty && !cityIsCountry { parts.append(city) }
        // 只对城市国家合并包含城市名的区名，避免把 York, New York 误判为重复。
        if !region.isEmpty, !matchesCountry(region),
           region.caseInsensitiveCompare(city) != .orderedSame,
           !(cityIsCountry && region.localizedCaseInsensitiveContains(city)) {
            parts.append(region)
        }
        if !countryName.isEmpty { parts.append(countryName) }

        return parts.isEmpty ? L10n.tr("geo.fallback_name") : parts.joined(separator: ", ")
    }
}

enum IPGeoLocationError: LocalizedError, Equatable {
    case emptyHost
    case privateOrReservedIP(String)
    case dnsResolutionFailed(String)
    case lookupFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyHost:
            return L10n.tr("geo.err.empty_host")
        case .privateOrReservedIP(let ip):
            return L10n.tr("geo.err.private_ip", ip)
        case .dnsResolutionFailed(let host):
            return L10n.tr("geo.err.dns_failed", host)
        case .lookupFailed(let detail):
            return L10n.tr("geo.err.lookup_failed", detail)
        }
    }
}

protocol IPGeoLocating: Sendable {
    func locate(hostOrIP: String) async throws -> IPGeoLocationResult
    func locateCurrentDeviceIP() async throws -> IPGeoLocationResult
}

extension IPGeoLocating {
    func locateCurrentDeviceIP() async throws -> IPGeoLocationResult {
        throw IPGeoLocationError.lookupFailed(
            L10n.isEnglish ? "Local IP geolocation is unavailable" : "本机 IP 定位暂不可用"
        )
    }
}

struct IPGeoLocationService: IPGeoLocating, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func locate(hostOrIP: String) async throws -> IPGeoLocationResult {
        let trimmed = hostOrIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw IPGeoLocationError.emptyHost
        }

        let targetIP: String
        if Self.isIPLiteral(trimmed) {
            targetIP = trimmed
        } else {
            targetIP = try await Self.resolveHostnameToIP(trimmed)
        }

        if Self.isPrivateOrReservedIP(targetIP) {
            throw IPGeoLocationError.privateOrReservedIP(targetIP)
        }

        var lastError = L10n.isEnglish ? "All geolocation services are temporarily unavailable" : "所有定位服务暂时不可用"

        // 按固定优先级串行查询，命中有效坐标即停止。
        // 1. ipinfo.io
        if let result = await tryQuery(
            urlString: "https://ipinfo.io/\(targetIP)/json",
            parser: { try Self.parseIPInfoResponse($0, fallbackIP: targetIP) },
            onError: { lastError = $0 }
        ) {
            return result
        }

        // 2. api.ipapi.is
        if let result = await tryQuery(
            urlString: "https://api.ipapi.is/?q=\(targetIP)",
            parser: { try Self.parseIPAPIIsResponse($0, fallbackIP: targetIP) },
            onError: { lastError = $0 }
        ) {
            return result
        }

        // 3. 备用源：ipwho.is（HTTPS，免 Key）
        if let result = await tryQuery(
            urlString: "https://ipwho.is/\(targetIP)",
            parser: { try Self.parseIPWhoisResponse($0, fallbackIP: targetIP) },
            onError: { lastError = $0 }
        ) {
            return result
        }

        // 4. 备用源：geojs.io（HTTPS，Cloudflare 节点，免 Key）
        if let result = await tryQuery(
            urlString: "https://get.geojs.io/v1/ip/geo/\(targetIP).json",
            parser: { try Self.parseGeoJSResponse($0, fallbackIP: targetIP) },
            onError: { lastError = $0 }
        ) {
            return result
        }

        throw IPGeoLocationError.lookupFailed(lastError)
    }

    /// 按与服务器定位相同的优先级查询本机当前公网 IP 的地理位置（免 Key，绕过本地 HTTP 缓存）
    func locateCurrentDeviceIP() async throws -> IPGeoLocationResult {
        var lastError = L10n.isEnglish ? "All geolocation services are temporarily unavailable" : "所有定位服务暂时不可用"

        // 1. ipinfo.io
        if let result = await tryQuery(
            urlString: "https://ipinfo.io/json",
            parser: { try Self.parseIPInfoResponse($0, fallbackIP: "") },
            onError: { lastError = $0 }
        ) {
            return result
        }

        // 2. api.ipapi.is
        if let result = await tryQuery(
            urlString: "https://api.ipapi.is/",
            parser: { try Self.parseIPAPIIsResponse($0, fallbackIP: "") },
            onError: { lastError = $0 }
        ) {
            return result
        }

        // 3. ipwho.is
        if let result = await tryQuery(
            urlString: "https://ipwho.is/",
            parser: { try Self.parseIPWhoisResponse($0, fallbackIP: "") },
            onError: { lastError = $0 }
        ) {
            return result
        }

        // 4. geojs.io
        if let result = await tryQuery(
            urlString: "https://get.geojs.io/v1/ip/geo.json",
            parser: { try Self.parseGeoJSResponse($0, fallbackIP: "") },
            onError: { lastError = $0 }
        ) {
            return result
        }

        throw IPGeoLocationError.lookupFailed(lastError)
    }

    private func tryQuery(
        urlString: String,
        parser: (Data) throws -> IPGeoLocationResult,
        onError: (String) -> Void
    ) async -> IPGeoLocationResult? {
        guard let url = URL(string: urlString) else { return nil }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "GET"
        request.timeoutInterval = 5.0
        request.setValue("OrbitNode/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                onError(L10n.isEnglish ? "Unexpected HTTP status" : "服务返回异常状态")
                return nil
            }
            return try parser(data)
        } catch {
            onError(error.localizedDescription)
            return nil
        }
    }

    // MARK: - 响应解析（纯函数，便于单元测试）

    static func parseIPInfoResponse(_ data: Data, fallbackIP: String) throws -> IPGeoLocationResult {
        struct DTO: Decodable {
            let ip: String?
            let bogon: Bool?
            let city: String?
            let region: String?
            let country: String?
            let loc: String?
            let org: String?
        }

        let dto = try JSONDecoder().decode(DTO.self, from: data)
        if dto.bogon == true {
            throw IPGeoLocationError.privateOrReservedIP(dto.ip ?? fallbackIP)
        }
        guard let loc = dto.loc else {
            throw IPGeoLocationError.lookupFailed(L10n.isEnglish ? "ipinfo.io did not return coordinates" : "ipinfo.io 未返回 loc 坐标")
        }
        let coords = loc.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard coords.count == 2,
              let lat = Double(coords[0]),
              let lon = Double(coords[1]),
              isValidCoordinate(lat: lat, lon: lon) else {
            throw IPGeoLocationError.lookupFailed(L10n.isEnglish ? "ipinfo.io returned invalid coordinates" : "ipinfo.io 坐标格式无效")
        }

        return IPGeoLocationResult(
            resolvedIP: dto.ip ?? fallbackIP,
            latitude: lat,
            longitude: lon,
            city: dto.city ?? "",
            region: dto.region ?? "",
            country: dto.country ?? "",
            isp: dto.org
        )
    }

    static func parseIPAPIIsResponse(_ data: Data, fallbackIP: String) throws -> IPGeoLocationResult {
        struct DTO: Decodable {
            struct Location: Decodable {
                let country: String?
                let countryCode: String?
                let state: String?
                let city: String?
                let latitude: Double?
                let longitude: Double?

                enum CodingKeys: String, CodingKey {
                    case country, state, city, latitude, longitude
                    case countryCode = "country_code"
                }
            }
            struct Company: Decodable { let name: String? }
            let ip: String?
            let isBogon: Bool?
            let location: Location?
            let company: Company?

            enum CodingKeys: String, CodingKey {
                case ip, location, company
                case isBogon = "is_bogon"
            }
        }

        let dto = try JSONDecoder().decode(DTO.self, from: data)
        if dto.isBogon == true {
            throw IPGeoLocationError.privateOrReservedIP(dto.ip ?? fallbackIP)
        }
        guard let loc = dto.location,
              let lat = loc.latitude,
              let lon = loc.longitude,
              isValidCoordinate(lat: lat, lon: lon) else {
            throw IPGeoLocationError.lookupFailed(L10n.isEnglish ? "ipapi.is did not return valid coordinates" : "ipapi.is 未返回有效经纬度")
        }

        return IPGeoLocationResult(
            resolvedIP: dto.ip ?? fallbackIP,
            latitude: lat,
            longitude: lon,
            city: loc.city ?? "",
            region: loc.state ?? "",
            country: loc.country ?? loc.countryCode ?? "",
            isp: dto.company?.name
        )
    }

    static func parseIPWhoisResponse(_ data: Data, fallbackIP: String) throws -> IPGeoLocationResult {
        struct DTO: Decodable {
            struct Connection: Decodable { let isp: String?; let org: String? }
            let ip: String?
            let success: Bool?
            let message: String?
            let country: String?
            let region: String?
            let city: String?
            let latitude: Double?
            let longitude: Double?
            let connection: Connection?
        }

        let dto = try JSONDecoder().decode(DTO.self, from: data)
        if dto.success == false {
            throw IPGeoLocationError.lookupFailed(dto.message ?? (L10n.isEnglish ? "ipwho.is lookup missed" : "ipwho.is 查询未命中"))
        }
        guard let lat = dto.latitude, let lon = dto.longitude, isValidCoordinate(lat: lat, lon: lon) else {
            throw IPGeoLocationError.lookupFailed(L10n.isEnglish ? "No valid coordinates returned" : "未返回有效经纬度")
        }

        return IPGeoLocationResult(
            resolvedIP: dto.ip ?? fallbackIP,
            latitude: lat,
            longitude: lon,
            city: dto.city ?? "",
            region: dto.region ?? "",
            country: dto.country ?? "",
            isp: dto.connection?.isp ?? dto.connection?.org
        )
    }

    static func parseGeoJSResponse(_ data: Data, fallbackIP: String) throws -> IPGeoLocationResult {
        struct DTO: Decodable {
            let ip: String?
            let city: String?
            let region: String?
            let country: String?
            let latitude: String?
            let longitude: String?
            let organizationName: String?

            enum CodingKeys: String, CodingKey {
                case ip, city, region, country, latitude, longitude
                case organizationName = "organization_name"
            }
        }

        let dto = try JSONDecoder().decode(DTO.self, from: data)
        guard let latStr = dto.latitude, let lonStr = dto.longitude,
              let lat = Double(latStr), let lon = Double(lonStr),
              isValidCoordinate(lat: lat, lon: lon) else {
            throw IPGeoLocationError.lookupFailed(L10n.isEnglish ? "geojs.io did not return valid coordinates" : "geojs.io 未返回有效经纬度")
        }

        return IPGeoLocationResult(
            resolvedIP: dto.ip ?? fallbackIP,
            latitude: lat,
            longitude: lon,
            city: dto.city ?? "",
            region: dto.region ?? "",
            country: dto.country ?? "",
            isp: dto.organizationName
        )
    }

    static func parseIPAPICoResponse(_ data: Data, fallbackIP: String) throws -> IPGeoLocationResult {
        struct DTO: Decodable {
            let ip: String?
            let error: Bool?
            let reason: String?
            let city: String?
            let region: String?
            let countryName: String?
            let latitude: Double?
            let longitude: Double?
            let org: String?

            enum CodingKeys: String, CodingKey {
                case ip, error, reason, city, region, latitude, longitude, org
                case countryName = "country_name"
            }
        }

        let dto = try JSONDecoder().decode(DTO.self, from: data)
        if dto.error == true {
            throw IPGeoLocationError.lookupFailed(dto.reason ?? (L10n.isEnglish ? "ipapi.co lookup failed" : "ipapi.co 查询失败"))
        }
        guard let lat = dto.latitude, let lon = dto.longitude, isValidCoordinate(lat: lat, lon: lon) else {
            throw IPGeoLocationError.lookupFailed(L10n.isEnglish ? "ipapi.co did not return valid coordinates" : "ipapi.co 未返回有效经纬度")
        }

        return IPGeoLocationResult(
            resolvedIP: dto.ip ?? fallbackIP,
            latitude: lat,
            longitude: lon,
            city: dto.city ?? "",
            region: dto.region ?? "",
            country: dto.countryName ?? "",
            isp: dto.org
        )
    }

    // MARK: - IP 校验、内网/保留段检测与域名解析

    static func isValidCoordinate(lat: Double, lon: Double) -> Bool {
        guard (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lon) else { return false }
        // 排除未命中时常见的 (0, 0) 空岛坐标
        if abs(lat) < 0.0001 && abs(lon) < 0.0001 { return false }
        return true
    }

    static func isIPLiteral(_ value: String) -> Bool {
        var ipv4 = in_addr()
        if inet_pton(AF_INET, value, &ipv4) == 1 { return true }
        var ipv6 = in6_addr()
        if inet_pton(AF_INET6, value, &ipv6) == 1 { return true }
        return false
    }

    static func isPrivateOrReservedIP(_ ip: String) -> Bool {
        let lower = ip.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // IPv4 检查
        var addr4 = in_addr()
        if inet_pton(AF_INET, lower, &addr4) == 1 {
            let value = UInt32(bigEndian: addr4.s_addr)
            let b0 = (value >> 24) & 0xFF
            let b1 = (value >> 16) & 0xFF
            let b2 = (value >> 8) & 0xFF

            if b0 == 0 || b0 == 10 || b0 == 127 { return true }
            if b0 == 100 && (64...127).contains(b1) { return true }       // CGNAT / Tailscale
            if b0 == 169 && b1 == 254 { return true }                      // Link-local
            if b0 == 172 && (16...31).contains(b1) { return true }         // Private 172.16/12
            if b0 == 192 && b1 == 168 { return true }                      // Private 192.168/16
            if b0 == 192 && b1 == 0 && b2 == 2 { return true }             // RFC 5737 TEST-NET-1
            if b0 == 198 && b1 == 51 && b2 == 100 { return true }          // RFC 5737 TEST-NET-2
            if b0 == 203 && b1 == 0 && b2 == 113 { return true }           // RFC 5737 TEST-NET-3
            if b0 >= 224 { return true }                                   // Multicast / Reserved
            return false
        }

        // IPv6 检查
        if lower == "::1" || lower == "::" || lower.hasPrefix("fc") || lower.hasPrefix("fd") || lower.hasPrefix("fe80:") {
            return true
        }
        return false
    }

    private static func resolveHostnameToIP(_ hostname: String) async throws -> String {
        try await Task.detached(priority: .userInitiated) {
            var hints = addrinfo()
            hints.ai_family = AF_UNSPEC
            hints.ai_socktype = SOCK_STREAM

            var resultPtr: UnsafeMutablePointer<addrinfo>?
            let status = getaddrinfo(hostname, nil, &hints, &resultPtr)
            guard status == 0, let first = resultPtr else {
                throw IPGeoLocationError.dnsResolutionFailed(hostname)
            }
            defer { freeaddrinfo(first) }

            var ipv6Fallback: String?
            var cursor: UnsafeMutablePointer<addrinfo>? = first
            while let current = cursor {
                var hostBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                let res = getnameinfo(
                    current.pointee.ai_addr,
                    current.pointee.ai_addrlen,
                    &hostBuffer,
                    socklen_t(hostBuffer.count),
                    nil,
                    0,
                    NI_NUMERICHOST
                )
                if res == 0 {
                    let ipString = String(cString: hostBuffer)
                    if current.pointee.ai_family == AF_INET {
                        return ipString
                    } else if ipv6Fallback == nil {
                        ipv6Fallback = ipString
                    }
                }
                cursor = current.pointee.ai_next
            }

            if let ipv6Fallback {
                return ipv6Fallback
            }
            throw IPGeoLocationError.dnsResolutionFailed(hostname)
        }.value
    }
}
