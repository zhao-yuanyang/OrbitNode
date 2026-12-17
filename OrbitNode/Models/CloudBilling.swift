import Foundation

// MARK: - 通用节点同步预览模型（支持全部 6 大一等厂商）

struct CloudNodeSyncPreview: Equatable, Sendable {
    let provider: CloudProvider
    let importedNodes: [ServerNode]
    let matchedExistingCount: Int
    let newlyAddedCount: Int
}

// MARK: - DigitalOcean 账单模型

struct DigitalOceanBillingHistoryItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let description: String
    let amount: Double
    let date: Date?
    let type: String
}

struct DigitalOceanBillingSummary: Equatable, Codable, Sendable {
    let monthToDateUsage: Double
    let monthToDateBalance: Double
    let accountBalance: Double
    let generatedAt: Date?
    let recentHistory: [DigitalOceanBillingHistoryItem]
    let fetchedAt: Date
}

// MARK: - GCP 账单与 Service Account 模型

struct GCPServiceAccountKey: Codable, Equatable, Sendable {
    let clientEmail: String
    let privateKey: String
    let projectId: String
    let tokenURI: String

    enum CodingKeys: String, CodingKey {
        case clientEmail = "client_email"
        case privateKey = "private_key"
        case projectId = "project_id"
        case tokenURI = "token_uri"
    }

    init(
        clientEmail: String,
        privateKey: String,
        projectId: String,
        tokenURI: String = "https://oauth2.googleapis.com/token"
    ) {
        self.clientEmail = clientEmail
        self.privateKey = privateKey
        self.projectId = projectId
        self.tokenURI = tokenURI
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.clientEmail = try container.decode(String.self, forKey: .clientEmail)
        self.privateKey = try container.decode(String.self, forKey: .privateKey)
        self.projectId = (try? container.decode(String.self, forKey: .projectId)) ?? ""
        self.tokenURI = (try? container.decode(String.self, forKey: .tokenURI)) ?? "https://oauth2.googleapis.com/token"
    }
}

struct GCPBillingConfig: Codable, Equatable, Sendable {
    var billingTableFQN: String
    var queryProjectId: String
    var computeProjectIds: String

    init(billingTableFQN: String = "", queryProjectId: String = "", computeProjectIds: String = "") {
        self.billingTableFQN = billingTableFQN
        self.queryProjectId = queryProjectId
        self.computeProjectIds = computeProjectIds
    }

    var hasBillingTable: Bool {
        !billingTableFQN.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 解析用于 Compute Engine 同步的 Project ID 列表（支持逗号/换行分隔，空则回退 queryProjectId 或 Service Account 默认项目）
    func resolvedComputeProjects(defaultProjectId: String) -> [String] {
        let source = computeProjectIds.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (queryProjectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? defaultProjectId : queryProjectId)
            : computeProjectIds
        return source
            .components(separatedBy: CharacterSet(charactersIn: ",;\n "))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct GCPBillingLineItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let serviceName: String
    let region: String
    let grossCost: Double
    let credits: Double
    let netCost: Double
    let currency: String
}

struct GCPBillingSummary: Equatable, Codable, Sendable {
    let invoiceMonth: String
    let projectId: String
    let tableName: String
    let grossCost: Double
    let creditsTotal: Double
    let netCost: Double
    let currency: String
    let items: [GCPBillingLineItem]
    let fetchedAt: Date
}

// MARK: - Vultr 账单模型

struct VultrBillingHistoryItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let description: String
    let amount: Double
    let date: Date?
    let type: String
}

struct VultrBillingSummary: Equatable, Codable, Sendable {
    let balance: Double
    let pendingCharges: Double
    let lastPaymentAmount: Double
    let lastPaymentDate: Date?
    let recentHistory: [VultrBillingHistoryItem]
    let fetchedAt: Date
}

// MARK: - AWS 凭据与账单模型

struct AWSCredentials: Codable, Equatable, Sendable {
    let accessKeyId: String
    let secretAccessKey: String
}

struct AWSRegionConfig: Codable, Equatable, Sendable {
    var syncRegionsCSV: String

    static let defaultRegions = "us-east-1,us-west-2,ap-northeast-1,ap-southeast-1,eu-central-1"

    init(syncRegionsCSV: String = AWSRegionConfig.defaultRegions) {
        self.syncRegionsCSV = syncRegionsCSV
    }

    var regionList: [String] {
        let parsed = syncRegionsCSV
            .components(separatedBy: CharacterSet(charactersIn: ",;\n "))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return parsed.isEmpty ? ["us-east-1", "us-west-2", "ap-northeast-1", "ap-southeast-1", "eu-central-1"] : parsed
    }
}

struct AWSBillingLineItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let serviceName: String
    let amount: Double
    let currency: String
}

struct AWSBillingSummary: Equatable, Codable, Sendable {
    let periodStart: String
    let periodEnd: String
    let totalCost: Double
    let currency: String
    let items: [AWSBillingLineItem]
    let fetchedAt: Date
}

// MARK: - 阿里云凭据与账单模型

struct AliyunCredentials: Codable, Equatable, Sendable {
    let accessKeyId: String
    let accessKeySecret: String
}

struct AliyunRegionConfig: Codable, Equatable, Sendable {
    var syncRegionsCSV: String

    static let defaultRegions = "cn-hongkong,ap-southeast-1,cn-hangzhou,cn-shanghai,cn-beijing,cn-shenzhen"

    init(syncRegionsCSV: String = AliyunRegionConfig.defaultRegions) {
        self.syncRegionsCSV = syncRegionsCSV
    }

    var regionList: [String] {
        let parsed = syncRegionsCSV
            .components(separatedBy: CharacterSet(charactersIn: ",;\n "))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        return parsed.isEmpty ? ["cn-hongkong", "ap-southeast-1", "cn-hangzhou"] : parsed
    }
}

struct AliyunBillingLineItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let productName: String
    let pretaxAmount: Double
    let discountAmount: Double
    let currency: String
}

struct AliyunBillingSummary: Equatable, Codable, Sendable {
    let billingCycle: String
    let availableBalance: Double
    let monthTotalPretax: Double
    let monthTotalDiscount: Double
    let currency: String
    let items: [AliyunBillingLineItem]
    let fetchedAt: Date
}

// MARK: - Microsoft Azure（国际版 Global & 中国版 世纪互联 21Vianet）凭据与账单模型

enum AzureCloudEnvironment: String, CaseIterable, Codable, Identifiable, Sendable {
    case global = "global"
    case china = "china"

    var id: String { rawValue }

    var authorityHost: String {
        switch self {
        case .global: return "https://login.microsoftonline.com"
        case .china: return "https://login.chinacloudapi.cn"
        }
    }

    var managementBaseURL: String {
        switch self {
        case .global: return "https://management.azure.com"
        case .china: return "https://management.chinacloudapi.cn"
        }
    }

    var oauthScope: String {
        "\(managementBaseURL)/.default"
    }

    var defaultCurrency: String {
        switch self {
        case .global: return "USD"
        case .china: return "CNY"
        }
    }

    var portalHost: String {
        switch self {
        case .global: return "portal.azure.com"
        case .china: return "portal.azure.cn"
        }
    }

    var displayName: String {
        switch self {
        case .global: return L10n.tr("azure.env.global")
        case .china: return L10n.tr("azure.env.china")
        }
    }

    var shortLabel: String {
        switch self {
        case .global: return L10n.tr("azure.env.global_short")
        case .china: return L10n.tr("azure.env.china_short")
        }
    }

    var keychainAccount: String {
        switch self {
        case .global: return SecretAccount.azureGlobalCredentialsJSON
        case .china: return SecretAccount.azureChinaCredentialsJSON
        }
    }
}

struct AzureCredentials: Codable, Equatable, Sendable {
    let environment: AzureCloudEnvironment
    let tenantId: String
    let clientId: String
    let clientSecret: String
    let subscriptionIdsCSV: String

    var subscriptionIds: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in subscriptionIdsCSV.components(separatedBy: CharacterSet(charactersIn: ",;\n ")) {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            if seen.insert(key).inserted {
                result.append(trimmed)
            }
        }
        return result
    }
}

struct AzureBillingLineItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let serviceName: String
    let amount: Double
    let currency: String
}

struct AzureBillingSummary: Equatable, Codable, Sendable {
    let environment: AzureCloudEnvironment
    let subscriptionCount: Int
    let totalCost: Double
    let currency: String
    let items: [AzureBillingLineItem]
    let fetchedAt: Date
}

// MARK: - 通用格式化工具

enum CurrencyFormatting {
    static func format(amount: Double, currencyCode: String) -> String {
        let code = currencyCode.uppercased()
        let symbol: String
        switch code {
        case "USD": symbol = "$"
        case "CNY", "RMB": symbol = "¥"
        case "EUR": symbol = "€"
        case "GBP": symbol = "£"
        case "JPY": symbol = "JP¥"
        case "HKD": symbol = "HK$"
        default: symbol = "\(code) "
        }

        let sign = amount < 0 ? "-" : ""
        return String(format: "%@%@%.2f", sign, symbol, abs(amount))
    }
}
