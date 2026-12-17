import Foundation

enum StorageError: LocalizedError {
    case emptyInput
    case invalidJSONFormat(String)
    case invalidServerNode(index: Int, reason: String)
    case encodingFailed

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            return L10n.tr("storage.err.empty")
        case .invalidJSONFormat(let detail):
            return L10n.tr("storage.err.invalid_json", detail)
        case .invalidServerNode(let index, let reason):
            return L10n.tr("storage.err.invalid_node", index + 1, reason)
        case .encodingFailed:
            return L10n.tr("storage.err.encoding")
        }
    }
}

final class ServerStorageService: @unchecked Sendable {
    private let fileURL: URL
    private let userDefaults: UserDefaults
    private let seededKey: String

    init(
        fileURL: URL? = nil,
        userDefaults: UserDefaults = .standard,
        seededKey: String = "com.orbitnode.hasSeededSampleServers"
    ) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            let appSupport = FileManager.default.urls(
                for: .applicationSupportDirectory,
                in: .userDomainMask
            ).first ?? FileManager.default.temporaryDirectory
            self.fileURL = appSupport
                .appendingPathComponent("OrbitNode", isDirectory: true)
                .appendingPathComponent("servers.json")
        }
        self.userDefaults = userDefaults
        self.seededKey = seededKey
    }

    func loadInitialServers() -> [ServerNode] {
        let fm = FileManager.default
        if fm.fileExists(atPath: fileURL.path) {
            do {
                let data = try Data(contentsOf: fileURL)
                let decoded = try makeDecoder().decode([ServerNode].self, from: data)
                return decoded
            } catch {
                // 若文件损坏，避免启动崩溃，回退为空列表或示例数据
                if !userDefaults.bool(forKey: seededKey) {
                    return seedDefaultSampleServers()
                }
                return []
            }
        }

        if !userDefaults.bool(forKey: seededKey) {
            return seedDefaultSampleServers()
        }

        return []
    }

    @discardableResult
    func seedDefaultSampleServers() -> [ServerNode] {
        let samples = SampleServers.makeDefault()
        userDefaults.set(true, forKey: seededKey)
        try? saveServers(samples)
        return samples
    }

    func saveServers(_ servers: [ServerNode]) throws {
        let directory = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try makeEncoder().encode(servers)
        try data.write(to: fileURL, options: [.atomic])
    }

    // MARK: - JSON 导出与导入

    func exportJSON(servers: [ServerNode]) throws -> String {
        let data = try makeEncoder().encode(servers)
        guard let text = String(data: data, encoding: .utf8) else {
            throw StorageError.encodingFailed
        }
        return text
    }

    func parseImportJSON(_ rawText: String) throws -> [ServerNode] {
        let cleaned = stripMarkdownCodeFences(from: rawText)
        guard !cleaned.isEmpty else {
            throw StorageError.emptyInput
        }
        guard let data = cleaned.data(using: .utf8) else {
            throw StorageError.invalidJSONFormat(L10n.isEnglish ? "Unrecognized text encoding" : "无法识别文本编码")
        }

        let decoder = makeDecoder()
        let parsedNodes: [ServerNode]

        do {
            if let array = try? decoder.decode([ServerNode].self, from: data) {
                parsedNodes = array
            } else if let wrapper = try? decoder.decode(ServerImportEnvelope.self, from: data) {
                parsedNodes = wrapper.servers
            } else if let single = try? decoder.decode(ServerNode.self, from: data) {
                parsedNodes = [single]
            } else {
                // 触发具体错误，给出可读报错详情
                _ = try decoder.decode([ServerNode].self, from: data)
                parsedNodes = []
            }
        } catch {
            throw StorageError.invalidJSONFormat(readableDecodingError(error))
        }

        guard !parsedNodes.isEmpty else {
            throw StorageError.invalidJSONFormat(L10n.tr("storage.err.empty_nodes"))
        }

        for (index, node) in parsedNodes.enumerated() {
            if node.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw StorageError.invalidServerNode(index: index, reason: L10n.tr("storage.err.name_empty"))
            }
            if node.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw StorageError.invalidServerNode(index: index, reason: L10n.tr("storage.err.ip_empty"))
            }
            if !(1...65535).contains(node.port) {
                throw StorageError.invalidServerNode(index: index, reason: L10n.tr("storage.err.port_range"))
            }
            if !(-90.0...90.0).contains(node.latitude) || !(-180.0...180.0).contains(node.longitude) {
                throw StorageError.invalidServerNode(index: index, reason: L10n.tr("storage.err.coords_range"))
            }
        }

        return parsedNodes
    }

    private func makeEncoder() -> JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }

    private func stripMarkdownCodeFences(from input: String) -> String {
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines)
            let filtered = lines.dropFirst().drop { _ in false }
            var body = Array(filtered)
            if let last = body.last, last.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") {
                body.removeLast()
            }
            text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return text
    }

    private func readableDecodingError(_ error: Error) -> String {
        if let decodingError = error as? DecodingError {
            switch decodingError {
            case .keyNotFound(let key, _):
                return L10n.isEnglish
                    ? "Missing required field \"\(key.stringValue)\""
                    : "缺少必要字段 \"\(key.stringValue)\""
            case .typeMismatch(_, let context):
                let path = context.codingPath.map(\.stringValue).joined(separator: ".")
                return L10n.isEnglish
                    ? "Type mismatch for field \"\(path)\""
                    : "字段 \"\(path)\" 类型不匹配"
            case .valueNotFound(_, let context):
                let path = context.codingPath.map(\.stringValue).joined(separator: ".")
                return L10n.isEnglish
                    ? "Field \"\(path)\" cannot be null"
                    : "字段 \"\(path)\" 不能为空"
            case .dataCorrupted(let context):
                return context.debugDescription
            @unknown default:
                return decodingError.localizedDescription
            }
        }
        return error.localizedDescription
    }
}

private struct ServerImportEnvelope: Decodable {
    let servers: [ServerNode]
}

enum SampleServers {
    static func makeDefault(referenceDate: Date = Date(), calendar: Calendar = .current) -> [ServerNode] {
        let daysFromNow: (Int) -> Date? = { offset in
            calendar.date(byAdding: .day, value: offset, to: referenceDate)
        }

        let isEN = L10n.isEnglish
        return [
            ServerNode(
                name: "Oregon Edge",
                provider: .gcp,
                regionName: isEN ? "GCP us-west1 Oregon" : "GCP us-west1 俄勒冈",
                latitude: 45.5946,
                longitude: -121.1787,
                ipAddress: "8.8.8.8",
                port: 443,
                cpuCores: 2,
                memoryGB: 1.0,
                diskGB: 30,
                monthlyTrafficGB: 200,
                price: 0,
                currency: .usd,
                billingCycle: .freeTier,
                renewalDate: nil,
                notes: isEN
                    ? "Sample node (North America): GCP Always Free e2-micro running a lightweight personal blog and monitoring probe."
                    : "示例节点（北美洲）：GCP Always Free e2-micro，部署轻量级个人博客与监控探针。",
                isSample: true
            ),
            ServerNode(
                name: "Hong Kong Gateway",
                provider: .aliyun,
                regionName: isEN ? "Alibaba Cloud Hong Kong" : "阿里云 中国香港",
                latitude: 22.3193,
                longitude: 114.1694,
                ipAddress: "1.1.1.1",
                port: 443,
                cpuCores: 2,
                memoryGB: 2.0,
                diskGB: 40,
                monthlyTrafficGB: 1000,
                price: 24,
                currency: .cny,
                billingCycle: .monthly,
                renewalDate: daysFromNow(5),
                notes: isEN
                    ? "Sample node (Asia): Simple Application Server running Docker Compose, Nginx reverse proxy, and personal API gateway."
                    : "示例节点（亚洲）：轻量应用服务器，运行 Docker Compose、Nginx 反向代理与个人 API 网关。",
                isSample: true
            ),
            ServerNode(
                name: "Frankfurt Core",
                provider: .aws,
                regionName: isEN ? "AWS eu-central-1 Frankfurt" : "AWS eu-central-1 法兰克福",
                latitude: 50.1109,
                longitude: 8.6821,
                ipAddress: "9.9.9.9",
                port: 443,
                cpuCores: 2,
                memoryGB: 4.0,
                diskGB: 80,
                monthlyTrafficGB: 2000,
                price: 12,
                currency: .usd,
                billingCycle: .monthly,
                renewalDate: daysFromNow(22),
                notes: isEN
                    ? "Sample node (Europe): AWS Lightsail instance for EU automation jobs and PostgreSQL backups."
                    : "示例节点（欧洲）：AWS Lightsail 实例，用于欧洲区自动化爬虫与 PostgreSQL 备份。",
                isSample: true
            ),
            ServerNode(
                name: "Sydney Lab",
                provider: .vultr,
                regionName: isEN ? "Sydney" : "悉尼",
                latitude: -33.8688,
                longitude: 151.2093,
                ipAddress: "198.51.100.42",
                port: 22,
                cpuCores: 1,
                memoryGB: 2.0,
                diskGB: 55,
                monthlyTrafficGB: 2000,
                price: 60,
                currency: .usd,
                billingCycle: .yearly,
                renewalDate: daysFromNow(140),
                notes: isEN
                    ? "Sample node (Oceania): Uses an RFC 5737 documentation IP to demonstrate timeout/offline probe states."
                    : "示例节点（大洋洲）：使用 RFC 5737 保留地址用于演示测速超时/离线状态。",
                isSample: true
            )
        ]
    }
}
