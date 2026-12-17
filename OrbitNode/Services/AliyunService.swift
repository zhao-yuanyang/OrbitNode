import CryptoKit
import Foundation

enum AliyunError: LocalizedError {
    case missingCredentials
    case unauthorized(detail: String)
    case apiError(code: String, message: String)
    case decodingError(String)
    case emptyInstances(regions: [String])

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingCredentials:
            return isEN
                ? "Please configure Alibaba Cloud RAM AccessKey ID and AccessKey Secret first."
                : "请先配置阿里云 RAM 子账号 AccessKey ID 与 AccessKey Secret。"
        case .unauthorized(let detail):
            return isEN
                ? "Alibaba Cloud auth or RAM permission error: \(detail)"
                : "阿里云鉴权或 RAM 权限不足：\(detail)"
        case .apiError(let code, let message):
            return isEN
                ? "Alibaba Cloud API error (\(code)): \(message)"
                : "阿里云接口返回错误（\(code)）：\(message)"
        case .decodingError(let detail):
            return isEN
                ? "Failed to parse Alibaba Cloud response: \(detail)"
                : "解析阿里云响应失败：\(detail)"
        case .emptyInstances(let regions):
            return isEN
                ? "No ECS or SWAS instances found in regions: \(regions.joined(separator: ", "))."
                : "在区域 \(regions.joined(separator: ", ")) 下未发现 ECS 或轻量应用服务器实例。"
        }
    }
}

protocol AliyunClient: Sendable {
    func fetchCurrentMonthBilling(credentials: AliyunCredentials) async throws -> AliyunBillingSummary
    func fetchInstances(credentials: AliyunCredentials, regions: [String]) async throws -> [ServerNode]
}

struct AliyunService: AliyunClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - 1. BSSOpenApi 账户余额 + 本月账单总览（免费调用）

    func fetchCurrentMonthBilling(credentials: AliyunCredentials) async throws -> AliyunBillingSummary {
        try validate(credentials)

        let cycleFormatter = DateFormatter()
        cycleFormatter.locale = Locale(identifier: "en_US_POSIX")
        cycleFormatter.dateFormat = "yyyy-MM"
        let billingCycle = cycleFormatter.string(from: Date())

        let balanceReq = Self.makeSignedRequest(
            host: "business.aliyuncs.com",
            action: "QueryAccountBalance",
            version: "2017-12-14",
            queryParams: [:],
            credentials: credentials
        )
        let billReq = Self.makeSignedRequest(
            host: "business.aliyuncs.com",
            action: "QueryBillOverview",
            version: "2017-12-14",
            queryParams: ["BillingCycle": billingCycle],
            credentials: credentials
        )

        async let balanceResult = performRequest(balanceReq)
        async let billResult = performRequest(billReq)

        let balanceData = try await balanceResult
        let billData = try await billResult

        let balance = try Self.parseAccountBalanceResponse(balanceData)
        let overview = try Self.parseBillOverviewResponse(billData, billingCycle: billingCycle)

        return AliyunBillingSummary(
            billingCycle: billingCycle,
            availableBalance: balance.availableAmount,
            monthTotalPretax: overview.totalPretax,
            monthTotalDiscount: overview.totalDiscount,
            currency: overview.currency.isEmpty ? balance.currency : overview.currency,
            items: overview.items,
            fetchedAt: Date()
        )
    }

    // MARK: - 2. 跨区域同步 ECS + 轻量应用服务器 SWAS

    func fetchInstances(credentials: AliyunCredentials, regions: [String]) async throws -> [ServerNode] {
        try validate(credentials)
        let targetRegions = regions.isEmpty ? AliyunRegionConfig().regionList : regions

        var collected: [ServerNode] = []
        var firstError: Error?

        await withTaskGroup(of: (nodes: [ServerNode], error: Error?).self) { group in
            for region in targetRegions {
                group.addTask {
                    do {
                        let ecs = try await fetchECSInstances(credentials: credentials, region: region)
                        return (ecs, nil)
                    } catch {
                        return ([], error)
                    }
                }
                group.addTask {
                    do {
                        let swas = try await fetchSWASInstances(credentials: credentials, region: region)
                        return (swas, nil)
                    } catch {
                        return ([], error)
                    }
                }
            }

            for await result in group {
                collected.append(contentsOf: result.nodes)
                if firstError == nil, let err = result.error {
                    firstError = err
                }
            }
        }

        if collected.isEmpty {
            if let firstError {
                throw firstError
            }
            throw AliyunError.emptyInstances(regions: targetRegions)
        }

        collected.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return collected
    }

    private func fetchECSInstances(credentials: AliyunCredentials, region: String) async throws -> [ServerNode] {
        let req = Self.makeSignedRequest(
            host: "ecs.\(region).aliyuncs.com",
            action: "DescribeInstances",
            version: "2014-05-26",
            queryParams: [
                "RegionId": region,
                "PageSize": "100"
            ],
            credentials: credentials
        )
        let data = try await performRequest(req)
        return try Self.parseECSInstancesResponse(data, defaultRegion: region)
    }

    private func fetchSWASInstances(credentials: AliyunCredentials, region: String) async throws -> [ServerNode] {
        let req = Self.makeSignedRequest(
            host: "swas.\(region).aliyuncs.com",
            action: "ListInstances",
            version: "2020-06-01",
            queryParams: [
                "RegionId": region,
                "PageSize": "100"
            ],
            credentials: credentials
        )
        let data = try await performRequest(req)
        return try Self.parseSWASInstancesResponse(data, defaultRegion: region)
    }

    private func performRequest(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AliyunError.apiError(code: "Network", message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        if !(200...299).contains(http.statusCode) {
            if let err = try? JSONDecoder().decode(AliyunErrorEnvelopeDTO.self, from: data),
               let code = err.code, !code.isEmpty {
                let message = err.message ?? code
                if http.statusCode == 401 || http.statusCode == 403 || code.contains("Forbidden") || code.contains("InvalidAccessKey") || code.contains("SignatureDoesNotMatch") {
                    throw AliyunError.unauthorized(detail: "\(code): \(message)")
                }
                throw AliyunError.apiError(code: code, message: message)
            }
            throw AliyunError.apiError(
                code: "HTTP \(http.statusCode)",
                message: HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            )
        }

        return data
    }

    private func validate(_ credentials: AliyunCredentials) throws {
        if credentials.accessKeyId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || credentials.accessKeySecret.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AliyunError.missingCredentials
        }
    }

    // MARK: - 原生零依赖阿里云 V3 签名（ACS3-HMAC-SHA256）

    static func makeSignedRequest(
        host: String,
        action: String,
        version: String,
        queryParams: [String: String],
        credentials: AliyunCredentials,
        date: Date = Date(),
        nonce: String = UUID().uuidString
    ) -> URLRequest {
        let dateFormatter = DateFormatter()
        dateFormatter.locale = Locale(identifier: "en_US_POSIX")
        dateFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        dateFormatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss'Z'"
        let timestamp = dateFormatter.string(from: date)

        let emptyPayloadHash = sha256Hex(Data())

        let encodedPairs: [(String, String)] = queryParams
            .map { (rfc3986Encode($0.key), rfc3986Encode($0.value)) }
            .sorted { lhs, rhs in
                lhs.0 == rhs.0 ? lhs.1 < rhs.1 : lhs.0 < rhs.0
            }
        let canonicalQueryString = encodedPairs.map { "\($0.0)=\($0.1)" }.joined(separator: "&")

        let headersMap: [String: String] = [
            "host": host,
            "x-acs-action": action,
            "x-acs-content-sha256": emptyPayloadHash,
            "x-acs-date": timestamp,
            "x-acs-signature-nonce": nonce,
            "x-acs-version": version
        ]

        let sortedHeaderKeys = headersMap.keys.sorted()
        let canonicalHeaders = sortedHeaderKeys.map { "\($0):\(headersMap[$0]!)\n" }.joined()
        let signedHeaders = sortedHeaderKeys.joined(separator: ";")

        let canonicalRequest = [
            "GET",
            "/",
            canonicalQueryString,
            canonicalHeaders,
            signedHeaders,
            emptyPayloadHash
        ].joined(separator: "\n")

        let stringToSign = "ACS3-HMAC-SHA256\n\(sha256Hex(Data(canonicalRequest.utf8)))"
        let signature = hmacSHA256Hex(
            key: Data(credentials.accessKeySecret.utf8),
            data: Data(stringToSign.utf8)
        )
        let authorization = "ACS3-HMAC-SHA256 Credential=\(credentials.accessKeyId),SignedHeaders=\(signedHeaders),Signature=\(signature)"

        let urlString = canonicalQueryString.isEmpty
            ? "https://\(host)/"
            : "https://\(host)/?\(canonicalQueryString)"
        var request = URLRequest(url: URL(string: urlString)!)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue(host, forHTTPHeaderField: "host")
        request.setValue(action, forHTTPHeaderField: "x-acs-action")
        request.setValue(version, forHTTPHeaderField: "x-acs-version")
        request.setValue(timestamp, forHTTPHeaderField: "x-acs-date")
        request.setValue(nonce, forHTTPHeaderField: "x-acs-signature-nonce")
        request.setValue(emptyPayloadHash, forHTTPHeaderField: "x-acs-content-sha256")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }

    static func rfc3986Encode(_ string: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.~")
        return string.addingPercentEncoding(withAllowedCharacters: allowed) ?? string
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func hmacSHA256Hex(key: Data, data: Data) -> String {
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: SymmetricKey(data: key))
        return mac.map { String(format: "%02x", $0) }.joined()
    }

    // MARK: - 响应解析（便于单元测试）

    static func parseAccountBalanceResponse(_ data: Data) throws -> (availableAmount: Double, currency: String) {
        do {
            let dto = try JSONDecoder().decode(AliyunBalanceResponseDTO.self, from: data)
            if let success = dto.success, !success {
                throw AliyunError.apiError(
                    code: dto.code ?? "Error",
                    message: dto.message ?? (L10n.isEnglish ? "Failed to query balance" : "查询余额失败")
                )
            }
            let amountStr = (dto.data?.availableAmount ?? "0").replacingOccurrences(of: ",", with: "")
            return (Double(amountStr) ?? 0, dto.data?.currency ?? "CNY")
        } catch let err as AliyunError {
            throw err
        } catch {
            throw AliyunError.decodingError(error.localizedDescription)
        }
    }

    static func parseBillOverviewResponse(
        _ data: Data,
        billingCycle: String
    ) throws -> (totalPretax: Double, totalDiscount: Double, currency: String, items: [AliyunBillingLineItem]) {
        do {
            let dto = try JSONDecoder().decode(AliyunBillOverviewResponseDTO.self, from: data)
            if let success = dto.success, !success {
                throw AliyunError.apiError(
                    code: dto.code ?? "Error",
                    message: dto.message ?? (L10n.isEnglish ? "Failed to query monthly bill" : "查询月账单失败")
                )
            }

            let rawItems = dto.data?.items?.item ?? []
            var grouped: [String: (pretax: Double, discount: Double, currency: String)] = [:]
            var totalPretax: Double = 0
            var totalDiscount: Double = 0
            var currency = "CNY"

            for entry in rawItems {
                let name = entry.productName ?? entry.productDetail ?? (L10n.isEnglish ? "Other Services" : "其他服务")
                let pretax = entry.pretaxAmount ?? 0
                let discount = entry.invoiceDiscount ?? 0
                let curr = entry.currency ?? "CNY"
                currency = curr
                totalPretax += pretax
                totalDiscount += discount

                var acc = grouped[name] ?? (0, 0, curr)
                acc.pretax += pretax
                acc.discount += discount
                grouped[name] = acc
            }

            let items = grouped
                .map { key, value in
                    AliyunBillingLineItem(
                        id: "\(billingCycle)-\(key)",
                        productName: key,
                        pretaxAmount: value.pretax,
                        discountAmount: value.discount,
                        currency: value.currency
                    )
                }
                .filter { abs($0.pretaxAmount) >= 0.001 || abs($0.discountAmount) >= 0.001 }
                .sorted { $0.pretaxAmount > $1.pretaxAmount }

            return (totalPretax, totalDiscount, currency, items)
        } catch let err as AliyunError {
            throw err
        } catch {
            throw AliyunError.decodingError(error.localizedDescription)
        }
    }

    static func parseECSInstancesResponse(_ data: Data, defaultRegion: String) throws -> [ServerNode] {
        do {
            let dto = try JSONDecoder().decode(AliyunECSResponseDTO.self, from: data)
            let list = dto.instances?.instance ?? []
            return list.map { inst in
                let region = inst.regionId ?? defaultRegion
                let coord = RegionPreset.aliyunCoordinate(for: region)
                let publicIP = inst.publicIpAddress?.ipAddress?.first(where: { !$0.isEmpty })
                    ?? inst.eipAddress?.ipAddress?.nilIfEmpty
                    ?? inst.vpcAttributes?.privateIpAddress?.ipAddress?.first
                    ?? ""
                let name = (inst.instanceName?.isEmpty == false ? inst.instanceName! : inst.instanceId)
                let memoryGB = max(0.25, Double(inst.memory ?? 1024) / 1024.0)
                let renewalDate = inst.expiredTime.flatMap(ServerDateParser.parse)
                let cycle: BillingCycle = inst.instanceChargeType == "PrePaid" ? .monthly : .payAsYouGo

                var notes: [String] = ["Aliyun ECS #\(inst.instanceId)"]
                if let type = inst.instanceType, !type.isEmpty { notes.append(ServerNotesLocalizer.field(.spec, value: type)) }
                if let os = inst.osName, !os.isEmpty { notes.append(ServerNotesLocalizer.field(.os, value: os)) }
                if let status = inst.status, !status.isEmpty { notes.append(ServerNotesLocalizer.field(.status, value: status)) }

                return ServerNode(
                    name: name,
                    provider: .aliyun,
                    regionName: coord.regionName,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    ipAddress: publicIP,
                    port: 22,
                    cpuCores: max(1, inst.cpu ?? 1),
                    memoryGB: memoryGB,
                    diskGB: 40,
                    monthlyTrafficGB: nil,
                    price: 0,
                    currency: .cny,
                    billingCycle: cycle,
                    renewalDate: renewalDate,
                    notes: notes.joined(separator: " | "),
                    isSample: false
                )
            }
        } catch {
            throw AliyunError.decodingError(error.localizedDescription)
        }
    }

    static func parseSWASInstancesResponse(_ data: Data, defaultRegion: String) throws -> [ServerNode] {
        do {
            let dto = try JSONDecoder().decode(AliyunSWASResponseDTO.self, from: data)
            let list = dto.instances ?? []
            return list.map { inst in
                let region = inst.regionId ?? defaultRegion
                let coord = RegionPreset.aliyunCoordinate(for: region)
                let ip = (inst.publicIpAddress?.isEmpty == false ? inst.publicIpAddress : nil)
                    ?? inst.innerIpAddress
                    ?? ""
                let name = (inst.instanceName?.isEmpty == false ? inst.instanceName! : inst.instanceId)
                let renewalDate = inst.expiredTime.flatMap(ServerDateParser.parse)

                var notes: [String] = ["Aliyun SWAS #\(inst.instanceId)"]
                if let plan = inst.planId, !plan.isEmpty { notes.append(ServerNotesLocalizer.field(.plan, value: plan)) }
                if let status = inst.status, !status.isEmpty { notes.append(ServerNotesLocalizer.field(.status, value: status)) }

                return ServerNode(
                    name: name,
                    provider: .aliyun,
                    regionName: coord.regionName,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    ipAddress: ip,
                    port: 22,
                    cpuCores: max(1, inst.resourceSpec?.cpu ?? 1),
                    memoryGB: max(0.5, inst.resourceSpec?.memory ?? 1.0),
                    diskGB: max(20, inst.resourceSpec?.diskSize ?? 40),
                    monthlyTrafficGB: (inst.resourceSpec?.flow ?? 0) > 0 ? inst.resourceSpec?.flow : nil,
                    price: 0,
                    currency: .cny,
                    billingCycle: .monthly,
                    renewalDate: renewalDate,
                    notes: notes.joined(separator: " | "),
                    isSample: false
                )
            }
        } catch {
            throw AliyunError.decodingError(error.localizedDescription)
        }
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

// MARK: - DTO

private struct AliyunErrorEnvelopeDTO: Decodable {
    let code: String?
    let message: String?
    enum CodingKeys: String, CodingKey {
        case code = "Code"
        case message = "Message"
    }
}

private struct AliyunBalanceResponseDTO: Decodable {
    let success: Bool?
    let code: String?
    let message: String?
    let data: AliyunBalanceDataDTO?
    enum CodingKeys: String, CodingKey {
        case success = "Success"
        case code = "Code"
        case message = "Message"
        case data = "Data"
    }
}

private struct AliyunBalanceDataDTO: Decodable {
    let availableAmount: String?
    let currency: String?
    enum CodingKeys: String, CodingKey {
        case availableAmount = "AvailableAmount"
        case currency = "Currency"
    }
}

private struct AliyunBillOverviewResponseDTO: Decodable {
    let success: Bool?
    let code: String?
    let message: String?
    let data: AliyunBillOverviewDataDTO?
    enum CodingKeys: String, CodingKey {
        case success = "Success"
        case code = "Code"
        case message = "Message"
        case data = "Data"
    }
}

private struct AliyunBillOverviewDataDTO: Decodable {
    let items: AliyunBillOverviewItemsDTO?
    enum CodingKeys: String, CodingKey { case items = "Items" }
}

private struct AliyunBillOverviewItemsDTO: Decodable {
    let item: [AliyunBillOverviewEntryDTO]?
    enum CodingKeys: String, CodingKey { case item = "Item" }
}

private struct AliyunBillOverviewEntryDTO: Decodable {
    let productName: String?
    let productDetail: String?
    let pretaxAmount: Double?
    let invoiceDiscount: Double?
    let currency: String?

    enum CodingKeys: String, CodingKey {
        case productName = "ProductName"
        case productDetail = "ProductDetail"
        case pretaxAmount = "PretaxAmount"
        case invoiceDiscount = "InvoiceDiscount"
        case currency = "Currency"
    }
}

private struct AliyunECSResponseDTO: Decodable {
    let instances: AliyunECSInstancesContainerDTO?
    enum CodingKeys: String, CodingKey { case instances = "Instances" }
}

private struct AliyunECSInstancesContainerDTO: Decodable {
    let instance: [AliyunECSInstanceDTO]?
    enum CodingKeys: String, CodingKey { case instance = "Instance" }
}

private struct AliyunECSInstanceDTO: Decodable {
    let instanceId: String
    let instanceName: String?
    let regionId: String?
    let instanceType: String?
    let osName: String?
    let status: String?
    let cpu: Int?
    let memory: Int?
    let expiredTime: String?
    let instanceChargeType: String?
    let publicIpAddress: AliyunIPListDTO?
    let eipAddress: AliyunEIPDTO?
    let vpcAttributes: AliyunVpcAttributesDTO?

    enum CodingKeys: String, CodingKey {
        case instanceId = "InstanceId"
        case instanceName = "InstanceName"
        case regionId = "RegionId"
        case instanceType = "InstanceType"
        case osName = "OSName"
        case status = "Status"
        case cpu = "Cpu"
        case memory = "Memory"
        case expiredTime = "ExpiredTime"
        case instanceChargeType = "InstanceChargeType"
        case publicIpAddress = "PublicIpAddress"
        case eipAddress = "EipAddress"
        case vpcAttributes = "VpcAttributes"
    }
}

private struct AliyunIPListDTO: Decodable {
    let ipAddress: [String]?
    enum CodingKeys: String, CodingKey { case ipAddress = "IpAddress" }
}

private struct AliyunEIPDTO: Decodable {
    let ipAddress: String?
    enum CodingKeys: String, CodingKey { case ipAddress = "IpAddress" }
}

private struct AliyunVpcAttributesDTO: Decodable {
    let privateIpAddress: AliyunIPListDTO?
    enum CodingKeys: String, CodingKey { case privateIpAddress = "PrivateIpAddress" }
}

private struct AliyunSWASResponseDTO: Decodable {
    let instances: [AliyunSWASInstanceDTO]?
    enum CodingKeys: String, CodingKey { case instances = "Instances" }
}

private struct AliyunSWASInstanceDTO: Decodable {
    let instanceId: String
    let instanceName: String?
    let regionId: String?
    let publicIpAddress: String?
    let innerIpAddress: String?
    let planId: String?
    let status: String?
    let expiredTime: String?
    let resourceSpec: AliyunSWASResourceSpecDTO?

    enum CodingKeys: String, CodingKey {
        case instanceId = "InstanceId"
        case instanceName = "InstanceName"
        case regionId = "RegionId"
        case publicIpAddress = "PublicIpAddress"
        case innerIpAddress = "InnerIpAddress"
        case planId = "PlanId"
        case status = "Status"
        case expiredTime = "ExpiredTime"
        case resourceSpec = "ResourceSpec"
    }
}

private struct AliyunSWASResourceSpecDTO: Decodable {
    let cpu: Int?
    let memory: Double?
    let diskSize: Int?
    let flow: Int?

    enum CodingKeys: String, CodingKey {
        case cpu = "Cpu"
        case memory = "Memory"
        case diskSize = "DiskSize"
        case flow = "Flow"
    }
}
