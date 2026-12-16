import Foundation

enum BillingCycle: String, CaseIterable, Codable, Identifiable, Sendable {
    case monthly = "月付"
    case quarterly = "季付"
    case yearly = "年付"
    case payAsYouGo = "按量计费"
    case freeTier = "免费额度"

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .monthly: return L10n.tr("cycle.monthly")
        case .quarterly: return L10n.tr("cycle.quarterly")
        case .yearly: return L10n.tr("cycle.yearly")
        case .payAsYouGo: return L10n.tr("cycle.payg")
        case .freeTier: return L10n.tr("cycle.free")
        }
    }

    var unitSuffix: String {
        switch self {
        case .monthly: return L10n.tr("cycle.unit.monthly")
        case .quarterly: return L10n.tr("cycle.unit.quarterly")
        case .yearly: return L10n.tr("cycle.unit.yearly")
        case .payAsYouGo: return L10n.tr("cycle.unit.payg")
        case .freeTier: return ""
        }
    }

    static func parseFlexible(_ value: String) -> BillingCycle {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "月付", "monthly", "month", "mo", "每月":
            return .monthly
        case "季付", "quarterly", "quarter", "每季":
            return .quarterly
        case "年付", "yearly", "annual", "annually", "year", "yr", "每年":
            return .yearly
        case "按量", "按量计费", "payg", "payasyougo", "pay-as-you-go", "hourly":
            return .payAsYouGo
        case "免费", "免费额度", "free", "freetier", "free tier", "free_tier":
            return .freeTier
        default:
            return .monthly
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BillingCycle.parseFlexible(raw)
    }
}

enum BillingCurrency: String, CaseIterable, Codable, Identifiable, Sendable {
    case usd = "USD"
    case cny = "CNY"
    case eur = "EUR"
    case gbp = "GBP"
    case jpy = "JPY"
    case hkd = "HKD"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .usd: return "$"
        case .cny: return "¥"
        case .eur: return "€"
        case .gbp: return "£"
        case .jpy: return "JP¥"
        case .hkd: return "HK$"
        }
    }

    var displayLabel: String {
        "\(symbol) \(rawValue)"
    }

    static func parseFlexible(_ value: String) -> BillingCurrency {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch normalized {
        case "USD", "$", "美元":
            return .usd
        case "CNY", "RMB", "¥", "￥", "人民币":
            return .cny
        case "EUR", "€", "欧元":
            return .eur
        case "GBP", "£", "英镑":
            return .gbp
        case "JPY", "日元":
            return .jpy
        case "HKD", "HK$", "港币":
            return .hkd
        default:
            return .usd
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = BillingCurrency.parseFlexible(raw)
    }
}
