import CryptoKit
import Foundation

enum AWSError: LocalizedError {
    case missingCredentials
    case unauthorized(detail: String)
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case emptyInstances(regions: [String])

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingCredentials:
            return isEN
                ? "Please configure AWS IAM AccessKey ID and Secret Access Key first."
                : "请先配置 AWS IAM AccessKey ID 与 Secret Access Key。"
        case .unauthorized(let detail):
            return isEN
                ? "AWS auth or permission error: \(detail)"
                : "AWS 鉴权或权限不足：\(detail)"
        case .httpError(let code, let message):
            return isEN
                ? "AWS API error (HTTP \(code)): \(message)"
                : "AWS 接口返回错误（HTTP \(code)）：\(message)"
        case .decodingError(let detail):
            return isEN
                ? "Failed to parse AWS response: \(detail)"
                : "解析 AWS 响应失败：\(detail)"
        case .emptyInstances(let regions):
            return isEN
                ? "No running EC2 or Lightsail instances found in regions: \(regions.joined(separator: ", "))."
                : "在区域 \(regions.joined(separator: ", ")) 下未发现运行中的 EC2 或 Lightsail 实例。"
        }
    }
}

protocol AWSClient: Sendable {
    func fetchCurrentMonthBilling(credentials: AWSCredentials) async throws -> AWSBillingSummary
    func fetchInstances(credentials: AWSCredentials, regions: [String]) async throws -> [ServerNode]
}

struct AWSService: AWSClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: - 1. Cost Explorer 当月账单（注意：AWS 每次调用收费约 $0.01）

    func fetchCurrentMonthBilling(credentials: AWSCredentials) async throws -> AWSBillingSummary {
        try validate(credentials)

        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date()
        let startComponents = utcCalendar.dateComponents([.year, .month], from: now)
        let startDate = utcCalendar.date(from: startComponents) ?? now
        let tomorrow = utcCalendar.date(byAdding: .day, value: 1, to: now) ?? now.addingTimeInterval(86400)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyy-MM-dd"
        let startStr = formatter.string(from: startDate)
        let endStr = formatter.string(from: tomorrow)

        let bodyObject: [String: Any] = [
            "TimePeriod": ["Start": startStr, "End": endStr],
            "Granularity": "MONTHLY",
            "Metrics": ["UnblendedCost"],
            "GroupBy": [["Type": "DIMENSION", "Key": "SERVICE"]]
        ]
        let bodyData = try JSONSerialization.data(withJSONObject: bodyObject)

        let url = URL(string: "https://ce.us-east-1.amazonaws.com/")!
        let request = Self.signRequest(
            url: url,
            method: "POST",
            region: "us-east-1",
            service: "ce",
            headers: [
                "Content-Type": "application/x-amz-json-1.1",
                "X-Amz-Target": "AWSInsightsIndexService.GetCostAndUsage"
            ],
            body: bodyData,
            credentials: credentials
        )

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AWSError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        guard (200...299).contains(http.statusCode) else {
            let msg = Self.extractAWSErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if http.statusCode == 401 || http.statusCode == 403 {
                let hint = L10n.isEnglish
                    ? " (ensure IAM grants ce:GetCostAndUsage and Cost Explorer is enabled)"
                    : "（请确认 IAM 已授予 ce:GetCostAndUsage 且已开启 Cost Explorer）"
                throw AWSError.unauthorized(detail: "\(msg)\(hint)")
            }
            throw AWSError.httpError(statusCode: http.statusCode, message: msg)
        }

        return try Self.parseCostExplorerResponse(data, periodStart: startStr, periodEnd: endStr)
    }

    // MARK: - 2. 跨区域免费同步 EC2 + Lightsail 实例

    func fetchInstances(credentials: AWSCredentials, regions: [String]) async throws -> [ServerNode] {
        try validate(credentials)
        let targetRegions = regions.isEmpty ? AWSRegionConfig().regionList : regions

        var collected: [ServerNode] = []
        var firstAuthError: Error?

        await withTaskGroup(of: (nodes: [ServerNode], error: Error?).self) { group in
            for region in targetRegions {
                group.addTask {
                    do {
                        let ls = try await fetchLightsailInstances(credentials: credentials, region: region)
                        return (ls, nil)
                    } catch {
                        return ([], error)
                    }
                }
                group.addTask {
                    do {
                        let ec2 = try await fetchEC2Instances(credentials: credentials, region: region)
                        return (ec2, nil)
                    } catch {
                        return ([], error)
                    }
                }
            }

            for await result in group {
                collected.append(contentsOf: result.nodes)
                if firstAuthError == nil, let err = result.error {
                    firstAuthError = err
                }
            }
        }

        if collected.isEmpty {
            if let firstAuthError {
                throw firstAuthError
            }
            throw AWSError.emptyInstances(regions: targetRegions)
        }

        collected.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return collected
    }

    private func fetchLightsailInstances(credentials: AWSCredentials, region: String) async throws -> [ServerNode] {
        guard let url = URL(string: "https://lightsail.\(region).amazonaws.com/") else { return [] }
        let request = Self.signRequest(
            url: url,
            method: "POST",
            region: region,
            service: "lightsail",
            headers: [
                "Content-Type": "application/x-amz-json-1.1",
                "X-Amz-Target": "Lightsail_20161128.GetInstances"
            ],
            body: Data("{}".utf8),
            credentials: credentials
        )

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AWSError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid response" : "无效响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = Self.extractAWSErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if http.statusCode == 401 || http.statusCode == 403 {
                throw AWSError.unauthorized(detail: msg)
            }
            throw AWSError.httpError(statusCode: http.statusCode, message: msg)
        }

        return try Self.parseLightsailResponse(data, defaultRegion: region)
    }

    private func fetchEC2Instances(credentials: AWSCredentials, region: String) async throws -> [ServerNode] {
        guard let url = URL(string: "https://ec2.\(region).amazonaws.com/") else { return [] }
        let body = Data("Action=DescribeInstances&Version=2016-11-15".utf8)
        let request = Self.signRequest(
            url: url,
            method: "POST",
            region: region,
            service: "ec2",
            headers: [
                "Content-Type": "application/x-www-form-urlencoded; charset=utf-8"
            ],
            body: body,
            credentials: credentials
        )

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AWSError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid response" : "无效响应")
        }
        guard (200...299).contains(http.statusCode) else {
            let msg = Self.extractAWSErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: http.statusCode)
            if http.statusCode == 401 || http.statusCode == 403 {
                throw AWSError.unauthorized(detail: msg)
            }
            throw AWSError.httpError(statusCode: http.statusCode, message: msg)
        }

        return Self.parseEC2DescribeInstancesXML(data, region: region)
    }

    private func validate(_ credentials: AWSCredentials) throws {
        if credentials.accessKeyId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || credentials.secretAccessKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            throw AWSError.missingCredentials
        }
    }

    // MARK: - 原生零依赖 AWS Signature Version 4

    static func signRequest(
        url: URL,
        method: String,
        region: String,
        service: String,
        headers: [String: String],
        body: Data,
        credentials: AWSCredentials,
        date: Date = Date()
    ) -> URLRequest {
        let amzFormatter = DateFormatter()
        amzFormatter.locale = Locale(identifier: "en_US_POSIX")
        amzFormatter.timeZone = TimeZone(secondsFromGMT: 0)
        amzFormatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        let amzDate = amzFormatter.string(from: date)
        let dateStamp = String(amzDate.prefix(8))

        let host = url.host ?? ""
        let payloadHash = sha256Hex(body)

        var lowerHeaders: [String: String] = [
            "host": host,
            "x-amz-date": amzDate
        ]
        for (k, v) in headers {
            lowerHeaders[k.lowercased()] = v.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let sortedKeys = lowerHeaders.keys.sorted()
        let canonicalHeaders = sortedKeys.map { "\($0):\(lowerHeaders[$0]!)\n" }.joined()
        let signedHeaders = sortedKeys.joined(separator: ";")

        let canonicalURI = url.path.isEmpty ? "/" : url.path
        let canonicalQuery = url.query ?? ""

        let canonicalRequest = [
            method.uppercased(),
            canonicalURI,
            canonicalQuery,
            canonicalHeaders,
            signedHeaders,
            payloadHash
        ].joined(separator: "\n")

        let credentialScope = "\(dateStamp)/\(region)/\(service)/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            credentialScope,
            sha256Hex(Data(canonicalRequest.utf8))
        ].joined(separator: "\n")

        let kDate = hmacSHA256(key: Data("AWS4\(credentials.secretAccessKey)".utf8), data: Data(dateStamp.utf8))
        let kRegion = hmacSHA256(key: kDate, data: Data(region.utf8))
        let kService = hmacSHA256(key: kRegion, data: Data(service.utf8))
        let kSigning = hmacSHA256(key: kService, data: Data("aws4_request".utf8))
        let signature = hmacSHA256(key: kSigning, data: Data(stringToSign.utf8)).map { String(format: "%02x", $0) }.joined()

        let authorization = "AWS4-HMAC-SHA256 Credential=\(credentials.accessKeyId)/\(credentialScope), SignedHeaders=\(signedHeaders), Signature=\(signature)"

        var request = URLRequest(url: url)
        request.httpMethod = method.uppercased()
        request.timeoutInterval = 20
        request.httpBody = body
        request.setValue(host, forHTTPHeaderField: "Host")
        request.setValue(amzDate, forHTTPHeaderField: "X-Amz-Date")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")
        for (k, v) in headers {
            request.setValue(v, forHTTPHeaderField: k)
        }
        return request
    }

    private static func sha256Hex(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func hmacSHA256(key: Data, data: Data) -> Data {
        let symKey = SymmetricKey(data: key)
        let mac = HMAC<SHA256>.authenticationCode(for: data, using: symKey)
        return Data(mac)
    }

    // MARK: - 响应解析（便于单元测试）

    static func parseCostExplorerResponse(
        _ data: Data,
        periodStart: String,
        periodEnd: String,
        referenceDate: Date = Date()
    ) throws -> AWSBillingSummary {
        do {
            let dto = try JSONDecoder().decode(AWSCostExplorerDTO.self, from: data)
            var items: [AWSBillingLineItem] = []
            var total: Double = 0
            var currency = "USD"

            for result in dto.resultsByTime ?? [] {
                for (index, group) in (result.groups ?? []).enumerated() {
                    let serviceName = group.keys?.first ?? "Other"
                    let metric = group.metrics?["UnblendedCost"]
                    let amount = Double(metric?.amount ?? "0") ?? 0
                    let unit = metric?.unit ?? "USD"
                    currency = unit
                    total += amount
                    if abs(amount) >= 0.0001 {
                        items.append(AWSBillingLineItem(
                            id: "\(serviceName)-\(index)",
                            serviceName: serviceName,
                            amount: amount,
                            currency: unit
                        ))
                    }
                }
            }

            items.sort { $0.amount > $1.amount }
            return AWSBillingSummary(
                periodStart: periodStart,
                periodEnd: periodEnd,
                totalCost: total,
                currency: currency,
                items: items,
                fetchedAt: referenceDate
            )
        } catch {
            throw AWSError.decodingError(error.localizedDescription)
        }
    }

    static func parseLightsailResponse(_ data: Data, defaultRegion: String) throws -> [ServerNode] {
        do {
            let dto = try JSONDecoder().decode(AWSLightsailResponseDTO.self, from: data)
            return (dto.instances ?? []).map { item in
                let region = item.location?.regionName ?? defaultRegion
                let coord = RegionPreset.awsCoordinate(for: region)
                let totalDisk = (item.hardware?.disks ?? []).compactMap(\.sizeInGb).reduce(0, +)
                let transfer = item.networking?.monthlyTransfer?.gbPerMonthAllocated
                let ip = (item.publicIpAddress?.isEmpty == false ? item.publicIpAddress : nil)
                    ?? item.privateIpAddress
                    ?? ""

                var notes: [String] = ["AWS Lightsail #\(region)/\(item.name)"]
                if let bp = item.blueprintName, !bp.isEmpty { notes.append(ServerNotesLocalizer.field(.image, value: bp)) }
                if let bundle = item.bundleId, !bundle.isEmpty { notes.append(ServerNotesLocalizer.field(.plan, value: bundle)) }
                if let state = item.state?.name, !state.isEmpty { notes.append(ServerNotesLocalizer.field(.status, value: state)) }

                let estimatedPrice = estimateLightsailMonthlyPrice(bundleId: item.bundleId ?? "")

                return ServerNode(
                    name: item.name,
                    provider: .aws,
                    regionName: coord.regionName,
                    latitude: coord.latitude,
                    longitude: coord.longitude,
                    ipAddress: ip,
                    port: 22,
                    cpuCores: max(1, item.hardware?.cpuCount ?? 1),
                    memoryGB: max(0.25, item.hardware?.ramSizeInGb ?? 1.0),
                    diskGB: max(10, totalDisk),
                    monthlyTrafficGB: (transfer ?? 0) > 0 ? transfer : nil,
                    price: estimatedPrice,
                    currency: .usd,
                    billingCycle: estimatedPrice > 0 ? .monthly : .payAsYouGo,
                    renewalDate: nil,
                    notes: notes.joined(separator: " | "),
                    isSample: false
                )
            }
        } catch {
            throw AWSError.decodingError(error.localizedDescription)
        }
    }

    static func parseEC2DescribeInstancesXML(_ data: Data, region: String) -> [ServerNode] {
        let delegate = EC2XMLParserDelegate()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()

        let coord = RegionPreset.awsCoordinate(for: region)
        return delegate.instances.compactMap { raw -> ServerNode? in
            if raw.state.lowercased() == "terminated" { return nil }
            let ip = !raw.publicIP.isEmpty ? raw.publicIP : raw.privateIP
            let name = !raw.nameTag.isEmpty ? raw.nameTag : raw.instanceId
            let specs = estimateEC2Specs(instanceType: raw.instanceType)

            var notes: [String] = ["AWS EC2 #\(raw.instanceId)"]
            if !raw.availabilityZone.isEmpty { notes.append(ServerNotesLocalizer.field(.zone, value: raw.availabilityZone)) }
            if !raw.instanceType.isEmpty { notes.append(ServerNotesLocalizer.field(.machine, value: raw.instanceType)) }
            if !raw.state.isEmpty { notes.append(ServerNotesLocalizer.field(.status, value: raw.state)) }
            if raw.publicIP.isEmpty && !raw.privateIP.isEmpty { notes.append(ServerNotesLocalizer.field(.privateIPOnly, value: raw.privateIP)) }

            return ServerNode(
                name: name,
                provider: .aws,
                regionName: coord.regionName,
                latitude: coord.latitude,
                longitude: coord.longitude,
                ipAddress: ip,
                port: 22,
                cpuCores: specs.vcpus,
                memoryGB: specs.memoryGB,
                diskGB: 20,
                monthlyTrafficGB: nil,
                price: 0,
                currency: .usd,
                billingCycle: .payAsYouGo,
                renewalDate: nil,
                notes: notes.joined(separator: " | "),
                isSample: false
            )
        }
    }

    private static func estimateLightsailMonthlyPrice(bundleId: String) -> Double {
        let lower = bundleId.lowercased()
        if lower.hasPrefix("nano_") { return 5 }
        if lower.hasPrefix("micro_") { return 7 }
        if lower.hasPrefix("small_") { return 12 }
        if lower.hasPrefix("medium_") { return 24 }
        if lower.hasPrefix("large_") { return 44 }
        if lower.hasPrefix("xlarge_") { return 84 }
        if lower.hasPrefix("2xlarge_") { return 164 }
        return 0
    }

    static func estimateEC2Specs(instanceType: String) -> (vcpus: Int, memoryGB: Double) {
        let parts = instanceType.lowercased().split(separator: ".")
        guard parts.count == 2 else { return (2, 2.0) }
        let family = String(parts[0])
        let size = String(parts[1])

        let isT = family.hasPrefix("t")
        let isC = family.hasPrefix("c")
        let isR = family.hasPrefix("r")

        switch size {
        case "nano": return (isT ? 2 : 1, 0.5)
        case "micro": return (isT ? 2 : 1, 1.0)
        case "small": return (isT ? 2 : 1, 2.0)
        case "medium": return (2, 4.0)
        case "large": return (2, isC ? 4.0 : (isR ? 16.0 : 8.0))
        case "xlarge": return (4, isC ? 8.0 : (isR ? 32.0 : 16.0))
        case "2xlarge": return (8, isC ? 16.0 : (isR ? 64.0 : 32.0))
        case "4xlarge": return (16, isC ? 32.0 : (isR ? 128.0 : 64.0))
        default: return (2, 4.0)
        }
    }

    private static func extractAWSErrorMessage(from data: Data) -> String? {
        struct JSONErr: Decodable {
            let message: String?
            let Message: String?
            let __type: String?
        }
        if let err = try? JSONDecoder().decode(JSONErr.self, from: data) {
            return err.message ?? err.Message ?? err.__type
        }
        if let xml = String(data: data, encoding: .utf8),
           let start = xml.range(of: "<Message>"),
           let end = xml.range(of: "</Message>") {
            return String(xml[start.upperBound..<end.lowerBound])
        }
        return nil
    }
}

// MARK: - DTO & XML Parser

private struct AWSCostExplorerDTO: Decodable {
    let resultsByTime: [AWSCEResultByTimeDTO]?
    enum CodingKeys: String, CodingKey { case resultsByTime = "ResultsByTime" }
}

private struct AWSCEResultByTimeDTO: Decodable {
    let groups: [AWSCEGroupDTO]?
    enum CodingKeys: String, CodingKey { case groups = "Groups" }
}

private struct AWSCEGroupDTO: Decodable {
    let keys: [String]?
    let metrics: [String: AWSCEMetricDTO]?
    enum CodingKeys: String, CodingKey {
        case keys = "Keys"
        case metrics = "Metrics"
    }
}

private struct AWSCEMetricDTO: Decodable {
    let amount: String?
    let unit: String?
    enum CodingKeys: String, CodingKey {
        case amount = "Amount"
        case unit = "Unit"
    }
}

private struct AWSLightsailResponseDTO: Decodable {
    let instances: [AWSLightsailInstanceDTO]?
}

private struct AWSLightsailInstanceDTO: Decodable {
    let name: String
    let publicIpAddress: String?
    let privateIpAddress: String?
    let bundleId: String?
    let blueprintName: String?
    let state: AWSLightsailStateDTO?
    let location: AWSLightsailLocationDTO?
    let hardware: AWSLightsailHardwareDTO?
    let networking: AWSLightsailNetworkingDTO?
}

private struct AWSLightsailStateDTO: Decodable { let name: String? }
private struct AWSLightsailLocationDTO: Decodable { let regionName: String? }
private struct AWSLightsailHardwareDTO: Decodable {
    let cpuCount: Int?
    let ramSizeInGb: Double?
    let disks: [AWSLightsailDiskDTO]?
}
private struct AWSLightsailDiskDTO: Decodable { let sizeInGb: Int? }
private struct AWSLightsailNetworkingDTO: Decodable { let monthlyTransfer: AWSLightsailTransferDTO? }
private struct AWSLightsailTransferDTO: Decodable { let gbPerMonthAllocated: Int? }

private struct RawEC2Instance {
    var instanceId = ""
    var instanceType = ""
    var state = ""
    var publicIP = ""
    var privateIP = ""
    var availabilityZone = ""
    var nameTag = ""
}

private final class EC2XMLParserDelegate: NSObject, XMLParserDelegate {
    var instances: [RawEC2Instance] = []
    private var path: [String] = []
    private var currentInstance: RawEC2Instance?
    private var currentText = ""
    private var currentTagKey = ""
    private var currentTagValue = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?, qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        path.append(elementName)
        currentText = ""

        if path.suffix(2) == ["instancesSet", "item"] {
            currentInstance = RawEC2Instance()
        } else if path.suffix(2) == ["tagSet", "item"] {
            currentTagKey = ""
            currentTagValue = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let value = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if currentInstance != nil {
            let tail2 = Array(path.suffix(2))
            let tail3 = Array(path.suffix(3))

            if tail3 == ["instancesSet", "item", "instanceId"] {
                currentInstance?.instanceId = value
            } else if tail3 == ["instancesSet", "item", "instanceType"] {
                currentInstance?.instanceType = value
            } else if tail3 == ["instancesSet", "item", "ipAddress"] {
                currentInstance?.publicIP = value
            } else if tail3 == ["instancesSet", "item", "privateIpAddress"] {
                currentInstance?.privateIP = value
            } else if tail3 == ["item", "instanceState", "name"] {
                currentInstance?.state = value
            } else if tail3 == ["item", "placement", "availabilityZone"] {
                currentInstance?.availabilityZone = value
            } else if tail3 == ["tagSet", "item", "key"] {
                currentTagKey = value
            } else if tail3 == ["tagSet", "item", "value"] {
                currentTagValue = value
            } else if tail2 == ["tagSet", "item"] {
                if currentTagKey == "Name" {
                    currentInstance?.nameTag = currentTagValue
                }
            } else if tail2 == ["instancesSet", "item"] {
                if let inst = currentInstance, !inst.instanceId.isEmpty {
                    instances.append(inst)
                }
                currentInstance = nil
            }
        }

        if !path.isEmpty {
            path.removeLast()
        }
        currentText = ""
    }
}
