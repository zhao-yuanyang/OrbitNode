import SwiftUI

enum CloudProvider: String, CaseIterable, Codable, Identifiable, Sendable {
    case aws = "AWS"
    case gcp = "GCP"
    case aliyun = "阿里云"
    case digitalOcean = "DigitalOcean"
    case vultr = "Vultr"
    case other = "其他"

    /// 默认一等内置云厂商排序（大型公有云在前，独立 VPS 厂商在后）
    static let integratedProviders: [CloudProvider] = [
        .aws, .gcp, .aliyun, .digitalOcean, .vultr
    ]

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .gcp: return "GCP"
        case .digitalOcean: return "DigitalOcean"
        case .aws: return "AWS"
        case .vultr: return "Vultr"
        case .aliyun: return L10n.tr("provider.aliyun")
        case .other: return L10n.tr("provider.other")
        }
    }

    var shortCode: String {
        switch self {
        case .gcp: return "GCP"
        case .digitalOcean: return "DO"
        case .aws: return "AWS"
        case .vultr: return "VULTR"
        case .aliyun: return L10n.isEnglish ? "Aliyun" : "阿里云"
        case .other: return "VPS"
        }
    }

    var symbolName: String {
        switch self {
        case .gcp: return "cloud.fill"
        case .digitalOcean: return "drop.fill"
        case .aws: return "server.rack"
        case .vultr: return "bolt.horizontal.circle.fill"
        case .aliyun: return "globe.asia.australia.fill"
        case .other: return "cpu.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .gcp: return Color(red: 0.26, green: 0.56, blue: 0.98)
        case .digitalOcean: return Color(red: 0.00, green: 0.50, blue: 1.00)
        case .aws: return Color(red: 1.00, green: 0.62, blue: 0.08)
        case .vultr: return Color(red: 0.25, green: 0.66, blue: 1.00)
        case .aliyun: return Color(red: 1.00, green: 0.42, blue: 0.06)
        case .other: return Color(red: 0.66, green: 0.48, blue: 0.98)
        }
    }

    /// 宽容解析云厂商名称（便于 AI 或人工整理 JSON 时直接导入）
    static func parseFlexible(_ value: String) -> CloudProvider {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch normalized {
        case "gcp", "google", "google cloud", "google cloud platform":
            return .gcp
        case "digitalocean", "digital ocean", "do", "droplet":
            return .digitalOcean
        case "aws", "amazon", "amazon web services", "lightsail", "ec2":
            return .aws
        case "vultr":
            return .vultr
        case "阿里云", "aliyun", "alibaba", "alibaba cloud", "alicloud":
            return .aliyun
        default:
            return .other
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = CloudProvider.parseFlexible(raw)
    }
}
