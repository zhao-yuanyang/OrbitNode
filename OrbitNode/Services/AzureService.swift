import Foundation

enum AzureError: LocalizedError {
    case missingCredentials
    case invalidSubscriptionIds
    case oauthError(statusCode: Int, message: String)
    case unauthorized
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case emptyInstances

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingCredentials:
            return isEN
                ? "Please fill in Azure Tenant ID, Client ID, Client Secret, and Subscription ID first."
                : "请先完整填写 Azure Tenant ID、Client ID、Client Secret 与 Subscription ID。"
        case .invalidSubscriptionIds:
            return isEN
                ? "Please enter at least one valid Azure Subscription ID."
                : "请至少填写一个有效的 Azure Subscription ID。"
        case .oauthError(let code, let message):
            return isEN
                ? "Azure Entra ID authentication failed (HTTP \(code)): \(message)"
                : "Azure Entra ID 鉴权失败（HTTP \(code)）：\(message)"
        case .unauthorized:
            return isEN
                ? "Azure API denied access (401/403). Verify the Service Principal has Reader (for VMs) and Cost Management Reader (for billing) on the subscription."
                : "Azure 接口无访问权限（401/403）：请确认服务主体在目标订阅下已授予「读者 / Reader」与「成本管理读者 / Cost Management Reader」只读角色。"
        case .httpError(let code, let message):
            return isEN
                ? "Azure API error (HTTP \(code)): \(message)"
                : "Azure 接口错误（HTTP \(code)）：\(message)"
        case .decodingError(let detail):
            return isEN
                ? "Failed to parse Azure response: \(detail)"
                : "解析 Azure 响应数据失败：\(detail)"
        case .emptyInstances:
            return isEN
                ? "No Azure Virtual Machines found in the configured subscription(s)."
                : "在已配置的 Azure 订阅中未找到任何虚拟机实例。"
        }
    }
}

protocol AzureClient: Sendable {
    func fetchCurrentMonthBilling(credentials: AzureCredentials) async throws -> AzureBillingSummary
    func fetchInstances(credentials: AzureCredentials) async throws -> [ServerNode]
}

/// 原生 Microsoft Azure REST 客户端，同时支持国际版（Azure Global）与中国版（世纪互联 21Vianet）。
struct AzureService: AzureClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - 1. 本月账单（Azure Cost Management Query API，免费）

    func fetchCurrentMonthBilling(credentials: AzureCredentials) async throws -> AzureBillingSummary {
        let subs = credentials.subscriptionIds
        guard !subs.isEmpty else { throw AzureError.invalidSubscriptionIds }

        let token = try await requestAccessToken(credentials: credentials)
        let baseURL = credentials.environment.managementBaseURL

        var costByService: [String: Double] = [:]
        var resolvedCurrency = credentials.environment.defaultCurrency
        var totalCost = 0.0

        for subId in subs {
            let result = try await querySubscriptionMonthCost(
                baseURL: baseURL,
                subscriptionId: subId,
                accessToken: token,
                fallbackCurrency: credentials.environment.defaultCurrency
            )
            totalCost += result.total
            if !result.currency.isEmpty {
                resolvedCurrency = result.currency
            }
            for item in result.items {
                costByService[item.serviceName, default: 0] += item.amount
            }
        }

        let mergedItems = costByService
            .filter { abs($0.value) > 0.0001 }
            .map { AzureBillingLineItem(id: $0.key, serviceName: $0.key, amount: $0.value, currency: resolvedCurrency) }
            .sorted { $0.amount > $1.amount }

        return AzureBillingSummary(
            environment: credentials.environment,
            subscriptionCount: subs.count,
            totalCost: totalCost,
            currency: resolvedCurrency,
            items: mergedItems,
            fetchedAt: Date()
        )
    }

    private func querySubscriptionMonthCost(
        baseURL: String,
        subscriptionId: String,
        accessToken: String,
        fallbackCurrency: String
    ) async throws -> (total: Double, currency: String, items: [AzureBillingLineItem]) {
        guard let encodedSub = subscriptionId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(baseURL)/subscriptions/\(encodedSub)/providers/Microsoft.CostManagement/query?api-version=2023-11-01") else {
            throw AzureError.invalidSubscriptionIds
        }

        // 优先使用新版 "Cost" 列；部分中国版/旧 EA 订阅要求 "PreTaxCost"，遇 400 时自动回退一次
        do {
            return try await executeCostQuery(
                url: url,
                accessToken: accessToken,
                costColumnName: "Cost",
                fallbackCurrency: fallbackCurrency
            )
        } catch AzureError.httpError(let code, let message)
            where code == 400 && (message.localizedCaseInsensitiveContains("cost") || message.localizedCaseInsensitiveContains("column") || message.localizedCaseInsensitiveContains("aggregation")) {
            return try await executeCostQuery(
                url: url,
                accessToken: accessToken,
                costColumnName: "PreTaxCost",
                fallbackCurrency: fallbackCurrency
            )
        }
    }

    private func executeCostQuery(
        url: URL,
        accessToken: String,
        costColumnName: String,
        fallbackCurrency: String
    ) async throws -> (total: Double, currency: String, items: [AzureBillingLineItem]) {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let body: [String: Any] = [
            "type": "ActualCost",
            "timeframe": "MonthToDate",
            "dataset": [
                "granularity": "None",
                "aggregation": [
                    "totalCost": [
                        "name": costColumnName,
                        "function": "Sum"
                    ]
                ],
                "grouping": [
                    [
                        "type": "Dimension",
                        "name": "ServiceName"
                    ]
                ]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AzureError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        switch http.statusCode {
        case 200...299:
            return try Self.parseCostManagementResponse(data, fallbackCurrency: fallbackCurrency)
        case 401, 403:
            throw AzureError.unauthorized
        default:
            let message = Self.extractAzureErrorMessage(from: data)
                ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw AzureError.httpError(statusCode: http.statusCode, message: message)
        }
    }

    // MARK: - 2. 一键同步虚拟机实例（ARM Compute + Network，免费）

    func fetchInstances(credentials: AzureCredentials) async throws -> [ServerNode] {
        let subs = credentials.subscriptionIds
        guard !subs.isEmpty else { throw AzureError.invalidSubscriptionIds }

        let token = try await requestAccessToken(credentials: credentials)
        let baseURL = credentials.environment.managementBaseURL
        var allNodes: [ServerNode] = []

        for subId in subs {
            guard let encodedSub = subId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) else {
                continue
            }
            let vmURL = "\(baseURL)/subscriptions/\(encodedSub)/providers/Microsoft.Compute/virtualMachines?api-version=2024-03-01&statusOnly=true"
            let nicURL = "\(baseURL)/subscriptions/\(encodedSub)/providers/Microsoft.Network/networkInterfaces?api-version=2023-11-01"
            let pipURL = "\(baseURL)/subscriptions/\(encodedSub)/providers/Microsoft.Network/publicIPAddresses?api-version=2023-11-01"

            async let vmsFetch = fetchAllARMValues(initialURL: vmURL, accessToken: token, expectedBaseURL: baseURL)
            async let nicsFetch = fetchAllARMValues(initialURL: nicURL, accessToken: token, expectedBaseURL: baseURL)
            async let pipsFetch = fetchAllARMValues(initialURL: pipURL, accessToken: token, expectedBaseURL: baseURL)

            let (vmPages, nicPages, pipPages) = try await (vmsFetch, nicsFetch, pipsFetch)
            let subNodes = try Self.buildServerNodes(
                vmPages: vmPages,
                nicPages: nicPages,
                publicIPPages: pipPages,
                environment: credentials.environment,
                subscriptionId: subId
            )
            allNodes.append(contentsOf: subNodes)
        }

        guard !allNodes.isEmpty else {
            throw AzureError.emptyInstances
        }
        return allNodes
    }

    private func fetchAllARMValues(
        initialURL: String,
        accessToken: String,
        expectedBaseURL: String
    ) async throws -> [Data] {
        var pages: [Data] = []
        var nextURLString: String? = initialURL
        var pageCount = 0
        let expectedHost = URL(string: expectedBaseURL)?.host?.lowercased()

        while let currentURLString = nextURLString, pageCount < 10 {
            pageCount += 1
            guard let url = URL(string: currentURLString),
                  url.scheme?.lowercased() == "https",
                  url.host?.lowercased() == expectedHost else {
                break
            }

            var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
            request.httpMethod = "GET"
            request.timeoutInterval = 20
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw AzureError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
            }

            switch http.statusCode {
            case 200...299:
                pages.append(data)
                if let pageMeta = try? JSONDecoder().decode(ARMNextLinkDTO.self, from: data),
                   let next = pageMeta.nextLink, !next.isEmpty {
                    nextURLString = next
                } else {
                    nextURLString = nil
                }
            case 401, 403:
                throw AzureError.unauthorized
            default:
                let message = Self.extractAzureErrorMessage(from: data)
                    ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
                throw AzureError.httpError(statusCode: http.statusCode, message: message)
            }
        }

        return pages
    }

    // MARK: - 3. Microsoft Entra ID OAuth2 Client Credentials

    func requestAccessToken(credentials: AzureCredentials) async throws -> String {
        let tenant = credentials.tenantId.trimmingCharacters(in: .whitespacesAndNewlines)
        let clientId = credentials.clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let clientSecret = credentials.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tenant.isEmpty, !clientId.isEmpty, !clientSecret.isEmpty else {
            throw AzureError.missingCredentials
        }

        let request = try Self.makeOAuthTokenRequest(credentials: credentials)
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AzureError.oauthError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        struct TokenResponse: Decodable {
            let accessToken: String?
            let error: String?
            let errorDescription: String?

            enum CodingKeys: String, CodingKey {
                case accessToken = "access_token"
                case error
                case errorDescription = "error_description"
            }
        }

        let decoded = try? JSONDecoder().decode(TokenResponse.self, from: data)
        guard (200...299).contains(http.statusCode), let token = decoded?.accessToken, !token.isEmpty else {
            let msg = decoded?.errorDescription ?? decoded?.error ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            throw AzureError.oauthError(statusCode: http.statusCode, message: msg)
        }
        return token
    }

    static func makeOAuthTokenRequest(credentials: AzureCredentials) throws -> URLRequest {
        let tenant = credentials.tenantId.trimmingCharacters(in: .whitespacesAndNewlines)
        let clientId = credentials.clientId.trimmingCharacters(in: .whitespacesAndNewlines)
        let clientSecret = credentials.clientSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !tenant.isEmpty, !clientId.isEmpty, !clientSecret.isEmpty,
              let encodedTenant = tenant.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed),
              let url = URL(string: "\(credentials.environment.authorityHost)/\(encodedTenant)/oauth2/v2.0/token") else {
            throw AzureError.missingCredentials
        }

        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let params: [(String, String)] = [
            ("grant_type", "client_credentials"),
            ("client_id", clientId),
            ("client_secret", clientSecret),
            ("scope", credentials.environment.oauthScope)
        ]
        let bodyString = params
            .map { "\(formEncode($0.0))=\(formEncode($0.1))" }
            .joined(separator: "&")
        request.httpBody = Data(bodyString.utf8)
        return request
    }

    // MARK: - 4. 纯解析工具（便于单元测试）

    static func parseCostManagementResponse(
        _ data: Data,
        fallbackCurrency: String = "USD"
    ) throws -> (total: Double, currency: String, items: [AzureBillingLineItem]) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let props = root["properties"] as? [String: Any],
              let columns = props["columns"] as? [[String: Any]],
              let rows = props["rows"] as? [[Any]] else {
            throw AzureError.decodingError(L10n.isEnglish ? "Missing properties.columns or rows" : "缺少 properties.columns 或 rows 字段")
        }

        let colNames = columns.map { ($0["name"] as? String ?? "").lowercased() }
        let costIdx = colNames.firstIndex(where: { $0 == "cost" || $0 == "pretaxcost" || $0 == "totalcost" }) ?? 0
        let serviceIdx = colNames.firstIndex(where: { $0 == "servicename" || $0 == "meter" }) ?? (colNames.count > 1 ? 1 : -1)
        let currencyIdx = colNames.firstIndex(where: { $0 == "currency" }) ?? -1

        var resolvedCurrency = fallbackCurrency
        var byService: [String: Double] = [:]
        var total = 0.0

        for row in rows {
            guard costIdx >= 0, costIdx < row.count else { continue }
            let amount: Double
            if let num = row[costIdx] as? Double {
                amount = num
            } else if let num = row[costIdx] as? NSNumber {
                amount = num.doubleValue
            } else if let str = row[costIdx] as? String, let parsed = Double(str) {
                amount = parsed
            } else {
                continue
            }

            if currencyIdx >= 0, currencyIdx < row.count,
               let curr = row[currencyIdx] as? String, !curr.isEmpty {
                resolvedCurrency = curr.uppercased()
            }

            let rawService: String
            if serviceIdx >= 0, serviceIdx < row.count,
               let name = row[serviceIdx] as? String,
               !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                rawService = name.trimmingCharacters(in: .whitespacesAndNewlines)
            } else {
                rawService = L10n.isEnglish ? "Other Azure Services" : "其他 Azure 服务"
            }

            total += amount
            byService[rawService, default: 0] += amount
        }

        let items = byService
            .filter { abs($0.value) > 0.0001 }
            .map { AzureBillingLineItem(id: $0.key, serviceName: $0.key, amount: $0.value, currency: resolvedCurrency) }
            .sorted { $0.amount > $1.amount }

        return (total, resolvedCurrency, items)
    }

    static func parseVirtualMachinesResponse(
        vmData: Data,
        nicData: Data,
        publicIPData: Data,
        environment: AzureCloudEnvironment,
        subscriptionId: String
    ) throws -> [ServerNode] {
        try buildServerNodes(
            vmPages: [vmData],
            nicPages: [nicData],
            publicIPPages: [publicIPData],
            environment: environment,
            subscriptionId: subscriptionId
        )
    }

    static func buildServerNodes(
        vmPages: [Data],
        nicPages: [Data],
        publicIPPages: [Data],
        environment: AzureCloudEnvironment,
        subscriptionId: String
    ) throws -> [ServerNode] {
        let decoder = JSONDecoder()

        // 1. 构建 Public IP ID -> IPv4 映射
        var publicIPByID: [String: String] = [:]
        for data in publicIPPages {
            let page = try decodeOrWrap(ARMPublicIPListDTO.self, from: data, decoder: decoder)
            for pip in page.value {
                if let ip = pip.properties?.ipAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !ip.isEmpty {
                    publicIPByID[pip.id.lowercased()] = ip
                }
            }
        }

        // 2. 构建 NIC ID -> (publicIP, privateIP) 映射
        var nicAddressByID: [String: (publicIP: String?, privateIP: String?)] = [:]
        for data in nicPages {
            let page = try decodeOrWrap(ARMNetworkInterfaceListDTO.self, from: data, decoder: decoder)
            for nic in page.value {
                var foundPublic: String?
                var foundPrivate: String?
                for cfg in nic.properties?.ipConfigurations ?? [] {
                    if foundPublic == nil,
                       let pipID = cfg.properties?.publicIPAddress?.id?.lowercased(),
                       let resolved = publicIPByID[pipID] {
                        foundPublic = resolved
                    }
                    if foundPrivate == nil,
                       let priv = cfg.properties?.privateIPAddress?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !priv.isEmpty {
                        foundPrivate = priv
                    }
                }
                nicAddressByID[nic.id.lowercased()] = (foundPublic, foundPrivate)
            }
        }

        // 3. 解析 VM 并关联网卡 IP、区域坐标、规格与结构化备注
        var nodes: [ServerNode] = []
        let defaultCurrency: BillingCurrency = environment == .china ? .cny : .usd

        for data in vmPages {
            let page = try decodeOrWrap(ARMVirtualMachineListDTO.self, from: data, decoder: decoder)
            for vm in page.value {
                var publicIP: String?
                var privateIP: String?
                let nicRefs = (vm.properties?.networkProfile?.networkInterfaces ?? [])
                    .sorted { ($0.properties?.primary ?? false) && !($1.properties?.primary ?? false) }

                for nicRef in nicRefs {
                    guard let nicID = nicRef.id?.lowercased(),
                          let addr = nicAddressByID[nicID] else { continue }
                    if publicIP == nil { publicIP = addr.publicIP }
                    if privateIP == nil { privateIP = addr.privateIP }
                }

                let resolvedIP = publicIP ?? privateIP ?? ""
                guard !resolvedIP.isEmpty else { continue }

                let coord = RegionPreset.azureCoordinate(for: vm.location, environment: environment)
                let vmSize = vm.properties?.hardwareProfile?.vmSize ?? ""
                let specs = estimateSpecs(for: vmSize)
                let osType = vm.properties?.storageProfile?.osDisk?.osType
                    ?? (vm.properties?.osProfile?.windowsConfiguration != nil ? "Windows" : "Linux")
                let isWindows = osType.caseInsensitiveCompare("Windows") == .orderedSame
                let diskGB = max(1, vm.properties?.storageProfile?.osDisk?.diskSizeGB ?? (isWindows ? 127 : 30))

                let uniqueTagID = vm.properties?.vmId?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                    ? vm.properties!.vmId!
                    : vm.name
                let tagPrefix = environment == .china ? "Azure CN VM" : "Azure VM"

                var noteParts: [String] = [
                    "\(tagPrefix) #\(uniqueTagID)",
                    ServerNotesLocalizer.field(.region, value: vm.location)
                ]
                if !vmSize.isEmpty {
                    noteParts.append(ServerNotesLocalizer.field(.machine, value: vmSize))
                }
                if let img = vm.properties?.storageProfile?.imageReference {
                    let imgSummary = [img.offer, img.sku].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
                    if !imgSummary.isEmpty {
                        noteParts.append(ServerNotesLocalizer.field(.os, value: imgSummary))
                    } else {
                        noteParts.append(ServerNotesLocalizer.field(.os, value: osType))
                    }
                } else {
                    noteParts.append(ServerNotesLocalizer.field(.os, value: osType))
                }
                if let powerStatus = vm.properties?.instanceView?.statuses?
                    .first(where: { ($0.code ?? "").hasPrefix("PowerState/") }) {
                    let label = powerStatus.displayStatus ?? (powerStatus.code?.replacingOccurrences(of: "PowerState/", with: "") ?? "")
                    if !label.isEmpty {
                        noteParts.append(ServerNotesLocalizer.field(.status, value: label))
                    }
                }
                if publicIP == nil, let privateIP {
                    noteParts.append(ServerNotesLocalizer.field(.privateIPOnly, value: privateIP))
                }
                if !subscriptionId.isEmpty {
                    noteParts.append(ServerNotesLocalizer.field(.project, value: String(subscriptionId.prefix(8))))
                }

                nodes.append(
                    ServerNode(
                        name: vm.name,
                        provider: .azure,
                        regionName: coord.regionName,
                        latitude: coord.latitude,
                        longitude: coord.longitude,
                        ipAddress: resolvedIP,
                        port: isWindows ? 3389 : 22,
                        cpuCores: specs.cpu,
                        memoryGB: specs.memoryGB,
                        diskGB: diskGB,
                        monthlyTrafficGB: nil,
                        price: 0,
                        currency: defaultCurrency,
                        billingCycle: .payAsYouGo,
                        renewalDate: nil,
                        notes: noteParts.joined(separator: " | "),
                        isSample: false
                    )
                )
            }
        }

        return nodes
    }

    static func estimateSpecs(for vmSize: String) -> (cpu: Int, memoryGB: Double) {
        let key = vmSize.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let exact: [String: (Int, Double)] = [
            "standard_b1ls": (1, 0.5),
            "standard_b1s": (1, 1.0),
            "standard_b1ms": (1, 2.0),
            "standard_b2s": (2, 4.0),
            "standard_b2ms": (2, 8.0),
            "standard_b2ats_v2": (2, 1.0),
            "standard_b2pts_v2": (2, 1.0),
            "standard_b2als_v2": (2, 4.0),
            "standard_b2pls_v2": (2, 4.0),
            "standard_b4ms": (4, 16.0),
            "standard_b8ms": (8, 32.0),
            "standard_d2s_v3": (2, 8.0),
            "standard_d2s_v4": (2, 8.0),
            "standard_d2s_v5": (2, 8.0),
            "standard_d2as_v5": (2, 8.0),
            "standard_d2ps_v5": (2, 8.0),
            "standard_d4s_v3": (4, 16.0),
            "standard_d4s_v4": (4, 16.0),
            "standard_d4s_v5": (4, 16.0),
            "standard_d8s_v5": (8, 32.0),
            "standard_e2s_v5": (2, 16.0),
            "standard_e4s_v5": (4, 32.0),
            "standard_f2s_v2": (2, 4.0),
            "standard_f4s_v2": (4, 8.0),
            "standard_f8s_v2": (8, 16.0)
        ]
        if let hit = exact[key] {
            return hit
        }

        // 通用 Azure 命名规则解析（例如 Standard_D4s_v5 / Standard_E8as_v5 / Standard_F2s_v2）
        let pattern = #"standard_([a-z]+)(\d+)"#
        if let regex = try? NSRegularExpression(pattern: pattern),
           let match = regex.firstMatch(in: key, range: NSRange(key.startIndex..., in: key)),
           let familyRange = Range(match.range(at: 1), in: key),
           let cpuRange = Range(match.range(at: 2), in: key),
           let vcpu = Int(key[cpuRange]), vcpu > 0 {
            let family = String(key[familyRange])
            let ratio: Double
            if family.hasPrefix("e") || family.hasPrefix("m") {
                ratio = 8.0
            } else if family.hasPrefix("f") {
                ratio = 2.0
            } else {
                ratio = 4.0
            }
            return (vcpu, Double(vcpu) * ratio)
        }

        return (2, 4.0)
    }

    static func formEncode(_ value: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static func decodeOrWrap<T: Decodable>(_ type: T.Type, from data: Data, decoder: JSONDecoder) throws -> T {
        do {
            return try decoder.decode(type, from: data)
        } catch {
            throw AzureError.decodingError(error.localizedDescription)
        }
    }

    static func extractAzureErrorMessage(from data: Data) -> String? {
        struct ErrorWrapper: Decodable {
            struct Detail: Decodable {
                let code: String?
                let message: String?
            }
            let error: Detail?
            let message: String?
        }
        guard let parsed = try? JSONDecoder().decode(ErrorWrapper.self, from: data) else { return nil }
        if let msg = parsed.error?.message, !msg.isEmpty {
            return msg
        }
        return parsed.message
    }
}

// MARK: - Azure ARM DTOs

private struct ARMNextLinkDTO: Decodable {
    let nextLink: String?
}

private struct ARMVirtualMachineListDTO: Decodable {
    let value: [ARMVirtualMachineDTO]
}

private struct ARMVirtualMachineDTO: Decodable {
    struct Properties: Decodable {
        struct HardwareProfile: Decodable {
            let vmSize: String?
        }
        struct StorageProfile: Decodable {
            struct ImageReference: Decodable {
                let publisher: String?
                let offer: String?
                let sku: String?
            }
            struct OSDisk: Decodable {
                let osType: String?
                let diskSizeGB: Int?
            }
            let imageReference: ImageReference?
            let osDisk: OSDisk?
        }
        struct OSProfile: Decodable {
            struct EmptyConfig: Decodable {}
            let windowsConfiguration: EmptyConfig?
            let linuxConfiguration: EmptyConfig?
        }
        struct NetworkProfile: Decodable {
            struct NetworkInterfaceRef: Decodable {
                struct RefProperties: Decodable {
                    let primary: Bool?
                }
                let id: String?
                let properties: RefProperties?
            }
            let networkInterfaces: [NetworkInterfaceRef]?
        }
        struct InstanceView: Decodable {
            struct Status: Decodable {
                let code: String?
                let displayStatus: String?
            }
            let statuses: [Status]?
        }

        let vmId: String?
        let hardwareProfile: HardwareProfile?
        let storageProfile: StorageProfile?
        let osProfile: OSProfile?
        let networkProfile: NetworkProfile?
        let instanceView: InstanceView?
    }

    let id: String
    let name: String
    let location: String
    let properties: Properties?
}

private struct ARMNetworkInterfaceListDTO: Decodable {
    let value: [ARMNetworkInterfaceDTO]
}

private struct ARMNetworkInterfaceDTO: Decodable {
    struct Properties: Decodable {
        struct IPConfiguration: Decodable {
            struct IPConfigProps: Decodable {
                struct PublicIPRef: Decodable {
                    let id: String?
                }
                let privateIPAddress: String?
                let publicIPAddress: PublicIPRef?
            }
            let properties: IPConfigProps?
        }
        let ipConfigurations: [IPConfiguration]?
    }

    let id: String
    let properties: Properties?
}

private struct ARMPublicIPListDTO: Decodable {
    let value: [ARMPublicIPDTO]
}

private struct ARMPublicIPDTO: Decodable {
    struct Properties: Decodable {
        let ipAddress: String?
    }

    let id: String
    let properties: Properties?
}
