import Foundation

enum GCPComputeError: LocalizedError {
    case missingProjectIds
    case unauthorized
    case httpError(statusCode: Int, message: String)
    case decodingError(String)
    case emptyInstances

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingProjectIds:
            return isEN
                ? "No valid GCP Project ID found. Add one in Cloud Credentials or check your Service Account JSON."
                : "未找到有效的 GCP Project ID，请在凭据页补充或检查 Service Account JSON。"
        case .unauthorized:
            return isEN
                ? "GCP Compute Engine auth failed (401/403): verify the Service Account has Compute Viewer (roles/compute.viewer) and Compute Engine API is enabled."
                : "GCP Compute Engine 鉴权失败（401/403）：请确认已为 Service Account 授予 Compute Viewer（roles/compute.viewer）只读权限，并已启用 Compute Engine API。"
        case .httpError(let code, let message):
            return isEN
                ? "GCP Compute Engine API error (HTTP \(code)): \(message)"
                : "GCP Compute Engine 接口错误（HTTP \(code)）：\(message)"
        case .decodingError(let detail):
            return isEN
                ? "Failed to parse GCP instances: \(detail)"
                : "解析 GCP 实例列表失败：\(detail)"
        case .emptyInstances:
            return isEN
                ? "No Compute Engine VM instances found in the specified GCP project(s)."
                : "指定的 GCP 项目中未找到任何 Compute Engine 虚拟机实例。"
        }
    }
}

protocol GCPComputeClient: Sendable {
    func fetchInstances(
        serviceAccount: GCPServiceAccountKey,
        projectIds: [String]
    ) async throws -> [ServerNode]
}

struct GCPComputeService: GCPComputeClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    func fetchInstances(
        serviceAccount: GCPServiceAccountKey,
        projectIds: [String]
    ) async throws -> [ServerNode] {
        let validProjects = projectIds
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !validProjects.isEmpty else {
            throw GCPComputeError.missingProjectIds
        }

        let jwt = try GCPBillingService.makeSignedJWT(
            for: serviceAccount,
            scope: "https://www.googleapis.com/auth/compute.readonly"
        )
        let accessToken = try await GCPBillingService.exchangeJWTForAccessToken(
            jwt: jwt,
            tokenURI: serviceAccount.tokenURI,
            session: session
        )

        var allNodes: [ServerNode] = []
        for projectId in validProjects {
            let projectNodes = try await fetchProjectInstances(projectId: projectId, accessToken: accessToken)
            allNodes.append(contentsOf: projectNodes)
        }

        guard !allNodes.isEmpty else {
            throw GCPComputeError.emptyInstances
        }
        return allNodes
    }

    private func fetchProjectInstances(projectId: String, accessToken: String) async throws -> [ServerNode] {
        var collected: [ServerNode] = []
        var pageToken: String?
        var pageCount = 0

        repeat {
            pageCount += 1
            var components = URLComponents(
                string: "https://compute.googleapis.com/compute/v1/projects/\(projectId)/aggregated/instances"
            )!
            var queryItems = [URLQueryItem(name: "maxResults", value: "500")]
            if let pageToken, !pageToken.isEmpty {
                queryItems.append(URLQueryItem(name: "pageToken", value: pageToken))
            }
            components.queryItems = queryItems

            guard let url = components.url else {
                throw GCPComputeError.missingProjectIds
            }

            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.timeoutInterval = 20
            request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")

            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw GCPComputeError.httpError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
            }

            switch httpResponse.statusCode {
            case 200...299:
                let page = try Self.parseAggregatedInstancesResponse(data, projectId: projectId)
                collected.append(contentsOf: page.nodes)
                pageToken = page.nextPageToken
            case 401, 403:
                throw GCPComputeError.unauthorized
            default:
                let message = GCPBillingService.extractGoogleErrorMessage(from: data)
                    ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
                throw GCPComputeError.httpError(statusCode: httpResponse.statusCode, message: message)
            }
        } while pageToken != nil && pageCount < 10

        return collected
    }

    // MARK: - 纯解析工具（便于单元测试）

    static func parseAggregatedInstancesResponse(
        _ data: Data,
        projectId: String
    ) throws -> (nodes: [ServerNode], nextPageToken: String?) {
        do {
            let dto = try JSONDecoder().decode(GCPAggregatedInstancesDTO.self, from: data)
            var nodes: [ServerNode] = []

            for (_, scope) in dto.items ?? [:] {
                for instance in scope.instances ?? [] {
                    let zoneSlug = extractLastPathSegment(instance.zone)
                    let coord = RegionPreset.gcpCoordinate(for: zoneSlug)
                    let machineSlug = extractLastPathSegment(instance.machineType)
                    let specs = parseMachineTypeSpecs(machineSlug)

                    let externalIP = instance.networkInterfaces?
                        .compactMap { $0.accessConfigs?.compactMap(\.natIP).first(where: { !$0.isEmpty }) }
                        .first
                    let internalIP = instance.networkInterfaces?.compactMap(\.networkIP).first(where: { !$0.isEmpty })
                    let resolvedIP = externalIP ?? internalIP ?? ""

                    let totalDiskGB = (instance.disks ?? [])
                        .compactMap { Int($0.diskSizeGb ?? "") }
                        .reduce(0, +)

                    let isAlwaysFreeEligible = machineSlug == "e2-micro" && (
                        zoneSlug.hasPrefix("us-west1-") ||
                        zoneSlug.hasPrefix("us-central1-") ||
                        zoneSlug.hasPrefix("us-east1-")
                    )

                    var noteParts: [String] = ["GCP VM #\(instance.id)"]
                    noteParts.append(ServerNotesLocalizer.field(.project, value: projectId))
                    if !zoneSlug.isEmpty { noteParts.append(ServerNotesLocalizer.field(.zone, value: zoneSlug)) }
                    if !machineSlug.isEmpty { noteParts.append(ServerNotesLocalizer.field(.machine, value: machineSlug)) }
                    if let status = instance.status, !status.isEmpty { noteParts.append(ServerNotesLocalizer.field(.status, value: status)) }
                    if externalIP == nil, let internalIP { noteParts.append(ServerNotesLocalizer.field(.privateIPOnly, value: internalIP)) }
                    if let labels = instance.labels, !labels.isEmpty {
                        let summary = labels.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ", ")
                        noteParts.append(ServerNotesLocalizer.field(.tags, value: summary))
                    }

                    nodes.append(ServerNode(
                        name: instance.name,
                        provider: .gcp,
                        regionName: coord.regionName,
                        latitude: coord.latitude,
                        longitude: coord.longitude,
                        ipAddress: resolvedIP,
                        port: 22,
                        cpuCores: specs.vcpus,
                        memoryGB: specs.memoryGB,
                        diskGB: max(10, totalDiskGB),
                        monthlyTrafficGB: isAlwaysFreeEligible ? 200 : nil,
                        price: 0,
                        currency: .usd,
                        billingCycle: isAlwaysFreeEligible ? .freeTier : .payAsYouGo,
                        renewalDate: nil,
                        notes: noteParts.joined(separator: " | "),
                        isSample: false
                    ))
                }
            }

            nodes.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            return (nodes, dto.nextPageToken)
        } catch {
            throw GCPComputeError.decodingError(error.localizedDescription)
        }
    }

    static func parseMachineTypeSpecs(_ slug: String) -> (vcpus: Int, memoryGB: Double) {
        let lower = slug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        // 常见共享核与入门机型
        switch lower {
        case "e2-micro": return (2, 1.0)
        case "e2-small": return (2, 2.0)
        case "e2-medium": return (2, 4.0)
        case "f1-micro": return (1, 0.6)
        case "g1-small": return (1, 1.7)
        default: break
        }

        // 自定义机型，例如 e2-custom-2-4096、n2-custom-4-8192-ext、custom-2-4096
        let parts = lower.split(separator: "-")
        if let customIdx = parts.firstIndex(of: "custom"),
           customIdx + 2 < parts.count,
           let vcpus = Int(parts[customIdx + 1]),
           let memMB = Double(parts[customIdx + 2]),
           vcpus > 0, memMB > 0 {
            return (vcpus, max(0.25, memMB / 1024.0))
        }

        // 标准系列：e2-standard-2 / n2-highmem-4 / c3-highcpu-8 / t2d-standard-4 等
        if parts.count >= 3, let vcpus = Int(parts.last ?? ""), vcpus > 0 {
            let className = String(parts[parts.count - 2])
            switch className {
            case "standard":
                return (vcpus, Double(vcpus) * 4.0)
            case "highmem":
                return (vcpus, Double(vcpus) * 8.0)
            case "highcpu":
                let ratio = lower.hasPrefix("n1-") ? 0.9 : 1.0
                return (vcpus, max(0.5, Double(vcpus) * ratio))
            case "ultramem":
                return (vcpus, Double(vcpus) * 24.0)
            default:
                return (vcpus, Double(vcpus) * 4.0)
            }
        }

        return (2, 2.0)
    }

    private static func extractLastPathSegment(_ urlOrName: String?) -> String {
        guard let urlOrName, !urlOrName.isEmpty else { return "" }
        return urlOrName.split(separator: "/").last.map(String.init) ?? urlOrName
    }
}

// MARK: - DTO

private struct GCPAggregatedInstancesDTO: Decodable {
    let items: [String: GCPZoneInstancesDTO]?
    let nextPageToken: String?
}

private struct GCPZoneInstancesDTO: Decodable {
    let instances: [GCPInstanceDTO]?
}

private struct GCPInstanceDTO: Decodable {
    let id: String
    let name: String
    let zone: String?
    let machineType: String?
    let status: String?
    let disks: [GCPDiskDTO]?
    let networkInterfaces: [GCPNetworkInterfaceDTO]?
    let labels: [String: String]?
}

private struct GCPDiskDTO: Decodable {
    let diskSizeGb: String?
}

private struct GCPNetworkInterfaceDTO: Decodable {
    let networkIP: String?
    let accessConfigs: [GCPAccessConfigDTO]?
}

private struct GCPAccessConfigDTO: Decodable {
    let natIP: String?
}
