import Foundation
import Security

enum KeychainError: LocalizedError {
    case encodingFailed
    case osStatus(OSStatus)

    var errorDescription: String? {
        switch self {
        case .encodingFailed:
            return L10n.tr("keychain.err.encoding")
        case .osStatus(let status):
            return L10n.tr("keychain.err.osstatus", Int(status))
        }
    }
}

protocol SecretStoring: Sendable {
    func saveSecret(_ value: String, account: String) throws
    func readSecret(account: String) -> String?
    func deleteSecret(account: String)
}

enum SecretAccount {
    static let digitalOceanToken = "digitalocean_api_token"
    static let gcpServiceAccountJSON = "gcp_service_account_json"
    static let vultrAPIKey = "vultr_api_key"
    static let awsCredentialsJSON = "aws_credentials_json"
    static let aliyunCredentialsJSON = "aliyun_credentials_json"
    static let azureGlobalCredentialsJSON = "azure_global_credentials_json"
    static let azureChinaCredentialsJSON = "azure_china_credentials_json"
}

struct KeychainService: SecretStoring, Sendable {
    private let serviceName: String

    init(serviceName: String = "com.orbitnode.cloud-credentials") {
        self.serviceName = serviceName
    }

    func saveSecret(_ value: String, account: String) throws {
        guard let data = value.data(using: .utf8) else {
            throw KeychainError.encodingFailed
        }

        let baseQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]

        // 先尝试更新，不存在则新增
        let updateAttributes: [String: Any] = [
            kSecValueData as String: data
        ]
        let updateStatus = SecItemUpdate(baseQuery as CFDictionary, updateAttributes as CFDictionary)
        if updateStatus == errSecSuccess {
            return
        }

        if updateStatus == errSecItemNotFound {
            var addQuery = baseQuery
            addQuery[kSecValueData as String] = data
            addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
            if addStatus != errSecSuccess {
                throw KeychainError.osStatus(addStatus)
            }
            return
        }

        throw KeychainError.osStatus(updateStatus)
    }

    func readSecret(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return nil
        }
        return value
    }

    func deleteSecret(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)
    }
}
