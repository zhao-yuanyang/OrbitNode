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
        self.regionName = (try? container.decode(String.self, forKey: .regionName)) ?? "自定义机房"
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
