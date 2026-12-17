import CoreLocation
import Foundation

struct ServerNode: Identifiable, Codable, Equatable, Hashable, Sendable {
    var id: UUID
    var name: String
    var provider: CloudProvider
    var regionName: String
    var latitude: Double
    var longitude: Double

    // 网络信息
    var ipAddress: String
    var port: Int

    // 硬件配置
    var cpuCores: Int
    var memoryGB: Double
    var diskGB: Int
    var monthlyTrafficGB: Int?

    // 账单与续费
    var price: Double
    var currency: BillingCurrency
    var billingCycle: BillingCycle
    var renewalDate: Date?

    // 备注与标记
    var notes: String
    var isSample: Bool

    init(
        id: UUID = UUID(),
        name: String,
        provider: CloudProvider,
        regionName: String,
        latitude: Double,
        longitude: Double,
        ipAddress: String,
        port: Int = 22,
        cpuCores: Int = 1,
        memoryGB: Double = 1.0,
        diskGB: Int = 20,
        monthlyTrafficGB: Int? = nil,
        price: Double = 0,
        currency: BillingCurrency = .usd,
        billingCycle: BillingCycle = .monthly,
        renewalDate: Date? = nil,
        notes: String = "",
        isSample: Bool = false
    ) {
        self.id = id
        self.name = name
        self.provider = provider
        self.regionName = regionName
        self.latitude = latitude
        self.longitude = longitude
        self.ipAddress = ipAddress
        self.port = port
        self.cpuCores = cpuCores
        self.memoryGB = memoryGB
        self.diskGB = diskGB
        self.monthlyTrafficGB = monthlyTrafficGB
        self.price = price
        self.currency = currency
        self.billingCycle = billingCycle
        self.renewalDate = renewalDate
        self.notes = notes
        self.isSample = isSample
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var localizedRegionName: String {
        RegionPreset.localizeRegionName(regionName)
    }

    var localizedNotes: String {
        ServerNotesLocalizer.localize(notes)
    }

    var endpointDisplay: String {
        "\(ipAddress):\(port)"
    }

    var formattedCoordinate: String {
        let latDir = latitude >= 0 ? "N" : "S"
        let lonDir = longitude >= 0 ? "E" : "W"
        return String(format: "%.2f°%@  %.2f°%@", abs(latitude), latDir, abs(longitude), lonDir)
    }

    var formattedMemory: String {
        if memoryGB.truncatingRemainder(dividingBy: 1) == 0 {
            return "\(Int(memoryGB)) GB"
        }
        return String(format: "%.1f GB", memoryGB)
    }

    var formattedPrice: String {
        if billingCycle == .freeTier || price <= 0 {
            return L10n.tr("cycle.free")
        }
        let priceText: String
        if price.truncatingRemainder(dividingBy: 1) == 0 {
            priceText = "\(Int(price))"
        } else {
            priceText = String(format: "%.2f", price)
        }
        return "\(currency.symbol)\(priceText)\(billingCycle.unitSuffix)"
    }

    /// 距离下次续费日期的剩余天数（按自然日计算；nil 表示无续费日期）
    func daysUntilRenewal(referenceDate: Date = Date(), calendar: Calendar = .current) -> Int? {
        guard let renewalDate else { return nil }
        let startOfToday = calendar.startOfDay(for: referenceDate)
        let startOfRenewal = calendar.startOfDay(for: renewalDate)
        return calendar.dateComponents([.day], from: startOfToday, to: startOfRenewal).day
    }

    /// 是否距到期 <= 7 天（含已逾期），用于界面高亮提醒
    func isRenewalExpiringSoon(referenceDate: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let days = daysUntilRenewal(referenceDate: referenceDate, calendar: calendar) else {
            return false
        }
        return days <= 7
    }

    func renewalCountdownText(referenceDate: Date = Date(), calendar: Calendar = .current) -> String? {
        guard let days = daysUntilRenewal(referenceDate: referenceDate, calendar: calendar) else {
            return nil
        }
        if days < 0 {
            return L10n.tr("renewal.overdue", abs(days))
        } else if days == 0 {
            return L10n.tr("renewal.today")
        } else {
            return L10n.tr("renewal.remaining", days)
        }
    }

    // MARK: - 宽容 JSON 解码（便于手工或 AI 生成配置直接导入）

    enum CodingKeys: String, CodingKey {
        case id, name, provider, regionName, latitude, longitude
        case ipAddress, port
        case cpuCores, memoryGB, diskGB, monthlyTrafficGB
        case price, currency, billingCycle, renewalDate
        case notes, isSample
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decode(UUID.self, forKey: .id)) ?? UUID()
        self.name = try container.decode(String.self, forKey: .name)
        self.provider = (try? container.decode(CloudProvider.self, forKey: .provider)) ?? .other
        self.regionName = (try? container.decode(String.self, forKey: .regionName)) ?? L10n.tr("editor.custom_location")
        self.latitude = try container.decode(Double.self, forKey: .latitude)
        self.longitude = try container.decode(Double.self, forKey: .longitude)
        self.ipAddress = try container.decode(String.self, forKey: .ipAddress)
        self.port = (try? container.decode(Int.self, forKey: .port)) ?? 22
        self.cpuCores = max(1, (try? container.decode(Int.self, forKey: .cpuCores)) ?? 1)
        self.memoryGB = max(0.25, (try? container.decode(Double.self, forKey: .memoryGB)) ?? 1.0)
        self.diskGB = max(1, (try? container.decode(Int.self, forKey: .diskGB)) ?? 20)
        self.monthlyTrafficGB = try? container.decodeIfPresent(Int.self, forKey: .monthlyTrafficGB)
        self.price = max(0, (try? container.decode(Double.self, forKey: .price)) ?? 0)
        self.currency = (try? container.decode(BillingCurrency.self, forKey: .currency)) ?? .usd
        self.billingCycle = (try? container.decode(BillingCycle.self, forKey: .billingCycle)) ?? .monthly

        if let date = try? container.decodeIfPresent(Date.self, forKey: .renewalDate) {
            self.renewalDate = date
        } else if let dateString = try? container.decodeIfPresent(String.self, forKey: .renewalDate) {
            self.renewalDate = ServerDateParser.parse(dateString)
        } else {
            self.renewalDate = nil
        }

        self.notes = (try? container.decode(String.self, forKey: .notes)) ?? ""
        self.isSample = (try? container.decode(Bool.self, forKey: .isSample)) ?? false
    }
}

enum ServerDateParser {
    static func parse(_ string: String) -> Date? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoFormatter.date(from: trimmed) {
            return date
        }
        isoFormatter.formatOptions = [.withInternetDateTime]
        if let date = isoFormatter.date(from: trimmed) {
            return date
        }

        let utcFormatter = DateFormatter()
        utcFormatter.locale = Locale(identifier: "en_US_POSIX")
        utcFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        for format in ["yyyy-MM-dd'T'HH:mm'Z'", "yyyy-MM-dd'T'HH:mm:ss'Z'"] {
            utcFormatter.dateFormat = format
            if let date = utcFormatter.date(from: trimmed) {
                return date
            }
        }

        let dateOnlyFormatter = DateFormatter()
        dateOnlyFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateOnlyFormatter.timeZone = TimeZone.current
        for format in ["yyyy-MM-dd", "yyyy/MM/dd", "yyyy-MM-dd HH:mm:ss"] {
            dateOnlyFormatter.dateFormat = format
            if let date = dateOnlyFormatter.date(from: trimmed) {
                return date
            }
        }
        return nil
    }
}

enum ServerNotesLocalizer {
    enum Field: Sendable {
        case project
        case zone
        case region
        case machine
        case spec
        case os
        case image
        case plan
        case status
        case tags
        case privateIPOnly

        var zhLabel: String {
            switch self {
            case .project: return "项目"
            case .zone: return "可用区"
            case .region: return "区域"
            case .machine: return "机型"
            case .spec: return "规格"
            case .os: return "系统"
            case .image: return "镜像"
            case .plan: return "套餐"
            case .status: return "状态"
            case .tags: return "标签"
            case .privateIPOnly: return "仅内网 IP"
            }
        }

        var enLabel: String {
            switch self {
            case .project: return "Project"
            case .zone: return "Zone"
            case .region: return "Region"
            case .machine: return "Machine"
            case .spec: return "Spec"
            case .os: return "OS"
            case .image: return "Image"
            case .plan: return "Plan"
            case .status: return "Status"
            case .tags: return "Tags"
            case .privateIPOnly: return "Private IP only"
            }
        }
    }

    static func field(_ field: Field, value: String, english: Bool = L10n.isEnglish) -> String {
        english ? "\(field.enLabel): \(value)" : "\(field.zhLabel)：\(value)"
    }

    private static let sampleNotePairs: [(zh: String, en: String)] = [
        (
            "示例节点（北美洲）：GCP Always Free e2-micro，部署轻量级个人博客与监控探针。",
            "Sample node (North America): GCP Always Free e2-micro running a lightweight personal blog and monitoring probe."
        ),
        (
            "示例节点（亚洲）：轻量应用服务器，运行 Docker Compose、Nginx 反向代理与个人 API 网关。",
            "Sample node (Asia): Simple Application Server running Docker Compose, Nginx reverse proxy, and personal API gateway."
        ),
        (
            "示例节点（欧洲）：AWS Lightsail 实例，用于欧洲区自动化爬虫与 PostgreSQL 备份。",
            "Sample node (Europe): AWS Lightsail instance for EU automation jobs and PostgreSQL backups."
        ),
        (
            "示例节点（大洋洲）：使用 RFC 5737 保留地址用于演示测速超时/离线状态。",
            "Sample node (Oceania): Uses an RFC 5737 documentation IP to demonstrate timeout/offline probe states."
        )
    ]

    private static let zhToEnPrefixes: [(prefixes: [String], enLabel: String)] = [
        (["项目：", "项目:"], "Project"),
        (["可用区：", "可用区:"], "Zone"),
        (["区域：", "区域:", "地域：", "地域:"], "Region"),
        (["机型：", "机型:"], "Machine"),
        (["规格：", "规格:"], "Spec"),
        (["系统：", "系统:"], "OS"),
        (["镜像：", "镜像:"], "Image"),
        (["套餐：", "套餐:"], "Plan"),
        (["状态：", "状态:"], "Status"),
        (["标签：", "标签:"], "Tags"),
        (["仅内网 IP：", "仅内网 IP:", "仅内网IP：", "仅内网IP:"], "Private IP only")
    ]

    private static let enToZhPrefixes: [(prefixes: [String], zhLabel: String)] = [
        (["Project:"], "项目"),
        (["Zone:"], "可用区"),
        (["Region:"], "区域"),
        (["Machine:", "Type:"], "机型"),
        (["Spec:", "Size:"], "规格"),
        (["OS:"], "系统"),
        (["Image:", "Blueprint:"], "镜像"),
        (["Plan:", "Bundle:"], "套餐"),
        (["Status:"], "状态"),
        (["Tags:", "Labels:"], "标签"),
        (["Private IP only:"], "仅内网 IP")
    ]

    /// 按当前应用语言动态本地化结构化云同步备注与内置示例备注（用户自定义备注原文保留）
    static func localize(_ raw: String, english: Bool = L10n.isEnglish) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return raw }

        for pair in sampleNotePairs {
            if english, trimmed == pair.zh { return pair.en }
            if !english, trimmed == pair.en { return pair.zh }
        }

        let lines = raw.components(separatedBy: "\n")
        let translatedLines = lines.map { line -> String in
            let segments = line.components(separatedBy: " | ")
            let mapped = segments.map { segment in
                translateSegment(segment, english: english)
            }
            return mapped.joined(separator: " | ")
        }
        return translatedLines.joined(separator: "\n")
    }

    private static func translateSegment(_ segment: String, english: Bool) -> String {
        let trimmed = segment.trimmingCharacters(in: .whitespaces)
        if english {
            for rule in zhToEnPrefixes {
                for prefix in rule.prefixes where trimmed.hasPrefix(prefix) {
                    let value = trimmed.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
                    return "\(rule.enLabel): \(value)"
                }
            }
        } else {
            for rule in enToZhPrefixes {
                for prefix in rule.prefixes where trimmed.localizedCaseInsensitiveHasPrefix(prefix) {
                    let value = trimmed.dropFirst(prefix.count).trimmingCharacters(in: .whitespaces)
                    return "\(rule.zhLabel)：\(value)"
                }
            }
        }
        return segment
    }
}

private extension String {
    func localizedCaseInsensitiveHasPrefix(_ prefix: String) -> Bool {
        guard count >= prefix.count else { return false }
        let idx = index(startIndex, offsetBy: prefix.count)
        return self[startIndex..<idx].caseInsensitiveCompare(prefix) == .orderedSame
    }
}
