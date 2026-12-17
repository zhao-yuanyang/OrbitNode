import Foundation

enum DigitalOceanError: LocalizedError {
    case missingToken
    case unauthorized(scopeHint: String)
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case emptyDroplets

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingToken:
            return isEN ? "Please configure your DigitalOcean API Token first." : "请先配置 DigitalOcean API Token。"
        case .unauthorized(let scopeHint):
            return isEN
                ? "DigitalOcean auth failed (401/403): verify your token and ensure \(scopeHint) scope is enabled."
                : "DigitalOcean 鉴权失败（401/403）：请检查 Token 是否有效，并确认已勾选 \(scopeHint) 权限。"
        case .httpError(let code, let message):
            return isEN
                ? "DigitalOcean API error (HTTP \(code)): \(message)"
                : "DigitalOcean 接口返回错误（HTTP \(code)）：\(message)"
        case .decodingError(let detail):
            return isEN
                ? "Failed to parse DigitalOcean response: \(detail)"
                : "解析 DigitalOcean 响应数据失败：\(detail)"
        case .emptyDroplets:
            return isEN
                ? "No Droplets found in this DigitalOcean account."
                : "当前 DigitalOcean 账号下未找到任何 Droplet 实例。"
        }
    }
}

protocol DigitalOceanClient: Sendable {
    func fetchBillingSummary(token: String) async throws -> DigitalOceanBillingSummary
    func fetchDroplets(token: String) async throws -> [ServerNode]
}

struct DigitalOceanService: DigitalOceanClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchBillingSummary(token: String) async throws -> DigitalOceanBillingSummary {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw DigitalOceanError.missingToken
        }

        let balanceURL = URL(string: "https://api.digitalocean.com/v2/customers/my/balance")!
        let historyURL = URL(string: "https://api.digitalocean.com/v2/customers/my/billing_history?per_page=10")!

        async let balanceData = performGET(url: balanceURL, token: trimmed, scopeHint: "billing:read")
        async let historyDataOpt: Data? = try? performGET(url: historyURL, token: trimmed, scopeHint: "billing:read")

        let resolvedBalanceData = try await balanceData
        let resolvedHistoryData = await historyDataOpt

        let balance = try Self.parseBalanceResponse(resolvedBalanceData)
        let history = resolvedHistoryData.flatMap { try? Self.parseBillingHistoryResponse($0) } ?? []

        return DigitalOceanBillingSummary(
            monthToDateUsage: balance.monthToDateUsage,
            monthToDateBalance: balance.monthToDateBalance,
            accountBalance: balance.accountBalance,
            generatedAt: balance.generatedAt,
            recentHistory: history,
            fetchedAt: Date()
        )
    }

    func fetchDroplets(token: String) async throws -> [ServerNode] {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw DigitalOceanError.missingToken
        }

        var allNodes: [ServerNode] = []
        var nextURL: URL? = URL(string: "https://api.digitalocean.com/v2/droplets?per_page=200")
        var pageCount = 0

        while let url = nextURL, pageCount < 10 {
            pageCount += 1
            let data = try await performGET(url: url, token: trimmed, scopeHint: "droplet:read")
            let page = try Self.parseDropletsPage(data)
            allNodes.append(contentsOf: page.nodes)
            nextURL = page.nextURL
        }

        guard !allNodes.isEmpty else {
            throw DigitalOceanError.emptyDroplets
        }
        return allNodes
    }

    private func performGET(url: URL, token: String, scopeHint: String) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw DigitalOceanError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        switch httpResponse.statusCode {
        case 200...299:
            return data
        case 401, 403:
            throw DigitalOceanError.unauthorized(scopeHint: scopeHint)
        default:
            let message = Self.extractAPIErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw DigitalOceanError.httpError(statusCode: httpResponse.statusCode, message: message)
        }
    }

    // MARK: - 纯解析函数（便于单元测试验证）

    static func parseBalanceResponse(_ data: Data) throws -> (
        monthToDateUsage: Double,
        monthToDateBalance: Double,
        accountBalance: Double,
        generatedAt: Date?
    ) {
        do {
            let dto = try JSONDecoder().decode(DOBalanceDTO.self, from: data)
            return (
                monthToDateUsage: dto.monthToDateUsage.value,
                monthToDateBalance: dto.monthToDateBalance.value,
                accountBalance: dto.accountBalance.value,
                generatedAt: dto.generatedAt.flatMap(ServerDateParser.parse)
            )
        } catch {
            throw DigitalOceanError.decodingError(error.localizedDescription)
        }
    }

    static func parseBillingHistoryResponse(_ data: Data) throws -> [DigitalOceanBillingHistoryItem] {
        do {
            let dto = try JSONDecoder().decode(DOBillingHistoryResponseDTO.self, from: data)
            return dto.billingHistory.enumerated().map { index, entry in
                let uniqueID = entry.invoiceUUID ?? entry.invoiceID ?? "\(entry.date ?? "")-\(index)"
                return DigitalOceanBillingHistoryItem(
                    id: uniqueID,
                    description: entry.description ?? entry.type ?? (L10n.isEnglish ? "Billing Entry" : "账单记录"),
                    amount: entry.amount.value,
                    date: entry.date.flatMap(ServerDateParser.parse),
                    type: entry.type ?? "Entry"
                )
            }
        } catch {
            throw DigitalOceanError.decodingError(error.localizedDescription)
        }
    }

    static func parseDropletsPage(_ data: Data) throws -> (nodes: [ServerNode], nextURL: URL?) {
        do {
            let dto = try JSONDecoder().decode(DODropletsResponseDTO.self, from: data)
            let nodes = dto.droplets.map { droplet -> ServerNode in
                let coord = RegionPreset.digitalOceanCoordinate(
                    for: droplet.region.slug,
                    fallbackName: droplet.region.name
                )
                let ip = droplet.networks.v4.first(where: { $0.type == "public" })?.ipAddress
                    ?? droplet.networks.v6.first(where: { $0.type == "public" })?.ipAddress
                    ?? droplet.networks.v4.first?.ipAddress
                    ?? ""

                let memoryGB = max(0.25, Double(droplet.memory) / 1024.0)
                let transferGB: Int?
                if let transferTB = droplet.size?.transfer, transferTB > 0 {
                    transferGB = Int((transferTB * 1000.0).rounded())
                } else {
                    transferGB = nil
                }

                var noteParts: [String] = ["DO Droplet #\(droplet.id)"]
                if let image = droplet.image {
                    let os = [image.distribution, image.name].compactMap { $0 }.joined(separator: " ")
                    if !os.isEmpty { noteParts.append(ServerNotesLocalizer.field(.os, value: os)) }
                }
                if let slug = droplet.sizeSlug, !slug.isEmpty {
                    noteParts.append(ServerNotesLocalizer.field(.spec, value: slug))
                }
                if let status = droplet.status, !status.isEmpty {
                    noteParts.append(ServerNotesLocalizer.field(.status, value: status))
                }
                if !droplet.tags.isEmpty {
                    noteParts.append(ServerNotesLocalizer.field(.tags, value: droplet.tags.joined(separator: ", ")))
                }

                return ServerNode(
                    name: droplet.name,
                    provider: .digitalOcean,
                    regionName: coord.regionName,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    ipAddress: ip,
                    port: 22,
                    cpuCores: max(1, droplet.vcpus),
                    memoryGB: memoryGB,
                    diskGB: max(1, droplet.disk),
                    monthlyTrafficGB: transferGB,
                    price: droplet.size?.priceMonthly ?? 0,
                    currency: .usd,
                    billingCycle: .monthly,
                    renewalDate: nil,
                    notes: noteParts.joined(separator: " | "),
                    isSample: false
                )
            }

            let nextURL = dto.links?.pages?.next.flatMap(URL.init(string:))
            return (nodes, nextURL)
        } catch {
            throw DigitalOceanError.decodingError(error.localizedDescription)
        }
    }

    private static func extractAPIErrorMessage(from data: Data) -> String? {
        struct ErrorDTO: Decodable { let message: String? }
        return try? JSONDecoder().decode(ErrorDTO.self, from: data).message
    }
}

// MARK: - DTO 定义

private struct FlexibleDouble: Decodable {
    let value: Double

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let num = try? container.decode(Double.self) {
            self.value = num
        } else if let str = try? container.decode(String.self), let num = Double(str) {
            self.value = num
        } else {
            self.value = 0
        }
    }
}

private struct DOBalanceDTO: Decodable {
    let monthToDateBalance: FlexibleDouble
    let accountBalance: FlexibleDouble
    let monthToDateUsage: FlexibleDouble
    let generatedAt: String?

    enum CodingKeys: String, CodingKey {
        case monthToDateBalance = "month_to_date_balance"
        case accountBalance = "account_balance"
        case monthToDateUsage = "month_to_date_usage"
        case generatedAt = "generated_at"
    }
}

private struct DOBillingHistoryResponseDTO: Decodable {
    let billingHistory: [DOBillingHistoryEntryDTO]

    enum CodingKeys: String, CodingKey {
        case billingHistory = "billing_history"
    }
}

private struct DOBillingHistoryEntryDTO: Decodable {
    let description: String?
    let amount: FlexibleDouble
    let invoiceID: String?
    let invoiceUUID: String?
    let date: String?
    let type: String?

    enum CodingKeys: String, CodingKey {
        case description, amount, date, type
        case invoiceID = "invoice_id"
        case invoiceUUID = "invoice_uuid"
    }
}

private struct DODropletsResponseDTO: Decodable {
    let droplets: [DODropletDTO]
    let links: DOLinksDTO?
}

private struct DOLinksDTO: Decodable {
    let pages: DOPagesDTO?
}

private struct DOPagesDTO: Decodable {
    let next: String?
}

private struct DODropletDTO: Decodable {
    let id: Int
    let name: String
    let memory: Int
    let vcpus: Int
    let disk: Int
    let status: String?
    let tags: [String]
    let sizeSlug: String?
    let image: DOImageDTO?
    let size: DOSizeDTO?
    let region: DORegionDTO
    let networks: DONetworksDTO

    enum CodingKeys: String, CodingKey {
        case id, name, memory, vcpus, disk, status, tags, image, size, region, networks
        case sizeSlug = "size_slug"
    }
}

private struct DOImageDTO: Decodable {
    let distribution: String?
    let name: String?
}

private struct DOSizeDTO: Decodable {
    let priceMonthly: Double?
    let transfer: Double?

    enum CodingKeys: String, CodingKey {
        case priceMonthly = "price_monthly"
        case transfer
    }
}

private struct DORegionDTO: Decodable {
    let name: String
    let slug: String
}

private struct DONetworksDTO: Decodable {
    let v4: [DONetworkEntryDTO]
    let v6: [DONetworkEntryDTO]

    enum CodingKeys: String, CodingKey {
        case v4, v6
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.v4 = (try? container.decode([DONetworkEntryDTO].self, forKey: .v4)) ?? []
        self.v6 = (try? container.decode([DONetworkEntryDTO].self, forKey: .v6)) ?? []
    }
}

private struct DONetworkEntryDTO: Decodable {
    let ipAddress: String
    let type: String

    enum CodingKeys: String, CodingKey {
        case ipAddress = "ip_address"
        case type
    }
}
