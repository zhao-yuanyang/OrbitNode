import Foundation

enum VultrError: LocalizedError {
    case missingAPIKey
    case unauthorized
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case emptyInstances

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingAPIKey:
            return isEN ? "Please configure your Vultr API Key first." : "请先配置 Vultr API Key。"
        case .unauthorized:
            return isEN
                ? "Vultr auth failed (401/403): verify your API Key and check Vultr Access Control (IP allowlist)."
                : "Vultr 鉴权失败（401/403）：请检查 API Key 是否有效，并确认 Vultr Access Control（IP 白名单）允许当前网络访问。"
        case .httpError(let code, let message):
            return isEN
                ? "Vultr API error (HTTP \(code)): \(message)"
                : "Vultr 接口返回错误（HTTP \(code)）：\(message)"
        case .decodingError(let detail):
            return isEN
                ? "Failed to parse Vultr response: \(detail)"
                : "解析 Vultr 响应数据失败：\(detail)"
        case .emptyInstances:
            return isEN
                ? "No server instances found in this Vultr account."
                : "当前 Vultr 账号下未找到任何服务器实例。"
        }
    }
}

protocol VultrClient: Sendable {
    func fetchBillingSummary(apiKey: String) async throws -> VultrBillingSummary
    func fetchInstances(apiKey: String) async throws -> [ServerNode]
}

struct VultrService: VultrClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchBillingSummary(apiKey: String) async throws -> VultrBillingSummary {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw VultrError.missingAPIKey
        }

        let accountURL = URL(string: "https://api.vultr.com/v2/account")!
        let historyURL = URL(string: "https://api.vultr.com/v2/billing/history?per_page=10")!

        async let accountData = performGET(url: accountURL, apiKey: trimmed)
        async let historyDataOpt: Data? = try? performGET(url: historyURL, apiKey: trimmed)

        let resolvedAccount = try await accountData
        let resolvedHistory = await historyDataOpt

        let account = try Self.parseAccountResponse(resolvedAccount)
        let history = resolvedHistory.flatMap { try? Self.parseBillingHistoryResponse($0) } ?? []

        return VultrBillingSummary(
            balance: account.balance,
            pendingCharges: account.pendingCharges,
            lastPaymentAmount: account.lastPaymentAmount,
            lastPaymentDate: account.lastPaymentDate,
            recentHistory: history,
            fetchedAt: Date()
        )
    }

    func fetchInstances(apiKey: String) async throws -> [ServerNode] {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw VultrError.missingAPIKey
        }

        // 并行获取套餐价格映射表（用于自动补全月费，若失败也不阻塞同步）
        async let planPrices: [String: Double] = fetchPlanPriceMap(apiKey: trimmed)

        var rawInstances: [VultrInstanceDTO] = []
        var cursor: String?
        var pageCount = 0

        repeat {
            pageCount += 1
            var components = URLComponents(string: "https://api.vultr.com/v2/instances")!
            var items = [URLQueryItem(name: "per_page", value: "500")]
            if let cursor, !cursor.isEmpty {
                items.append(URLQueryItem(name: "cursor", value: cursor))
            }
            components.queryItems = items

            let data = try await performGET(url: components.url!, apiKey: trimmed)
            let dto = try decodeInstancesPage(data)
            rawInstances.append(contentsOf: dto.instances)
            let next = dto.meta?.links?.next ?? ""
            cursor = next.isEmpty ? nil : next
        } while cursor != nil && pageCount < 10

        guard !rawInstances.isEmpty else {
            throw VultrError.emptyInstances
        }

        let prices = await planPrices
        return Self.mapInstances(rawInstances, planMonthlyCost: prices)
    }

    private func fetchPlanPriceMap(apiKey: String) async -> [String: Double] {
        guard let url = URL(string: "https://api.vultr.com/v2/plans?per_page=500"),
              let data = try? await performGET(url: url, apiKey: apiKey),
              let dto = try? JSONDecoder().decode(VultrPlansResponseDTO.self, from: data) else {
            return [:]
        }
        var map: [String: Double] = [:]
        for plan in dto.plans {
            map[plan.id] = plan.monthlyCost
        }
        return map
    }

    private func performGET(url: URL, apiKey: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw VultrError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        switch httpResponse.statusCode {
        case 200...299:
            return data
        case 401, 403:
            throw VultrError.unauthorized
        default:
            struct ErrDTO: Decodable { let error: String? }
            let message = (try? JSONDecoder().decode(ErrDTO.self, from: data).error)
                ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw VultrError.httpError(statusCode: httpResponse.statusCode, message: message)
        }
    }

    private func decodeInstancesPage(_ data: Data) throws -> VultrInstancesResponseDTO {
        do {
            return try JSONDecoder().decode(VultrInstancesResponseDTO.self, from: data)
        } catch {
            throw VultrError.decodingError(error.localizedDescription)
        }
    }

    // MARK: - 纯解析方法（便于单元测试）

    static func parseAccountResponse(_ data: Data) throws -> (
        balance: Double,
        pendingCharges: Double,
        lastPaymentAmount: Double,
        lastPaymentDate: Date?
    ) {
        do {
            let dto = try JSONDecoder().decode(VultrAccountEnvelopeDTO.self, from: data)
            let acct = dto.account
            return (
                balance: acct.balance ?? 0,
                pendingCharges: acct.pendingCharges ?? 0,
                lastPaymentAmount: acct.lastPaymentAmount ?? 0,
                lastPaymentDate: acct.lastPaymentDate.flatMap(ServerDateParser.parse)
            )
        } catch {
            throw VultrError.decodingError(error.localizedDescription)
        }
    }

    static func parseBillingHistoryResponse(_ data: Data) throws -> [VultrBillingHistoryItem] {
        do {
            let dto = try JSONDecoder().decode(VultrBillingHistoryEnvelopeDTO.self, from: data)
            return dto.billingHistory.map { entry in
                VultrBillingHistoryItem(
                    id: "\(entry.id)",
                    description: entry.description ?? entry.type ?? (L10n.isEnglish ? "Billing Entry" : "账单记录"),
                    amount: entry.amount ?? 0,
                    date: entry.date.flatMap(ServerDateParser.parse),
                    type: entry.type ?? "charge"
                )
            }
        } catch {
            throw VultrError.decodingError(error.localizedDescription)
        }
    }

    static func parseInstancesResponse(
        _ data: Data,
        planMonthlyCost: [String: Double] = [:]
    ) throws -> [ServerNode] {
        do {
            let dto = try JSONDecoder().decode(VultrInstancesResponseDTO.self, from: data)
            return mapInstances(dto.instances, planMonthlyCost: planMonthlyCost)
        } catch {
            throw VultrError.decodingError(error.localizedDescription)
        }
    }

    private static func mapInstances(
        _ list: [VultrInstanceDTO],
        planMonthlyCost: [String: Double]
    ) -> [ServerNode] {
        list.map { item in
            let coord = RegionPreset.vultrCoordinate(for: item.region ?? "")
            let name = (item.label?.isEmpty == false ? item.label : nil)
                ?? (item.hostname?.isEmpty == false ? item.hostname : nil)
                ?? "Vultr-\(item.id.prefix(6))"
            let ip = (item.mainIP?.isEmpty == false && item.mainIP != "0.0.0.0")
                ? item.mainIP!
                : (item.v6MainIP ?? "")
            let memoryGB = max(0.25, Double(item.ram ?? 1024) / 1024.0)
            let monthlyPrice = item.plan.flatMap { planMonthlyCost[$0] } ?? 0

            var noteParts: [String] = ["Vultr #\(item.id)"]
            if let os = item.os, !os.isEmpty { noteParts.append(ServerNotesLocalizer.field(.os, value: os)) }
            if let plan = item.plan, !plan.isEmpty { noteParts.append(ServerNotesLocalizer.field(.plan, value: plan)) }
            if let status = item.powerStatus ?? item.status, !status.isEmpty { noteParts.append(ServerNotesLocalizer.field(.status, value: status)) }
            if let tags = item.tags, !tags.isEmpty { noteParts.append(ServerNotesLocalizer.field(.tags, value: tags.joined(separator: ", "))) }

            return ServerNode(
                name: name,
                provider: .vultr,
                regionName: coord.regionName,
                latitude: coord.latitude,
                longitude: coord.longitude,
                ipAddress: ip,
                port: 22,
                cpuCores: max(1, item.vcpuCount ?? 1),
                memoryGB: memoryGB,
                diskGB: max(1, item.disk ?? 25),
                monthlyTrafficGB: (item.allowedBandwidth ?? 0) > 0 ? item.allowedBandwidth : nil,
                price: monthlyPrice,
                currency: .usd,
                billingCycle: monthlyPrice > 0 ? .monthly : .payAsYouGo,
                renewalDate: nil,
                notes: noteParts.joined(separator: " | "),
                isSample: false
            )
        }
    }
}

// MARK: - DTO

private struct VultrAccountEnvelopeDTO: Decodable {
    let account: VultrAccountDTO
}

private struct VultrAccountDTO: Decodable {
    let balance: Double?
    let pendingCharges: Double?
    let lastPaymentDate: String?
    let lastPaymentAmount: Double?

    enum CodingKeys: String, CodingKey {
        case balance
        case pendingCharges = "pending_charges"
        case lastPaymentDate = "last_payment_date"
        case lastPaymentAmount = "last_payment_amount"
    }
}

private struct VultrBillingHistoryEnvelopeDTO: Decodable {
    let billingHistory: [VultrBillingHistoryEntryDTO]

    enum CodingKeys: String, CodingKey {
        case billingHistory = "billing_history"
    }
}

private struct VultrBillingHistoryEntryDTO: Decodable {
    let id: Int
    let date: String?
    let type: String?
    let description: String?
    let amount: Double?
}

private struct VultrInstancesResponseDTO: Decodable {
    let instances: [VultrInstanceDTO]
    let meta: VultrMetaDTO?
}

private struct VultrMetaDTO: Decodable {
    let links: VultrLinksDTO?
}

private struct VultrLinksDTO: Decodable {
    let next: String?
}

private struct VultrInstanceDTO: Decodable {
    let id: String
    let os: String?
    let ram: Int?
    let disk: Int?
    let mainIP: String?
    let v6MainIP: String?
    let vcpuCount: Int?
    let region: String?
    let plan: String?
    let label: String?
    let hostname: String?
    let status: String?
    let powerStatus: String?
    let allowedBandwidth: Int?
    let tags: [String]?

    enum CodingKeys: String, CodingKey {
        case id, os, ram, disk, region, plan, label, hostname, status, tags
        case mainIP = "main_ip"
        case v6MainIP = "v6_main_ip"
        case vcpuCount = "vcpu_count"
        case powerStatus = "power_status"
        case allowedBandwidth = "allowed_bandwidth"
    }
}

private struct VultrPlansResponseDTO: Decodable {
    let plans: [VultrPlanDTO]
}

private struct VultrPlanDTO: Decodable {
    let id: String
    let monthlyCost: Double

    enum CodingKeys: String, CodingKey {
        case id
        case monthlyCost = "monthly_cost"
    }
}
