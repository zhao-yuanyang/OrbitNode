import Foundation
import Security

enum GCPBillingError: LocalizedError {
    case missingCredentials
    case invalidServiceAccountJSON(String)
    case invalidTableName
    case invalidPrivateKey(String)
    case jwtSigningFailed(String)
    case oauthError(statusCode: Int, message: String)
    case bigQueryError(statusCode: Int, message: String)
    case decodingError(String)

    var errorDescription: String? {
        let isEN = L10n.isEnglish
        switch self {
        case .missingCredentials:
            return isEN
                ? "Please configure GCP Service Account JSON and BigQuery billing table FQN first."
                : "请先配置 GCP Service Account JSON 与 BigQuery 账单表名。"
        case .invalidServiceAccountJSON(let detail):
            return isEN ? "Invalid Service Account JSON: \(detail)" : "Service Account JSON 无效：\(detail)"
        case .invalidTableName:
            return isEN
                ? "Invalid BigQuery table FQN. Use project.dataset.table format (e.g. my-proj.billing_export.gcp_billing_export_v1_XXXXXX)."
                : "BigQuery 账单表名格式无效，请使用 project.dataset.table 格式（如 my-proj.billing_export.gcp_billing_export_v1_XXXXXX）。"
        case .invalidPrivateKey(let detail):
            return isEN ? "Failed to parse GCP RSA private key: \(detail)" : "解析 GCP RSA 私钥失败：\(detail)"
        case .jwtSigningFailed(let detail):
            return isEN ? "Failed to sign OAuth2 JWT: \(detail)" : "生成 OAuth2 JWT 签名失败：\(detail)"
        case .oauthError(let code, let message):
            return isEN ? "GCP OAuth2 auth failed (HTTP \(code)): \(message)" : "GCP OAuth2 鉴权失败（HTTP \(code)）：\(message)"
        case .bigQueryError(let code, let message):
            return isEN ? "GCP BigQuery query failed (HTTP \(code)): \(message)" : "GCP BigQuery 查询失败（HTTP \(code)）：\(message)"
        case .decodingError(let detail):
            return isEN ? "Failed to parse BigQuery billing response: \(detail)" : "解析 BigQuery 账单结果失败：\(detail)"
        }
    }
}

protocol GCPBillingClient: Sendable {
    func fetchCurrentMonthBilling(
        serviceAccount: GCPServiceAccountKey,
        config: GCPBillingConfig
    ) async throws -> GCPBillingSummary
}

struct GCPBillingService: GCPBillingClient, Sendable {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    static func parseServiceAccountJSON(_ rawJSON: String) throws -> GCPServiceAccountKey {
        let trimmed = rawJSON.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let data = trimmed.data(using: .utf8), !trimmed.isEmpty else {
            throw GCPBillingError.invalidServiceAccountJSON(L10n.isEnglish ? "Empty content" : "内容为空")
        }
        do {
            let key = try JSONDecoder().decode(GCPServiceAccountKey.self, from: data)
            guard !key.clientEmail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw GCPBillingError.invalidServiceAccountJSON(L10n.isEnglish ? "Missing client_email" : "缺少 client_email")
            }
            guard !key.privateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw GCPBillingError.invalidServiceAccountJSON(L10n.isEnglish ? "Missing private_key" : "缺少 private_key")
            }
            // 提前校验私钥结构，尽早给出明确反馈
            _ = try makeRSASecKey(fromPEM: key.privateKey)
            return key
        } catch let error as GCPBillingError {
            throw error
        } catch {
            throw GCPBillingError.invalidServiceAccountJSON(error.localizedDescription)
        }
    }

    static func sanitizeAndValidateTableFQN(_ raw: String) throws -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "`\"'"))
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let parts = cleaned.split(separator: ".")
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else {
            throw GCPBillingError.invalidTableName
        }

        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-")
        guard cleaned.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            throw GCPBillingError.invalidTableName
        }

        return cleaned
    }

    func fetchCurrentMonthBilling(
        serviceAccount: GCPServiceAccountKey,
        config: GCPBillingConfig
    ) async throws -> GCPBillingSummary {
        let tableFQN = try Self.sanitizeAndValidateTableFQN(config.billingTableFQN)
        let projectId = config.queryProjectId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? serviceAccount.projectId.trimmingCharacters(in: .whitespacesAndNewlines)
            : config.queryProjectId.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !projectId.isEmpty else {
            throw GCPBillingError.invalidServiceAccountJSON(L10n.isEnglish ? "No valid GCP Project ID found" : "未找到有效的 GCP Project ID")
        }

        let jwt = try Self.makeSignedJWT(for: serviceAccount)
        let accessToken = try await Self.exchangeJWTForAccessToken(
            jwt: jwt,
            tokenURI: serviceAccount.tokenURI,
            session: session
        )

        let sql = Self.buildCurrentMonthSQL(tableFQN: tableFQN)
        let queryURLString = "https://bigquery.googleapis.com/bigquery/v2/projects/\(projectId)/queries"
        guard let queryURL = URL(string: queryURLString) else {
            throw GCPBillingError.invalidServiceAccountJSON(L10n.isEnglish ? "Project ID contains invalid characters" : "Project ID 包含非法字符")
        }

        var request = URLRequest(url: queryURL)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload: [String: Any] = [
            "query": sql,
            "useLegacySql": false,
            "timeoutMs": 15000
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw GCPBillingError.bigQueryError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = Self.extractGoogleErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw GCPBillingError.bigQueryError(statusCode: httpResponse.statusCode, message: message)
        }

        return try Self.parseBigQueryResponse(
            data,
            projectId: projectId,
            tableName: tableFQN
        )
    }

    // MARK: - OAuth2 Token 换取（供 BigQuery 账单与 Compute Engine 同步共用）

    static func exchangeJWTForAccessToken(
        jwt: String,
        tokenURI: String,
        session: URLSession = .shared
    ) async throws -> String {
        let resolvedURI = tokenURI.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "https://oauth2.googleapis.com/token"
            : tokenURI
        guard let url = URL(string: resolvedURI) else {
            throw GCPBillingError.oauthError(statusCode: -1, message: L10n.isEnglish ? "Invalid token_uri" : "无效的 token_uri")
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var components = URLComponents()
        components.queryItems = [
            URLQueryItem(name: "grant_type", value: "urn:ietf:params:oauth:grant-type:jwt-bearer"),
            URLQueryItem(name: "assertion", value: jwt)
        ]
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw GCPBillingError.oauthError(statusCode: -1, message: L10n.isEnglish ? "Invalid network response" : "无效的网络响应")
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let message = Self.extractGoogleErrorMessage(from: data) ?? HTTPURLResponse.localizedString(forStatusCode: httpResponse.statusCode)
            throw GCPBillingError.oauthError(statusCode: httpResponse.statusCode, message: message)
        }

        struct TokenResponse: Decodable {
            let accessToken: String
            enum CodingKeys: String, CodingKey { case accessToken = "access_token" }
        }

        do {
            return try JSONDecoder().decode(TokenResponse.self, from: data).accessToken
        } catch {
            throw GCPBillingError.oauthError(
                statusCode: httpResponse.statusCode,
                message: L10n.isEnglish ? "Missing access_token in response" : "响应缺少 access_token"
            )
        }
    }

    // MARK: - 原生零依赖 RS256 JWT 生成 + PKCS#8 -> PKCS#1 ASN.1 解包

    static func makeSignedJWT(
        for key: GCPServiceAccountKey,
        now: Date = Date(),
        scope: String = "https://www.googleapis.com/auth/bigquery.readonly"
    ) throws -> String {
        let header: [String: String] = ["alg": "RS256", "typ": "JWT"]
        let iat = Int(now.timeIntervalSince1970)
        let exp = iat + 3600
        let audience = key.tokenURI.isEmpty ? "https://oauth2.googleapis.com/token" : key.tokenURI

        let claims: [String: Any] = [
            "iss": key.clientEmail,
            "scope": scope,
            "aud": audience,
            "iat": iat,
            "exp": exp
        ]

        let headerData = try JSONSerialization.data(withJSONObject: header, options: [.sortedKeys])
        let claimsData = try JSONSerialization.data(withJSONObject: claims, options: [.sortedKeys])
        let signingInput = "\(base64URLEncode(headerData)).\(base64URLEncode(claimsData))"

        guard let inputData = signingInput.data(using: .utf8) else {
            throw GCPBillingError.jwtSigningFailed(L10n.isEnglish ? "Failed to encode JWT payload" : "JWT 载荷编码失败")
        }

        let secKey = try makeRSASecKey(fromPEM: key.privateKey)
        var cfError: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            secKey,
            .rsaSignatureMessagePKCS1v15SHA256,
            inputData as CFData,
            &cfError
        ) as Data? else {
            let msg = cfError?.takeRetainedValue().localizedDescription
                ?? (L10n.isEnglish ? "SecKeyCreateSignature returned empty" : "SecKeyCreateSignature 返回空")
            throw GCPBillingError.jwtSigningFailed(msg)
        }

        return "\(signingInput).\(base64URLEncode(signature))"
    }

    static func makeRSASecKey(fromPEM pem: String) throws -> SecKey {
        let normalized = pem
            .replacingOccurrences(of: "\\n", with: "\n")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let isPKCS1 = normalized.contains("BEGIN RSA PRIVATE KEY")
        let isPKCS8 = normalized.contains("BEGIN PRIVATE KEY")

        let base64Body = normalized
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("-----") }
            .joined()
            .replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)

        guard let derData = Data(base64Encoded: base64Body), !derData.isEmpty else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Failed to decode PEM Base64" : "PEM Base64 解码失败")
        }

        let pkcs1Data: Data
        if isPKCS1 {
            pkcs1Data = derData
        } else if isPKCS8 {
            pkcs1Data = try unwrapPKCS8ToPKCS1(derData)
        } else {
            // 未知头时先尝试按 PKCS#8 解包，失败则回退原 DER
            pkcs1Data = (try? unwrapPKCS8ToPKCS1(derData)) ?? derData
        }

        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
        ]

        var cfError: Unmanaged<CFError>?
        guard let secKey = SecKeyCreateWithData(pkcs1Data as CFData, attributes as CFDictionary, &cfError) else {
            let reason = cfError?.takeRetainedValue().localizedDescription
                ?? (L10n.isEnglish ? "Key format unsupported by SecKey" : "密钥格式不被 SecKey 支持")
            throw GCPBillingError.invalidPrivateKey(reason)
        }
        return secKey
    }

    /// 从 PKCS#8 PrivateKeyInfo (RFC 5208) DER 中提取内层 PKCS#1 RSAPrivateKey DER
    static func unwrapPKCS8ToPKCS1(_ pkcs8: Data) throws -> Data {
        let bytes = [UInt8](pkcs8)
        var offset = 0

        // 外层 SEQUENCE (PrivateKeyInfo)
        guard try readTag(0x30, from: bytes, offset: &offset) != nil else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Missing PKCS#8 outer SEQUENCE" : "缺少 PKCS#8 外层 SEQUENCE")
        }
        // version INTEGER
        guard let versionLen = try readTag(0x02, from: bytes, offset: &offset),
              offset + versionLen <= bytes.count else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Missing PKCS#8 version" : "缺少 PKCS#8 version 字段")
        }
        offset += versionLen

        // privateKeyAlgorithm SEQUENCE
        guard let algLen = try readTag(0x30, from: bytes, offset: &offset),
              offset + algLen <= bytes.count else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Missing PKCS#8 AlgorithmIdentifier" : "缺少 PKCS#8 AlgorithmIdentifier")
        }
        offset += algLen

        // privateKey OCTET STRING
        guard let keyLen = try readTag(0x04, from: bytes, offset: &offset),
              offset + keyLen <= bytes.count else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Missing PKCS#8 OCTET STRING key body" : "缺少 PKCS#8 OCTET STRING 私钥主体")
        }

        return Data(bytes[offset..<(offset + keyLen)])
    }

    private static func readTag(_ expectedTag: UInt8, from bytes: [UInt8], offset: inout Int) throws -> Int? {
        guard offset < bytes.count, bytes[offset] == expectedTag else {
            return nil
        }
        offset += 1
        guard offset < bytes.count else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Truncated DER length" : "DER 长度截断")
        }
        let firstLenByte = bytes[offset]
        offset += 1

        if firstLenByte < 0x80 {
            return Int(firstLenByte)
        }

        let lengthByteCount = Int(firstLenByte & 0x7F)
        guard lengthByteCount > 0, lengthByteCount <= 4, offset + lengthByteCount <= bytes.count else {
            throw GCPBillingError.invalidPrivateKey(L10n.isEnglish ? "Invalid DER extended length" : "DER 扩展长度无效")
        }

        var length = 0
        for _ in 0..<lengthByteCount {
            length = (length << 8) | Int(bytes[offset])
            offset += 1
        }
        return length
    }

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    // MARK: - BigQuery SQL 与响应解析

    static func buildCurrentMonthSQL(tableFQN: String) -> String {
        """
        SELECT
          IFNULL(service.description, 'Other') AS service_name,
          IFNULL(location.region, 'global') AS region,
          ROUND(SUM(cost), 4) AS gross_cost,
          ROUND(SUM(IFNULL((SELECT SUM(c.amount) FROM UNNEST(credits) c), 0)), 4) AS credits,
          ROUND(SUM(cost) + SUM(IFNULL((SELECT SUM(c.amount) FROM UNNEST(credits) c), 0)), 4) AS net_cost,
          IFNULL(ANY_VALUE(currency), 'USD') AS currency
        FROM `\(tableFQN)`
        WHERE invoice.month = FORMAT_DATE('%Y%m', CURRENT_DATE())
        GROUP BY service_name, region
        ORDER BY net_cost DESC, gross_cost DESC
        LIMIT 50
        """
    }

    static func parseBigQueryResponse(
        _ data: Data,
        projectId: String,
        tableName: String,
        referenceDate: Date = Date()
    ) throws -> GCPBillingSummary {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyyMM"
        let currentMonth = formatter.string(from: referenceDate)

        do {
            let dto = try JSONDecoder().decode(BigQueryQueryResponseDTO.self, from: data)
            let rows = dto.rows ?? []

            var items: [GCPBillingLineItem] = []
            var totalGross: Double = 0
            var totalCredits: Double = 0
            var totalNet: Double = 0
            var currency = "USD"

            for (index, row) in rows.enumerated() {
                let fields = row.f
                guard fields.count >= 6 else { continue }

                let serviceName = fields[0].stringValue ?? "Other"
                let region = fields[1].stringValue ?? "global"
                let gross = Double(fields[2].stringValue ?? "0") ?? 0
                let credits = Double(fields[3].stringValue ?? "0") ?? 0
                let net = Double(fields[4].stringValue ?? "0") ?? (gross + credits)
                let rowCurrency = fields[5].stringValue ?? "USD"

                currency = rowCurrency
                totalGross += gross
                totalCredits += credits
                totalNet += net

                items.append(GCPBillingLineItem(
                    id: "\(serviceName)-\(region)-\(index)",
                    serviceName: serviceName,
                    region: region,
                    grossCost: gross,
                    credits: credits,
                    netCost: net,
                    currency: rowCurrency
                ))
            }

            return GCPBillingSummary(
                invoiceMonth: currentMonth,
                projectId: projectId,
                tableName: tableName,
                grossCost: totalGross,
                creditsTotal: totalCredits,
                netCost: totalNet,
                currency: currency,
                items: items,
                fetchedAt: referenceDate
            )
        } catch {
            throw GCPBillingError.decodingError(error.localizedDescription)
        }
    }

    static func extractGoogleErrorMessage(from data: Data) -> String? {
        struct GoogleErrorEnvelope: Decodable {
            struct Inner: Decodable { let message: String? }
            let error: Inner?
            let errorDescription: String?

            enum CodingKeys: String, CodingKey {
                case error
                case errorDescription = "error_description"
            }
        }
        if let envelope = try? JSONDecoder().decode(GoogleErrorEnvelope.self, from: data) {
            return envelope.error?.message ?? envelope.errorDescription
        }
        if let raw = String(data: data, encoding: .utf8), !raw.isEmpty {
            return String(raw.prefix(180))
        }
        return nil
    }
}

// MARK: - BigQuery Response DTO

private struct BigQueryQueryResponseDTO: Decodable {
    let jobComplete: Bool?
    let rows: [BigQueryRowDTO]?
}

private struct BigQueryRowDTO: Decodable {
    let f: [BigQueryCellDTO]
}

private struct BigQueryCellDTO: Decodable {
    let v: AnyCodableString?

    var stringValue: String? { v?.value }
}

private struct AnyCodableString: Decodable {
    let value: String?

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self.value = nil
        } else if let str = try? container.decode(String.self) {
            self.value = str
        } else if let num = try? container.decode(Double.self) {
            self.value = String(num)
        } else if let intVal = try? container.decode(Int.self) {
            self.value = String(intVal)
        } else {
            self.value = nil
        }
    }
}
