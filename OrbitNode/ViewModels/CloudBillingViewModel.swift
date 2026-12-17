import Foundation
import SwiftUI

@MainActor
final class CloudBillingViewModel: ObservableObject {
    // 凭据配置状态
    @Published private(set) var isDigitalOceanConfigured: Bool = false
    @Published private(set) var isGCPComputeConfigured: Bool = false
    @Published private(set) var isGCPBillingConfigured: Bool = false
    @Published private(set) var isVultrConfigured: Bool = false
    @Published private(set) var isAWSConfigured: Bool = false
    @Published private(set) var isAliyunConfigured: Bool = false
    @Published private(set) var isAzureGlobalConfigured: Bool = false
    @Published private(set) var isAzureChinaConfigured: Bool = false

    @Published private(set) var gcpClientEmail: String?
    @Published private(set) var awsAccessKeyHint: String?
    @Published private(set) var aliyunAccessKeyHint: String?
    @Published private(set) var azureGlobalClientHint: String?
    @Published private(set) var azureChinaClientHint: String?
    @Published private(set) var azureGlobalTenantId: String = ""
    @Published private(set) var azureChinaTenantId: String = ""
    @Published private(set) var azureGlobalClientId: String = ""
    @Published private(set) var azureChinaClientId: String = ""
    @Published private(set) var azureGlobalSubscriptions: String = ""
    @Published private(set) var azureChinaSubscriptions: String = ""

    @Published var gcpConfig: GCPBillingConfig
    @Published var awsRegionConfig: AWSRegionConfig
    @Published var aliyunRegionConfig: AliyunRegionConfig

    // 账单汇总缓存
    @Published private(set) var doSummary: DigitalOceanBillingSummary?
    @Published private(set) var gcpSummary: GCPBillingSummary?
    @Published private(set) var vultrSummary: VultrBillingSummary?
    @Published private(set) var awsSummary: AWSBillingSummary?
    @Published private(set) var aliyunSummary: AliyunBillingSummary?
    @Published private(set) var azureGlobalSummary: AzureBillingSummary?
    @Published private(set) var azureChinaSummary: AzureBillingSummary?

    // 加载与同步状态
    @Published private(set) var isLoadingDO: Bool = false
    @Published private(set) var isLoadingGCP: Bool = false
    @Published private(set) var isLoadingVultr: Bool = false
    @Published private(set) var isLoadingAWS: Bool = false
    @Published private(set) var isLoadingAliyun: Bool = false
    @Published private(set) var isLoadingAzureGlobal: Bool = false
    @Published private(set) var isLoadingAzureChina: Bool = false
    @Published private(set) var syncingProvider: CloudProvider?

    // 错误消息
    @Published var doErrorMessage: String?
    @Published var gcpErrorMessage: String?
    @Published var vultrErrorMessage: String?
    @Published var awsErrorMessage: String?
    @Published var aliyunErrorMessage: String?
    @Published var azureGlobalErrorMessage: String?
    @Published var azureChinaErrorMessage: String?
    @Published var syncErrorByProvider: [CloudProvider: String] = [:]

    private let secretStore: SecretStoring
    private let doClient: DigitalOceanClient
    private let gcpBillingClient: GCPBillingClient
    private let gcpComputeClient: GCPComputeClient
    private let vultrClient: VultrClient
    private let awsClient: AWSClient
    private let aliyunClient: AliyunClient
    private let azureClient: AzureClient
    private let geoLocator: IPGeoLocating
    private let userDefaults: UserDefaults

    private enum Keys {
        static let gcpConfig = "com.orbitnode.gcpBillingConfig"
        static let awsRegionConfig = "com.orbitnode.awsRegionConfig"
        static let aliyunRegionConfig = "com.orbitnode.aliyunRegionConfig"
        static let cachedDO = "com.orbitnode.cachedDOBillingSummary"
        static let cachedGCP = "com.orbitnode.cachedGCPBillingSummary"
        static let cachedVultr = "com.orbitnode.cachedVultrBillingSummary"
        static let cachedAWS = "com.orbitnode.cachedAWSBillingSummary"
        static let cachedAliyun = "com.orbitnode.cachedAliyunBillingSummary"
        static let cachedAzureGlobal = "com.orbitnode.cachedAzureGlobalBillingSummary"
        static let cachedAzureChina = "com.orbitnode.cachedAzureChinaBillingSummary"
    }

    init(
        secretStore: SecretStoring = KeychainService(),
        doClient: DigitalOceanClient = DigitalOceanService(),
        gcpBillingClient: GCPBillingClient = GCPBillingService(),
        gcpComputeClient: GCPComputeClient = GCPComputeService(),
        vultrClient: VultrClient = VultrService(),
        awsClient: AWSClient = AWSService(),
        aliyunClient: AliyunClient = AliyunService(),
        azureClient: AzureClient = AzureService(),
        geoLocator: IPGeoLocating = IPGeoLocationService(),
        userDefaults: UserDefaults = .standard
    ) {
        self.secretStore = secretStore
        self.doClient = doClient
        self.gcpBillingClient = gcpBillingClient
        self.gcpComputeClient = gcpComputeClient
        self.vultrClient = vultrClient
        self.awsClient = awsClient
        self.aliyunClient = aliyunClient
        self.azureClient = azureClient
        self.geoLocator = geoLocator
        self.userDefaults = userDefaults

        self.gcpConfig = Self.loadJSON(GCPBillingConfig.self, key: Keys.gcpConfig, from: userDefaults) ?? GCPBillingConfig()
        self.awsRegionConfig = Self.loadJSON(AWSRegionConfig.self, key: Keys.awsRegionConfig, from: userDefaults) ?? AWSRegionConfig()
        self.aliyunRegionConfig = Self.loadJSON(AliyunRegionConfig.self, key: Keys.aliyunRegionConfig, from: userDefaults) ?? AliyunRegionConfig()

        self.doSummary = Self.loadJSON(DigitalOceanBillingSummary.self, key: Keys.cachedDO, from: userDefaults)
        self.gcpSummary = Self.loadJSON(GCPBillingSummary.self, key: Keys.cachedGCP, from: userDefaults)
        self.vultrSummary = Self.loadJSON(VultrBillingSummary.self, key: Keys.cachedVultr, from: userDefaults)
        self.awsSummary = Self.loadJSON(AWSBillingSummary.self, key: Keys.cachedAWS, from: userDefaults)
        self.aliyunSummary = Self.loadJSON(AliyunBillingSummary.self, key: Keys.cachedAliyun, from: userDefaults)
        self.azureGlobalSummary = Self.loadJSON(AzureBillingSummary.self, key: Keys.cachedAzureGlobal, from: userDefaults)
        self.azureChinaSummary = Self.loadJSON(AzureBillingSummary.self, key: Keys.cachedAzureChina, from: userDefaults)

        reloadCredentialState()
    }

    // MARK: - 汇总状态

    var isAzureConfigured: Bool {
        isAzureGlobalConfigured || isAzureChinaConfigured
    }

    var isLoadingAzure: Bool {
        isLoadingAzureGlobal || isLoadingAzureChina
    }

    var isRefreshingAny: Bool {
        isLoadingDO || isLoadingGCP || isLoadingVultr || isLoadingAWS || isLoadingAliyun || isLoadingAzure
    }

    var hasAnyConfiguredProvider: Bool {
        isDigitalOceanConfigured || isGCPComputeConfigured || isVultrConfigured || isAWSConfigured || isAliyunConfigured || isAzureConfigured
    }

    var hasAnyFreeRefreshBillingProvider: Bool {
        isDigitalOceanConfigured || isGCPBillingConfigured || isVultrConfigured || isAliyunConfigured || isAzureConfigured
    }

    var configuredProviderNames: [String] {
        var list: [String] = []
        if isAWSConfigured { list.append("AWS") }
        if isGCPComputeConfigured { list.append("GCP") }
        if isAzureConfigured { list.append("Azure") }
        if isAliyunConfigured { list.append(CloudProvider.aliyun.shortCode) }
        if isDigitalOceanConfigured { list.append("DO") }
        if isVultrConfigured { list.append("Vultr") }
        return list
    }

    /// 合并汇总已拉取的各厂商本月费用（按币种分组，多币种不错加）
    var combinedMonthTotalsByCurrency: [(currency: String, total: Double)] {
        var totals: [String: Double] = [:]
        if let doSummary {
            totals["USD", default: 0] += doSummary.monthToDateUsage
        }
        if let gcpSummary {
            totals[gcpSummary.currency.uppercased(), default: 0] += gcpSummary.netCost
        }
        if let vultrSummary {
            totals["USD", default: 0] += vultrSummary.pendingCharges
        }
        if let awsSummary {
            totals[awsSummary.currency.uppercased(), default: 0] += awsSummary.totalCost
        }
        if let aliyunSummary {
            totals[aliyunSummary.currency.uppercased(), default: 0] += aliyunSummary.monthTotalPretax
        }
        if let azureGlobalSummary {
            totals[azureGlobalSummary.currency.uppercased(), default: 0] += azureGlobalSummary.totalCost
        }
        if let azureChinaSummary {
            totals[azureChinaSummary.currency.uppercased(), default: 0] += azureChinaSummary.totalCost
        }
        return totals
            .map { ($0.key, $0.value) }
            .sorted { $0.currency < $1.currency }
    }

    func reloadCredentialState() {
        let doToken = secretStore.readSecret(account: SecretAccount.digitalOceanToken)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        isDigitalOceanConfigured = !doToken.isEmpty

        if let rawSA = secretStore.readSecret(account: SecretAccount.gcpServiceAccountJSON),
           let parsed = try? JSONDecoder().decode(GCPServiceAccountKey.self, from: Data(rawSA.utf8)) {
            gcpClientEmail = parsed.clientEmail
            isGCPComputeConfigured = true
            isGCPBillingConfigured = gcpConfig.hasBillingTable
        } else {
            gcpClientEmail = nil
            isGCPComputeConfigured = false
            isGCPBillingConfigured = false
        }

        let vultrKey = secretStore.readSecret(account: SecretAccount.vultrAPIKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        isVultrConfigured = !vultrKey.isEmpty

        if let rawAWS = secretStore.readSecret(account: SecretAccount.awsCredentialsJSON),
           let creds = try? JSONDecoder().decode(AWSCredentials.self, from: Data(rawAWS.utf8)),
           !creds.accessKeyId.isEmpty {
            isAWSConfigured = true
            awsAccessKeyHint = Self.maskKey(creds.accessKeyId)
        } else {
            isAWSConfigured = false
            awsAccessKeyHint = nil
        }

        if let rawAliyun = secretStore.readSecret(account: SecretAccount.aliyunCredentialsJSON),
           let creds = try? JSONDecoder().decode(AliyunCredentials.self, from: Data(rawAliyun.utf8)),
           !creds.accessKeyId.isEmpty {
            isAliyunConfigured = true
            aliyunAccessKeyHint = Self.maskKey(creds.accessKeyId)
        } else {
            isAliyunConfigured = false
            aliyunAccessKeyHint = nil
        }

        if let creds = readAzureCredentials(environment: .global),
           !creds.clientId.isEmpty, !creds.tenantId.isEmpty, !creds.subscriptionIds.isEmpty {
            isAzureGlobalConfigured = true
            azureGlobalClientHint = Self.maskKey(creds.clientId)
            azureGlobalTenantId = creds.tenantId
            azureGlobalClientId = creds.clientId
            azureGlobalSubscriptions = creds.subscriptionIdsCSV
        } else {
            isAzureGlobalConfigured = false
            azureGlobalClientHint = nil
            azureGlobalTenantId = ""
            azureGlobalClientId = ""
            azureGlobalSubscriptions = ""
        }

        if let creds = readAzureCredentials(environment: .china),
           !creds.clientId.isEmpty, !creds.tenantId.isEmpty, !creds.subscriptionIds.isEmpty {
            isAzureChinaConfigured = true
            azureChinaClientHint = Self.maskKey(creds.clientId)
            azureChinaTenantId = creds.tenantId
            azureChinaClientId = creds.clientId
            azureChinaSubscriptions = creds.subscriptionIdsCSV
        } else {
            isAzureChinaConfigured = false
            azureChinaClientHint = nil
            azureChinaTenantId = ""
            azureChinaClientId = ""
            azureChinaSubscriptions = ""
        }
    }

    // MARK: - 凭据保存与清理（全部加密存入 Keychain）

    func saveDigitalOceanToken(_ rawToken: String) throws {
        let trimmed = rawToken.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw DigitalOceanError.missingToken }
        try secretStore.saveSecret(trimmed, account: SecretAccount.digitalOceanToken)
        doErrorMessage = nil
        reloadCredentialState()
    }

    func clearDigitalOceanToken() {
        secretStore.deleteSecret(account: SecretAccount.digitalOceanToken)
        doSummary = nil
        doErrorMessage = nil
        syncErrorByProvider[.digitalOcean] = nil
        userDefaults.removeObject(forKey: Keys.cachedDO)
        reloadCredentialState()
    }

    func saveGCPCredentials(
        serviceAccountJSON: String?,
        billingTableFQN: String,
        queryProjectId: String,
        computeProjectIds: String
    ) throws {
        let trimmedTable = billingTableFQN.trimmingCharacters(in: .whitespacesAndNewlines)
        let validatedTable = trimmedTable.isEmpty ? "" : try GCPBillingService.sanitizeAndValidateTableFQN(trimmedTable)
        var resolvedProjectId = queryProjectId.trimmingCharacters(in: .whitespacesAndNewlines)

        if let rawJSON = serviceAccountJSON?.trimmingCharacters(in: .whitespacesAndNewlines), !rawJSON.isEmpty {
            let parsed = try GCPBillingService.parseServiceAccountJSON(rawJSON)
            try secretStore.saveSecret(rawJSON, account: SecretAccount.gcpServiceAccountJSON)
            if resolvedProjectId.isEmpty {
                resolvedProjectId = parsed.projectId
            }
        } else {
            guard let existing = secretStore.readSecret(account: SecretAccount.gcpServiceAccountJSON),
                  let parsed = try? JSONDecoder().decode(GCPServiceAccountKey.self, from: Data(existing.utf8)) else {
                throw GCPBillingError.missingCredentials
            }
            if resolvedProjectId.isEmpty {
                resolvedProjectId = parsed.projectId
            }
        }

        let newConfig = GCPBillingConfig(
            billingTableFQN: validatedTable,
            queryProjectId: resolvedProjectId,
            computeProjectIds: computeProjectIds.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        gcpConfig = newConfig
        Self.saveJSON(newConfig, key: Keys.gcpConfig, to: userDefaults)
        gcpErrorMessage = nil
        reloadCredentialState()
    }

    func clearGCPCredentials() {
        secretStore.deleteSecret(account: SecretAccount.gcpServiceAccountJSON)
        gcpConfig = GCPBillingConfig()
        userDefaults.removeObject(forKey: Keys.gcpConfig)
        userDefaults.removeObject(forKey: Keys.cachedGCP)
        gcpSummary = nil
        gcpErrorMessage = nil
        syncErrorByProvider[.gcp] = nil
        reloadCredentialState()
    }

    func saveVultrAPIKey(_ rawKey: String) throws {
        let trimmed = rawKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw VultrError.missingAPIKey }
        try secretStore.saveSecret(trimmed, account: SecretAccount.vultrAPIKey)
        vultrErrorMessage = nil
        reloadCredentialState()
    }

    func clearVultrAPIKey() {
        secretStore.deleteSecret(account: SecretAccount.vultrAPIKey)
        vultrSummary = nil
        vultrErrorMessage = nil
        syncErrorByProvider[.vultr] = nil
        userDefaults.removeObject(forKey: Keys.cachedVultr)
        reloadCredentialState()
    }

    func saveAWSCredentials(accessKeyId: String, secretAccessKey: String, regionsCSV: String) throws {
        let ak = accessKeyId.trimmingCharacters(in: .whitespacesAndNewlines)
        let sk = secretAccessKey.trimmingCharacters(in: .whitespacesAndNewlines)

        if !ak.isEmpty || !sk.isEmpty {
            guard !ak.isEmpty && !sk.isEmpty else { throw AWSError.missingCredentials }
            let encoded = try JSONEncoder().encode(AWSCredentials(accessKeyId: ak, secretAccessKey: sk))
            try secretStore.saveSecret(String(decoding: encoded, as: UTF8.self), account: SecretAccount.awsCredentialsJSON)
        } else if !isAWSConfigured {
            throw AWSError.missingCredentials
        }

        let regionCfg = AWSRegionConfig(syncRegionsCSV: regionsCSV.trimmingCharacters(in: .whitespacesAndNewlines))
        awsRegionConfig = regionCfg
        Self.saveJSON(regionCfg, key: Keys.awsRegionConfig, to: userDefaults)
        awsErrorMessage = nil
        reloadCredentialState()
    }

    func clearAWSCredentials() {
        secretStore.deleteSecret(account: SecretAccount.awsCredentialsJSON)
        awsSummary = nil
        awsErrorMessage = nil
        syncErrorByProvider[.aws] = nil
        userDefaults.removeObject(forKey: Keys.cachedAWS)
        reloadCredentialState()
    }

    func saveAliyunCredentials(accessKeyId: String, accessKeySecret: String, regionsCSV: String) throws {
        let ak = accessKeyId.trimmingCharacters(in: .whitespacesAndNewlines)
        let sk = accessKeySecret.trimmingCharacters(in: .whitespacesAndNewlines)

        if !ak.isEmpty || !sk.isEmpty {
            guard !ak.isEmpty && !sk.isEmpty else { throw AliyunError.missingCredentials }
            let encoded = try JSONEncoder().encode(AliyunCredentials(accessKeyId: ak, accessKeySecret: sk))
            try secretStore.saveSecret(String(decoding: encoded, as: UTF8.self), account: SecretAccount.aliyunCredentialsJSON)
        } else if !isAliyunConfigured {
            throw AliyunError.missingCredentials
        }

        let regionCfg = AliyunRegionConfig(syncRegionsCSV: regionsCSV.trimmingCharacters(in: .whitespacesAndNewlines))
        aliyunRegionConfig = regionCfg
        Self.saveJSON(regionCfg, key: Keys.aliyunRegionConfig, to: userDefaults)
        aliyunErrorMessage = nil
        reloadCredentialState()
    }

    func clearAliyunCredentials() {
        secretStore.deleteSecret(account: SecretAccount.aliyunCredentialsJSON)
        aliyunSummary = nil
        aliyunErrorMessage = nil
        syncErrorByProvider[.aliyun] = nil
        userDefaults.removeObject(forKey: Keys.cachedAliyun)
        reloadCredentialState()
    }

    func saveAzureCredentials(
        environment: AzureCloudEnvironment,
        tenantId: String,
        clientId: String,
        clientSecret: String,
        subscriptionIdsCSV: String
    ) throws {
        let existing = readAzureCredentials(environment: environment)
        let resolvedTenant = tenantId.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedClient = clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let inputSecret = clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSecret = inputSecret.isEmpty ? (existing?.clientSecret ?? "") : inputSecret
        let resolvedSubs = subscriptionIdsCSV.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !resolvedTenant.isEmpty, !resolvedClient.isEmpty, !resolvedSecret.isEmpty else {
            throw AzureError.missingCredentials
        }

        let creds = AzureCredentials(
            environment: environment,
            tenantId: resolvedTenant,
            clientId: resolvedClient,
            clientSecret: resolvedSecret,
            subscriptionIdsCSV: resolvedSubs
        )
        guard !creds.subscriptionIds.isEmpty else {
            throw AzureError.invalidSubscriptionIds
        }

        let encoded = try JSONEncoder().encode(creds)
        try secretStore.saveSecret(String(decoding: encoded, as: UTF8.self), account: environment.keychainAccount)
        switch environment {
        case .global: azureGlobalErrorMessage = nil
        case .china: azureChinaErrorMessage = nil
        }
        reloadCredentialState()
    }

    func clearAzureCredentials(environment: AzureCloudEnvironment) {
        secretStore.deleteSecret(account: environment.keychainAccount)
        switch environment {
        case .global:
            azureGlobalSummary = nil
            azureGlobalErrorMessage = nil
            userDefaults.removeObject(forKey: Keys.cachedAzureGlobal)
        case .china:
            azureChinaSummary = nil
            azureChinaErrorMessage = nil
            userDefaults.removeObject(forKey: Keys.cachedAzureChina)
        }
        syncErrorByProvider[.azure] = nil
        reloadCredentialState()
    }

    // MARK: - 拉取账单（全局一键刷新跳过收费的 AWS Cost Explorer，AWS 保留独立手动查询按钮）

    func refreshAllFreeBilling() async {
        reloadCredentialState()
        let doReady = isDigitalOceanConfigured
        let gcpReady = isGCPBillingConfigured
        let vultrReady = isVultrConfigured
        let aliyunReady = isAliyunConfigured
        let azureGlobalReady = isAzureGlobalConfigured
        let azureChinaReady = isAzureChinaConfigured

        async let t1: Void = { if doReady { await self.refreshDigitalOceanBilling() } }()
        async let t2: Void = { if gcpReady { await self.refreshGCPBilling() } }()
        async let t3: Void = { if vultrReady { await self.refreshVultrBilling() } }()
        async let t4: Void = { if aliyunReady { await self.refreshAliyunBilling() } }()
        async let t5: Void = { if azureGlobalReady { await self.refreshAzureBilling(environment: .global) } }()
        async let t6: Void = { if azureChinaReady { await self.refreshAzureBilling(environment: .china) } }()
        _ = await (t1, t2, t3, t4, t5, t6)
    }

    func refreshAllAzureBilling() async {
        reloadCredentialState()
        let globalReady = isAzureGlobalConfigured
        let chinaReady = isAzureChinaConfigured
        async let t1: Void = { if globalReady { await self.refreshAzureBilling(environment: .global) } }()
        async let t2: Void = { if chinaReady { await self.refreshAzureBilling(environment: .china) } }()
        _ = await (t1, t2)
    }

    func refreshAzureBilling(environment: AzureCloudEnvironment) async {
        guard let creds = readAzureCredentials(environment: environment) else {
            let msg = AzureError.missingCredentials.localizedDescription
            switch environment {
            case .global: azureGlobalErrorMessage = msg
            case .china: azureChinaErrorMessage = msg
            }
            return
        }

        switch environment {
        case .global:
            isLoadingAzureGlobal = true
            azureGlobalErrorMessage = nil
        case .china:
            isLoadingAzureChina = true
            azureChinaErrorMessage = nil
        }
        defer {
            switch environment {
            case .global: isLoadingAzureGlobal = false
            case .china: isLoadingAzureChina = false
            }
        }

        do {
            let summary = try await azureClient.fetchCurrentMonthBilling(credentials: creds)
            switch environment {
            case .global:
                azureGlobalSummary = summary
                Self.saveJSON(summary, key: Keys.cachedAzureGlobal, to: userDefaults)
            case .china:
                azureChinaSummary = summary
                Self.saveJSON(summary, key: Keys.cachedAzureChina, to: userDefaults)
            }
            HapticService.notification(.success)
        } catch {
            switch environment {
            case .global: azureGlobalErrorMessage = error.localizedDescription
            case .china: azureChinaErrorMessage = error.localizedDescription
            }
            HapticService.notification(.error)
        }
    }

    func refreshDigitalOceanBilling() async {
        guard let token = secretStore.readSecret(account: SecretAccount.digitalOceanToken), !token.isEmpty else {
            doErrorMessage = DigitalOceanError.missingToken.localizedDescription
            return
        }
        isLoadingDO = true
        doErrorMessage = nil
        defer { isLoadingDO = false }

        do {
            let summary = try await doClient.fetchBillingSummary(token: token)
            doSummary = summary
            Self.saveJSON(summary, key: Keys.cachedDO, to: userDefaults)
            HapticService.notification(.success)
        } catch {
            doErrorMessage = error.localizedDescription
            HapticService.notification(.error)
        }
    }

    func refreshGCPBilling() async {
        guard let rawJSON = secretStore.readSecret(account: SecretAccount.gcpServiceAccountJSON),
              gcpConfig.hasBillingTable else {
            gcpErrorMessage = GCPBillingError.missingCredentials.localizedDescription
            return
        }
        isLoadingGCP = true
        gcpErrorMessage = nil
        defer { isLoadingGCP = false }

        do {
            let saKey = try GCPBillingService.parseServiceAccountJSON(rawJSON)
            let summary = try await gcpBillingClient.fetchCurrentMonthBilling(serviceAccount: saKey, config: gcpConfig)
            gcpSummary = summary
            Self.saveJSON(summary, key: Keys.cachedGCP, to: userDefaults)
            HapticService.notification(.success)
        } catch {
            gcpErrorMessage = error.localizedDescription
            HapticService.notification(.error)
        }
    }

    func refreshVultrBilling() async {
        guard let apiKey = secretStore.readSecret(account: SecretAccount.vultrAPIKey), !apiKey.isEmpty else {
            vultrErrorMessage = VultrError.missingAPIKey.localizedDescription
            return
        }
        isLoadingVultr = true
        vultrErrorMessage = nil
        defer { isLoadingVultr = false }

        do {
            let summary = try await vultrClient.fetchBillingSummary(apiKey: apiKey)
            vultrSummary = summary
            Self.saveJSON(summary, key: Keys.cachedVultr, to: userDefaults)
            HapticService.notification(.success)
        } catch {
            vultrErrorMessage = error.localizedDescription
            HapticService.notification(.error)
        }
    }

    func refreshAWSBilling() async {
        guard let creds = readAWSCredentials() else {
            awsErrorMessage = AWSError.missingCredentials.localizedDescription
            return
        }
        isLoadingAWS = true
        awsErrorMessage = nil
        defer { isLoadingAWS = false }

        do {
            let summary = try await awsClient.fetchCurrentMonthBilling(credentials: creds)
            awsSummary = summary
            Self.saveJSON(summary, key: Keys.cachedAWS, to: userDefaults)
            HapticService.notification(.success)
        } catch {
            awsErrorMessage = error.localizedDescription
            HapticService.notification(.error)
        }
    }

    func refreshAliyunBilling() async {
        guard let creds = readAliyunCredentials() else {
            aliyunErrorMessage = AliyunError.missingCredentials.localizedDescription
            return
        }
        isLoadingAliyun = true
        aliyunErrorMessage = nil
        defer { isLoadingAliyun = false }

        do {
            let summary = try await aliyunClient.fetchCurrentMonthBilling(credentials: creds)
            aliyunSummary = summary
            Self.saveJSON(summary, key: Keys.cachedAliyun, to: userDefaults)
            HapticService.notification(.success)
        } catch {
            aliyunErrorMessage = error.localizedDescription
            HapticService.notification(.error)
        }
    }

    // MARK: - 统一一键同步服务器实例预览（支持全部 5 大一等厂商）

    func fetchInstancesPreview(
        for provider: CloudProvider,
        existingServers: [ServerNode]
    ) async -> CloudNodeSyncPreview? {
        syncingProvider = provider
        syncErrorByProvider[provider] = nil
        defer { syncingProvider = nil }

        do {
            let fetched: [ServerNode]
            switch provider {
            case .digitalOcean:
                guard let token = secretStore.readSecret(account: SecretAccount.digitalOceanToken), !token.isEmpty else {
                    throw DigitalOceanError.missingToken
                }
                fetched = try await doClient.fetchDroplets(token: token)

            case .gcp:
                guard let rawJSON = secretStore.readSecret(account: SecretAccount.gcpServiceAccountJSON) else {
                    throw GCPBillingError.missingCredentials
                }
                let saKey = try GCPBillingService.parseServiceAccountJSON(rawJSON)
                let projects = gcpConfig.resolvedComputeProjects(defaultProjectId: saKey.projectId)
                fetched = try await gcpComputeClient.fetchInstances(serviceAccount: saKey, projectIds: projects)

            case .vultr:
                guard let apiKey = secretStore.readSecret(account: SecretAccount.vultrAPIKey), !apiKey.isEmpty else {
                    throw VultrError.missingAPIKey
                }
                fetched = try await vultrClient.fetchInstances(apiKey: apiKey)

            case .aws:
                guard let creds = readAWSCredentials() else {
                    throw AWSError.missingCredentials
                }
                fetched = try await awsClient.fetchInstances(credentials: creds, regions: awsRegionConfig.regionList)

            case .aliyun:
                guard let creds = readAliyunCredentials() else {
                    throw AliyunError.missingCredentials
                }
                fetched = try await aliyunClient.fetchInstances(credentials: creds, regions: aliyunRegionConfig.regionList)

            case .azure:
                let configuredCreds = [
                    readAzureCredentials(environment: .global),
                    readAzureCredentials(environment: .china)
                ].compactMap { $0 }
                guard !configuredCreds.isEmpty else {
                    throw AzureError.missingCredentials
                }
                var combined: [ServerNode] = []
                var lastError: Error?
                for creds in configuredCreds {
                    do {
                        let nodes = try await azureClient.fetchInstances(credentials: creds)
                        combined.append(contentsOf: nodes)
                    } catch AzureError.emptyInstances {
                        lastError = AzureError.emptyInstances
                    } catch {
                        if configuredCreds.count == 1 {
                            throw error
                        }
                        lastError = error
                    }
                }
                if combined.isEmpty {
                    throw lastError ?? AzureError.emptyInstances
                }
                fetched = combined

            case .other:
                return nil
            }

            // 优先根据每台实例的公网 IP 并发获取真实地理位置（查不到或内网 IP 自动回退机房坐标）
            let enriched = await enrichNodesWithIPGeoLocation(fetched)

            var matched = 0
            var newlyAdded = 0
            for node in enriched {
                if Self.findMatchingIndex(for: node, in: existingServers) != nil {
                    matched += 1
                } else {
                    newlyAdded += 1
                }
            }

            HapticService.impact(.light)
            return CloudNodeSyncPreview(
                provider: provider,
                importedNodes: enriched,
                matchedExistingCount: matched,
                newlyAddedCount: newlyAdded
            )
        } catch {
            syncErrorByProvider[provider] = error.localizedDescription
            HapticService.notification(.error)
            return nil
        }
    }

    private func enrichNodesWithIPGeoLocation(_ nodes: [ServerNode]) async -> [ServerNode] {
        let locator = geoLocator
        var updated = nodes

        await withTaskGroup(of: (Int, IPGeoLocationResult?).self) { group in
            for (index, node) in nodes.enumerated() {
                guard !node.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                group.addTask {
                    let result = try? await locator.locate(hostOrIP: node.ipAddress)
                    return (index, result)
                }
            }

            for await (index, result) in group {
                if let geo = result {
                    updated[index].latitude = geo.latitude
                    updated[index].longitude = geo.longitude
                    updated[index].regionName = RegionPreset.localizeRegionName(geo.displayRegionName)
                }
            }
        }

        return updated
    }

    // MARK: - 跨厂商智能去重匹配（支持全部 5 大一等厂商实例 ID 标签 + 同厂商 IP 匹配）

    static func findMatchingIndex(for incoming: ServerNode, in existing: [ServerNode]) -> Int? {
        if let tag = extractCloudInstanceTag(from: incoming.notes),
           let idx = existing.firstIndex(where: { extractCloudInstanceTag(from: $0.notes) == tag }) {
            return idx
        }
        let ip = incoming.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        if !ip.isEmpty,
           let idx = existing.firstIndex(where: {
               $0.provider == incoming.provider &&
               $0.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines) == ip
           }) {
            return idx
        }
        return nil
    }

    static func extractCloudInstanceTag(from notes: String) -> String? {
        let pattern = #"(DO Droplet #\d+|GCP VM #\d+|Vultr #[A-Za-z0-9\-]+|AWS EC2 #[A-Za-z0-9\-]+|AWS Lightsail #[^|]+|Aliyun ECS #[A-Za-z0-9\-]+|Aliyun SWAS #[A-Za-z0-9\-]+|Azure CN VM #[A-Za-z0-9\-]+|Azure VM #[A-Za-z0-9\-]+)"#
        guard let range = notes.range(of: pattern, options: .regularExpression) else {
            return nil
        }
        return String(notes[range]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - 辅助读写

    private func readAzureCredentials(environment: AzureCloudEnvironment) -> AzureCredentials? {
        guard let raw = secretStore.readSecret(account: environment.keychainAccount) else { return nil }
        return try? JSONDecoder().decode(AzureCredentials.self, from: Data(raw.utf8))
    }

    private func readAWSCredentials() -> AWSCredentials? {
        guard let raw = secretStore.readSecret(account: SecretAccount.awsCredentialsJSON) else { return nil }
        return try? JSONDecoder().decode(AWSCredentials.self, from: Data(raw.utf8))
    }

    private func readAliyunCredentials() -> AliyunCredentials? {
        guard let raw = secretStore.readSecret(account: SecretAccount.aliyunCredentialsJSON) else { return nil }
        return try? JSONDecoder().decode(AliyunCredentials.self, from: Data(raw.utf8))
    }

    private static func maskKey(_ key: String) -> String {
        guard key.count > 8 else { return L10n.tr("common.configured_keychain") }
        return "\(key.prefix(4))••••\(key.suffix(4))"
    }

    private static func saveJSON<T: Encodable>(_ value: T, key: String, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(value) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadJSON<T: Decodable>(_ type: T.Type, key: String, from defaults: UserDefaults) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
