package com.orbitnode.app.models

import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.SecretAccount
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.Locale

data class CloudNodeSyncPreview(
    val provider: CloudProvider,
    val importedNodes: List<ServerNode>,
    val matchedExistingCount: Int,
    val newlyAddedCount: Int
)

// MARK: - DigitalOcean

@Serializable
data class DigitalOceanBillingHistoryItem(
    val id: String,
    val description: String,
    val amount: Double,
    val dateMillis: Long?,
    val type: String
)

@Serializable
data class DigitalOceanBillingSummary(
    val monthToDateUsage: Double,
    val monthToDateBalance: Double,
    val accountBalance: Double,
    val generatedAtMillis: Long?,
    val recentHistory: List<DigitalOceanBillingHistoryItem>,
    val fetchedAtMillis: Long
)

// MARK: - GCP

@Serializable
data class GCPServiceAccountKey(
    @SerialName("client_email") val clientEmail: String,
    @SerialName("private_key") val privateKey: String,
    @SerialName("project_id") val projectId: String = "",
    @SerialName("token_uri") val tokenURI: String = "https://oauth2.googleapis.com/token"
)

@Serializable
data class GCPBillingConfig(
    val billingTableFQN: String = "",
    val queryProjectId: String = "",
    val computeProjectIds: String = ""
) {
    val hasBillingTable: Boolean
        get() = billingTableFQN.trim().isNotEmpty()

    fun resolvedComputeProjects(defaultProjectId: String): List<String> {
        val source = when {
            computeProjectIds.trim().isNotEmpty() -> computeProjectIds
            queryProjectId.trim().isNotEmpty() -> queryProjectId
            else -> defaultProjectId
        }
        return source.split(',', ';', '\n', ' ')
            .map { it.trim() }
            .filter { it.isNotEmpty() }
    }
}

@Serializable
data class GCPBillingLineItem(
    val id: String,
    val serviceName: String,
    val region: String,
    val grossCost: Double,
    val credits: Double,
    val netCost: Double,
    val currency: String
)

@Serializable
data class GCPBillingSummary(
    val invoiceMonth: String,
    val projectId: String,
    val tableName: String,
    val grossCost: Double,
    val creditsTotal: Double,
    val netCost: Double,
    val currency: String,
    val items: List<GCPBillingLineItem>,
    val fetchedAtMillis: Long
)

// MARK: - Vultr

@Serializable
data class VultrBillingHistoryItem(
    val id: String,
    val description: String,
    val amount: Double,
    val dateMillis: Long?,
    val type: String
)

@Serializable
data class VultrBillingSummary(
    val balance: Double,
    val pendingCharges: Double,
    val lastPaymentAmount: Double,
    val lastPaymentDateMillis: Long?,
    val recentHistory: List<VultrBillingHistoryItem>,
    val fetchedAtMillis: Long
)

// MARK: - AWS

@Serializable
data class AWSCredentials(
    val accessKeyId: String,
    val secretAccessKey: String
)

@Serializable
data class AWSRegionConfig(
    val syncRegionsCSV: String = DEFAULT_REGIONS
) {
    val regionList: List<String>
        get() {
            val parsed = syncRegionsCSV.split(',', ';', '\n', ' ')
                .map { it.trim().lowercase(Locale.ROOT) }
                .filter { it.isNotEmpty() }
            return parsed.ifEmpty {
                listOf("us-east-1", "us-west-2", "ap-northeast-1", "ap-southeast-1", "eu-central-1")
            }
        }

    companion object {
        const val DEFAULT_REGIONS = "us-east-1,us-west-2,ap-northeast-1,ap-southeast-1,eu-central-1"
    }
}

@Serializable
data class AWSBillingLineItem(
    val id: String,
    val serviceName: String,
    val amount: Double,
    val currency: String
)

@Serializable
data class AWSBillingSummary(
    val periodStart: String,
    val periodEnd: String,
    val totalCost: Double,
    val currency: String,
    val items: List<AWSBillingLineItem>,
    val fetchedAtMillis: Long
)

// MARK: - Alibaba Cloud

@Serializable
data class AliyunCredentials(
    val accessKeyId: String,
    val accessKeySecret: String
)

@Serializable
data class AliyunRegionConfig(
    val syncRegionsCSV: String = DEFAULT_REGIONS
) {
    val regionList: List<String>
        get() {
            val parsed = syncRegionsCSV.split(',', ';', '\n', ' ')
                .map { it.trim().lowercase(Locale.ROOT) }
                .filter { it.isNotEmpty() }
            return parsed.ifEmpty {
                listOf("cn-hongkong", "ap-southeast-1", "cn-hangzhou")
            }
        }

    companion object {
        const val DEFAULT_REGIONS = "cn-hongkong,ap-southeast-1,cn-hangzhou,cn-shanghai,cn-beijing,cn-shenzhen"
    }
}

@Serializable
data class AliyunBillingLineItem(
    val id: String,
    val productName: String,
    val pretaxAmount: Double,
    val discountAmount: Double,
    val currency: String
)

@Serializable
data class AliyunBillingSummary(
    val billingCycle: String,
    val availableBalance: Double,
    val monthTotalPretax: Double,
    val monthTotalDiscount: Double,
    val currency: String,
    val items: List<AliyunBillingLineItem>,
    val fetchedAtMillis: Long
)

// MARK: - Microsoft Azure (Global & China 21Vianet)

@Serializable
enum class AzureCloudEnvironment(val rawValue: String) {
    @SerialName("global")
    GLOBAL("global"),
    @SerialName("china")
    CHINA("china");

    val authorityHost: String
        get() = when (this) {
            GLOBAL -> "https://login.microsoftonline.com"
            CHINA -> "https://login.chinacloudapi.cn"
        }

    val managementBaseURL: String
        get() = when (this) {
            GLOBAL -> "https://management.azure.com"
            CHINA -> "https://management.chinacloudapi.cn"
        }

    val oauthScope: String
        get() = "$managementBaseURL/.default"

    val defaultCurrency: String
        get() = when (this) {
            GLOBAL -> "USD"
            CHINA -> "CNY"
        }

    val portalHost: String
        get() = when (this) {
            GLOBAL -> "portal.azure.com"
            CHINA -> "portal.azure.cn"
        }

    val displayName: String
        get() = when (this) {
            GLOBAL -> L10n.tr("azure.env.global")
            CHINA -> L10n.tr("azure.env.china")
        }

    val shortLabel: String
        get() = when (this) {
            GLOBAL -> L10n.tr("azure.env.global_short")
            CHINA -> L10n.tr("azure.env.china_short")
        }

    val keychainAccount: String
        get() = when (this) {
            GLOBAL -> SecretAccount.AZURE_GLOBAL_CREDENTIALS_JSON
            CHINA -> SecretAccount.AZURE_CHINA_CREDENTIALS_JSON
        }
}

@Serializable
data class AzureCredentials(
    val environment: AzureCloudEnvironment,
    val tenantId: String,
    val clientId: String,
    val clientSecret: String,
    val subscriptionIdsCSV: String
) {
    val subscriptionIds: List<String>
        get() {
            val seen = mutableSetOf<String>()
            val result = mutableListOf<String>()
            for (raw in subscriptionIdsCSV.split(',', ';', '\n', ' ')) {
                val trimmed = raw.trim()
                if (trimmed.isEmpty()) continue
                val key = trimmed.lowercase(Locale.ROOT)
                if (seen.add(key)) {
                    result.add(trimmed)
                }
            }
            return result
        }
}

@Serializable
data class AzureBillingLineItem(
    val id: String,
    val serviceName: String,
    val amount: Double,
    val currency: String
)

@Serializable
data class AzureBillingSummary(
    val environment: AzureCloudEnvironment,
    val subscriptionCount: Int,
    val totalCost: Double,
    val currency: String,
    val items: List<AzureBillingLineItem>,
    val fetchedAtMillis: Long
)
