package com.orbitnode.app.viewmodels

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.orbitnode.app.models.AWSBillingSummary
import com.orbitnode.app.models.AWSCredentials
import com.orbitnode.app.models.AWSRegionConfig
import com.orbitnode.app.models.AliyunBillingSummary
import com.orbitnode.app.models.AliyunCredentials
import com.orbitnode.app.models.AliyunRegionConfig
import com.orbitnode.app.models.AzureBillingSummary
import com.orbitnode.app.models.AzureCloudEnvironment
import com.orbitnode.app.models.AzureCredentials
import com.orbitnode.app.models.CloudNodeSyncPreview
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.DigitalOceanBillingSummary
import com.orbitnode.app.models.GCPBillingConfig
import com.orbitnode.app.models.GCPBillingSummary
import com.orbitnode.app.models.GCPServiceAccountKey
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.VultrBillingSummary
import com.orbitnode.app.services.AWSClient
import com.orbitnode.app.services.AWSException
import com.orbitnode.app.services.AWSService
import com.orbitnode.app.services.AliyunClient
import com.orbitnode.app.services.AliyunException
import com.orbitnode.app.services.AliyunService
import com.orbitnode.app.services.AzureClient
import com.orbitnode.app.services.AzureException
import com.orbitnode.app.services.AzureService
import com.orbitnode.app.services.DigitalOceanClient
import com.orbitnode.app.services.DigitalOceanException
import com.orbitnode.app.services.DigitalOceanService
import com.orbitnode.app.services.GCPBillingClient
import com.orbitnode.app.services.GCPBillingException
import com.orbitnode.app.services.GCPBillingService
import com.orbitnode.app.services.GCPComputeClient
import com.orbitnode.app.services.GCPComputeService
import com.orbitnode.app.services.IPGeoLocating
import com.orbitnode.app.services.IPGeoLocationService
import com.orbitnode.app.services.InMemoryKeyValueStore
import com.orbitnode.app.services.KeyValueStore
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.SecretAccount
import com.orbitnode.app.services.SecretStoring
import com.orbitnode.app.services.VultrClient
import com.orbitnode.app.services.VultrException
import com.orbitnode.app.services.VultrService
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.KSerializer
import kotlinx.serialization.json.Json
import java.util.Locale

class CloudBillingViewModel(
    private val secretStore: SecretStoring,
    private val doClient: DigitalOceanClient = DigitalOceanService(),
    private val gcpBillingClient: GCPBillingClient = GCPBillingService(),
    private val gcpComputeClient: GCPComputeClient = GCPComputeService(),
    private val vultrClient: VultrClient = VultrService(),
    private val awsClient: AWSClient = AWSService(),
    private val aliyunClient: AliyunClient = AliyunService(),
    private val azureClient: AzureClient = AzureService(),
    private val geoLocator: IPGeoLocating = IPGeoLocationService(),
    private val keyValueStore: KeyValueStore = InMemoryKeyValueStore()
) {
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

    var isDigitalOceanConfigured by mutableStateOf(false)
        private set
    var isGCPComputeConfigured by mutableStateOf(false)
        private set
    var isGCPBillingConfigured by mutableStateOf(false)
        private set
    var isVultrConfigured by mutableStateOf(false)
        private set
    var isAWSConfigured by mutableStateOf(false)
        private set
    var isAliyunConfigured by mutableStateOf(false)
        private set
    var isAzureGlobalConfigured by mutableStateOf(false)
        private set
    var isAzureChinaConfigured by mutableStateOf(false)
        private set

    var gcpClientEmail by mutableStateOf<String?>(null)
        private set
    var awsAccessKeyHint by mutableStateOf<String?>(null)
        private set
    var aliyunAccessKeyHint by mutableStateOf<String?>(null)
        private set
    var azureGlobalClientHint by mutableStateOf<String?>(null)
        private set
    var azureChinaClientHint by mutableStateOf<String?>(null)
        private set
    var azureGlobalTenantId by mutableStateOf("")
        private set
    var azureChinaTenantId by mutableStateOf("")
        private set
    var azureGlobalClientId by mutableStateOf("")
        private set
    var azureChinaClientId by mutableStateOf("")
        private set
    var azureGlobalSubscriptions by mutableStateOf("")
        private set
    var azureChinaSubscriptions by mutableStateOf("")
        private set

    var gcpConfig by mutableStateOf(loadJson(GCPBillingConfig.serializer(), Keys.GCP_CONFIG) ?: GCPBillingConfig())
    var awsRegionConfig by mutableStateOf(loadJson(AWSRegionConfig.serializer(), Keys.AWS_REGION_CONFIG) ?: AWSRegionConfig())
    var aliyunRegionConfig by mutableStateOf(loadJson(AliyunRegionConfig.serializer(), Keys.ALIYUN_REGION_CONFIG) ?: AliyunRegionConfig())

    var doSummary by mutableStateOf(loadJson(DigitalOceanBillingSummary.serializer(), Keys.CACHED_DO))
        private set
    var gcpSummary by mutableStateOf(loadJson(GCPBillingSummary.serializer(), Keys.CACHED_GCP))
        private set
    var vultrSummary by mutableStateOf(loadJson(VultrBillingSummary.serializer(), Keys.CACHED_VULTR))
        private set
    var awsSummary by mutableStateOf(loadJson(AWSBillingSummary.serializer(), Keys.CACHED_AWS))
        private set
    var aliyunSummary by mutableStateOf(loadJson(AliyunBillingSummary.serializer(), Keys.CACHED_ALIYUN))
        private set
    var azureGlobalSummary by mutableStateOf(loadJson(AzureBillingSummary.serializer(), Keys.CACHED_AZURE_GLOBAL))
        private set
    var azureChinaSummary by mutableStateOf(loadJson(AzureBillingSummary.serializer(), Keys.CACHED_AZURE_CHINA))
        private set

    var isLoadingDO by mutableStateOf(false)
        private set
    var isLoadingGCP by mutableStateOf(false)
        private set
    var isLoadingVultr by mutableStateOf(false)
        private set
    var isLoadingAWS by mutableStateOf(false)
        private set
    var isLoadingAliyun by mutableStateOf(false)
        private set
    var isLoadingAzureGlobal by mutableStateOf(false)
        private set
    var isLoadingAzureChina by mutableStateOf(false)
        private set
    var syncingProvider by mutableStateOf<CloudProvider?>(null)
        private set

    var doErrorMessage by mutableStateOf<String?>(null)
    var gcpErrorMessage by mutableStateOf<String?>(null)
    var vultrErrorMessage by mutableStateOf<String?>(null)
    var awsErrorMessage by mutableStateOf<String?>(null)
    var aliyunErrorMessage by mutableStateOf<String?>(null)
    var azureGlobalErrorMessage by mutableStateOf<String?>(null)
    var azureChinaErrorMessage by mutableStateOf<String?>(null)
    var syncErrorByProvider by mutableStateOf<Map<CloudProvider, String>>(emptyMap())

    init {
        reloadCredentialState()
    }

    val isAzureConfigured: Boolean get() = isAzureGlobalConfigured || isAzureChinaConfigured
    val isLoadingAzure: Boolean get() = isLoadingAzureGlobal || isLoadingAzureChina
    val isRefreshingAny: Boolean
        get() = isLoadingDO || isLoadingGCP || isLoadingVultr || isLoadingAWS || isLoadingAliyun || isLoadingAzure

    val hasAnyConfiguredProvider: Boolean
        get() = isDigitalOceanConfigured || isGCPComputeConfigured || isVultrConfigured ||
            isAWSConfigured || isAliyunConfigured || isAzureConfigured

    val hasAnyFreeRefreshBillingProvider: Boolean
        get() = isDigitalOceanConfigured || isGCPBillingConfigured || isVultrConfigured ||
            isAliyunConfigured || isAzureConfigured

    val configuredProviderNames: List<String>
        get() = buildList {
            if (isAWSConfigured) add("AWS")
            if (isGCPComputeConfigured) add("GCP")
            if (isAzureConfigured) add("Azure")
            if (isAliyunConfigured) add(CloudProvider.ALIYUN.shortCode)
            if (isDigitalOceanConfigured) add("DO")
            if (isVultrConfigured) add("Vultr")
        }

    val combinedMonthTotalsByCurrency: List<Pair<String, Double>>
        get() {
            val totals = mutableMapOf<String, Double>()
            doSummary?.let { totals["USD"] = (totals["USD"] ?: 0.0) + it.monthToDateUsage }
            gcpSummary?.let {
                val c = it.currency.uppercase(Locale.ROOT)
                totals[c] = (totals[c] ?: 0.0) + it.netCost
            }
            vultrSummary?.let { totals["USD"] = (totals["USD"] ?: 0.0) + it.pendingCharges }
            awsSummary?.let {
                val c = it.currency.uppercase(Locale.ROOT)
                totals[c] = (totals[c] ?: 0.0) + it.totalCost
            }
            aliyunSummary?.let {
                val c = it.currency.uppercase(Locale.ROOT)
                totals[c] = (totals[c] ?: 0.0) + it.monthTotalPretax
            }
            azureGlobalSummary?.let {
                val c = it.currency.uppercase(Locale.ROOT)
                totals[c] = (totals[c] ?: 0.0) + it.totalCost
            }
            azureChinaSummary?.let {
                val c = it.currency.uppercase(Locale.ROOT)
                totals[c] = (totals[c] ?: 0.0) + it.totalCost
            }
            return totals.entries.map { it.key to it.value }.sortedBy { it.first }
        }

    fun isConfigured(provider: CloudProvider): Boolean = when (provider) {
        CloudProvider.GCP -> isGCPComputeConfigured
        CloudProvider.AZURE -> isAzureConfigured
        CloudProvider.DIGITAL_OCEAN -> isDigitalOceanConfigured
        CloudProvider.VULTR -> isVultrConfigured
        CloudProvider.AWS -> isAWSConfigured
        CloudProvider.ALIYUN -> isAliyunConfigured
        CloudProvider.OTHER -> false
    }

    fun reloadCredentialState() {
        val doToken = secretStore.readSecret(SecretAccount.DIGITAL_OCEAN_TOKEN)?.trim().orEmpty()
        isDigitalOceanConfigured = doToken.isNotEmpty()

        val rawSA = secretStore.readSecret(SecretAccount.GCP_SERVICE_ACCOUNT_JSON)
        val parsedSA = rawSA?.let { runCatching { json.decodeFromString(GCPServiceAccountKey.serializer(), it) }.getOrNull() }
        if (parsedSA != null) {
            gcpClientEmail = parsedSA.clientEmail
            isGCPComputeConfigured = true
            isGCPBillingConfigured = gcpConfig.hasBillingTable
        } else {
            gcpClientEmail = null
            isGCPComputeConfigured = false
            isGCPBillingConfigured = false
        }

        val vultrKey = secretStore.readSecret(SecretAccount.VULTR_API_KEY)?.trim().orEmpty()
        isVultrConfigured = vultrKey.isNotEmpty()

        val awsCreds = readAWSCredentials()
        if (awsCreds != null && awsCreds.accessKeyId.isNotEmpty()) {
            isAWSConfigured = true
            awsAccessKeyHint = maskKey(awsCreds.accessKeyId)
        } else {
            isAWSConfigured = false
            awsAccessKeyHint = null
        }

        val aliyunCreds = readAliyunCredentials()
        if (aliyunCreds != null && aliyunCreds.accessKeyId.isNotEmpty()) {
            isAliyunConfigured = true
            aliyunAccessKeyHint = maskKey(aliyunCreds.accessKeyId)
        } else {
            isAliyunConfigured = false
            aliyunAccessKeyHint = null
        }

        val azGlobal = readAzureCredentials(AzureCloudEnvironment.GLOBAL)
        if (azGlobal != null && azGlobal.clientId.isNotEmpty() && azGlobal.tenantId.isNotEmpty() && azGlobal.subscriptionIds.isNotEmpty()) {
            isAzureGlobalConfigured = true
            azureGlobalClientHint = maskKey(azGlobal.clientId)
            azureGlobalTenantId = azGlobal.tenantId
            azureGlobalClientId = azGlobal.clientId
            azureGlobalSubscriptions = azGlobal.subscriptionIdsCSV
        } else {
            isAzureGlobalConfigured = false
            azureGlobalClientHint = null
            azureGlobalTenantId = ""
            azureGlobalClientId = ""
            azureGlobalSubscriptions = ""
        }

        val azChina = readAzureCredentials(AzureCloudEnvironment.CHINA)
        if (azChina != null && azChina.clientId.isNotEmpty() && azChina.tenantId.isNotEmpty() && azChina.subscriptionIds.isNotEmpty()) {
            isAzureChinaConfigured = true
            azureChinaClientHint = maskKey(azChina.clientId)
            azureChinaTenantId = azChina.tenantId
            azureChinaClientId = azChina.clientId
            azureChinaSubscriptions = azChina.subscriptionIdsCSV
        } else {
            isAzureChinaConfigured = false
            azureChinaClientHint = null
            azureChinaTenantId = ""
            azureChinaClientId = ""
            azureChinaSubscriptions = ""
        }
    }

    // MARK: - Save / Clear Credentials

    fun saveDigitalOceanToken(rawToken: String) {
        val trimmed = rawToken.trim()
        if (trimmed.isEmpty()) throw DigitalOceanException.MissingToken()
        secretStore.saveSecret(trimmed, SecretAccount.DIGITAL_OCEAN_TOKEN)
        doErrorMessage = null
        reloadCredentialState()
    }

    fun clearDigitalOceanToken() {
        secretStore.deleteSecret(SecretAccount.DIGITAL_OCEAN_TOKEN)
        doSummary = null
        doErrorMessage = null
        syncErrorByProvider = syncErrorByProvider - CloudProvider.DIGITAL_OCEAN
        keyValueStore.remove(Keys.CACHED_DO)
        reloadCredentialState()
    }

    fun saveGCPCredentials(
        serviceAccountJSON: String?,
        billingTableFQN: String,
        queryProjectId: String,
        computeProjectIds: String
    ) {
        val trimmedTable = billingTableFQN.trim()
        val validatedTable = if (trimmedTable.isEmpty()) "" else GCPBillingService.sanitizeAndValidateTableFQN(trimmedTable)
        var resolvedProjectId = queryProjectId.trim()

        val rawJson = serviceAccountJSON?.trim()
        if (!rawJson.isNullOrEmpty()) {
            val parsed = GCPBillingService.parseServiceAccountJSON(rawJson)
            secretStore.saveSecret(rawJson, SecretAccount.GCP_SERVICE_ACCOUNT_JSON)
            if (resolvedProjectId.isEmpty()) resolvedProjectId = parsed.projectId
        } else {
            val existing = secretStore.readSecret(SecretAccount.GCP_SERVICE_ACCOUNT_JSON)
                ?: throw GCPBillingException.MissingCredentials()
            val parsed = runCatching { json.decodeFromString(GCPServiceAccountKey.serializer(), existing) }.getOrNull()
                ?: throw GCPBillingException.MissingCredentials()
            if (resolvedProjectId.isEmpty()) resolvedProjectId = parsed.projectId
        }

        val newCfg = GCPBillingConfig(
            billingTableFQN = validatedTable,
            queryProjectId = resolvedProjectId,
            computeProjectIds = computeProjectIds.trim()
        )
        gcpConfig = newCfg
        saveJson(GCPBillingConfig.serializer(), newCfg, Keys.GCP_CONFIG)
        gcpErrorMessage = null
        reloadCredentialState()
    }

    fun clearGCPCredentials() {
        secretStore.deleteSecret(SecretAccount.GCP_SERVICE_ACCOUNT_JSON)
        gcpConfig = GCPBillingConfig()
        keyValueStore.remove(Keys.GCP_CONFIG)
        keyValueStore.remove(Keys.CACHED_GCP)
        gcpSummary = null
        gcpErrorMessage = null
        syncErrorByProvider = syncErrorByProvider - CloudProvider.GCP
        reloadCredentialState()
    }

    fun saveVultrAPIKey(rawKey: String) {
        val trimmed = rawKey.trim()
        if (trimmed.isEmpty()) throw VultrException.MissingAPIKey()
        secretStore.saveSecret(trimmed, SecretAccount.VULTR_API_KEY)
        vultrErrorMessage = null
        reloadCredentialState()
    }

    fun clearVultrAPIKey() {
        secretStore.deleteSecret(SecretAccount.VULTR_API_KEY)
        vultrSummary = null
        vultrErrorMessage = null
        syncErrorByProvider = syncErrorByProvider - CloudProvider.VULTR
        keyValueStore.remove(Keys.CACHED_VULTR)
        reloadCredentialState()
    }

    fun saveAWSCredentials(accessKeyId: String, secretAccessKey: String, regionsCSV: String) {
        val ak = accessKeyId.trim()
        val sk = secretAccessKey.trim()
        if (ak.isNotEmpty() || sk.isNotEmpty()) {
            if (ak.isEmpty() || sk.isEmpty()) throw AWSException.MissingCredentials()
            val encoded = json.encodeToString(AWSCredentials.serializer(), AWSCredentials(ak, sk))
            secretStore.saveSecret(encoded, SecretAccount.AWS_CREDENTIALS_JSON)
        } else if (!isAWSConfigured) {
            throw AWSException.MissingCredentials()
        }
        val cfg = AWSRegionConfig(regionsCSV.trim())
        awsRegionConfig = cfg
        saveJson(AWSRegionConfig.serializer(), cfg, Keys.AWS_REGION_CONFIG)
        awsErrorMessage = null
        reloadCredentialState()
    }

    fun clearAWSCredentials() {
        secretStore.deleteSecret(SecretAccount.AWS_CREDENTIALS_JSON)
        awsSummary = null
        awsErrorMessage = null
        syncErrorByProvider = syncErrorByProvider - CloudProvider.AWS
        keyValueStore.remove(Keys.CACHED_AWS)
        reloadCredentialState()
    }

    fun saveAliyunCredentials(accessKeyId: String, accessKeySecret: String, regionsCSV: String) {
        val ak = accessKeyId.trim()
        val sk = accessKeySecret.trim()
        if (ak.isNotEmpty() || sk.isNotEmpty()) {
            if (ak.isEmpty() || sk.isEmpty()) throw AliyunException.MissingCredentials()
            val encoded = json.encodeToString(AliyunCredentials.serializer(), AliyunCredentials(ak, sk))
            secretStore.saveSecret(encoded, SecretAccount.ALIYUN_CREDENTIALS_JSON)
        } else if (!isAliyunConfigured) {
            throw AliyunException.MissingCredentials()
        }
        val cfg = AliyunRegionConfig(regionsCSV.trim())
        aliyunRegionConfig = cfg
        saveJson(AliyunRegionConfig.serializer(), cfg, Keys.ALIYUN_REGION_CONFIG)
        aliyunErrorMessage = null
        reloadCredentialState()
    }

    fun clearAliyunCredentials() {
        secretStore.deleteSecret(SecretAccount.ALIYUN_CREDENTIALS_JSON)
        aliyunSummary = null
        aliyunErrorMessage = null
        syncErrorByProvider = syncErrorByProvider - CloudProvider.ALIYUN
        keyValueStore.remove(Keys.CACHED_ALIYUN)
        reloadCredentialState()
    }

    fun saveAzureCredentials(
        environment: AzureCloudEnvironment,
        tenantId: String,
        clientId: String,
        clientSecret: String,
        subscriptionIdsCSV: String
    ) {
        val existing = readAzureCredentials(environment)
        val resolvedTenant = tenantId.trim()
        val resolvedClient = clientId.trim()
        val resolvedSecret = clientSecret.trim().ifEmpty { existing?.clientSecret.orEmpty() }
        val resolvedSubs = subscriptionIdsCSV.trim()
        if (resolvedTenant.isEmpty() || resolvedClient.isEmpty() || resolvedSecret.isEmpty()) {
            throw AzureException.MissingCredentials()
        }
        val creds = AzureCredentials(environment, resolvedTenant, resolvedClient, resolvedSecret, resolvedSubs)
        if (creds.subscriptionIds.isEmpty()) throw AzureException.InvalidSubscriptionIds()

        val encoded = json.encodeToString(AzureCredentials.serializer(), creds)
        secretStore.saveSecret(encoded, environment.keychainAccount)
        when (environment) {
            AzureCloudEnvironment.GLOBAL -> azureGlobalErrorMessage = null
            AzureCloudEnvironment.CHINA -> azureChinaErrorMessage = null
        }
        reloadCredentialState()
    }

    fun clearAzureCredentials(environment: AzureCloudEnvironment) {
        secretStore.deleteSecret(environment.keychainAccount)
        when (environment) {
            AzureCloudEnvironment.GLOBAL -> {
                azureGlobalSummary = null
                azureGlobalErrorMessage = null
                keyValueStore.remove(Keys.CACHED_AZURE_GLOBAL)
            }
            AzureCloudEnvironment.CHINA -> {
                azureChinaSummary = null
                azureChinaErrorMessage = null
                keyValueStore.remove(Keys.CACHED_AZURE_CHINA)
            }
        }
        syncErrorByProvider = syncErrorByProvider - CloudProvider.AZURE
        reloadCredentialState()
    }

    // MARK: - Billing Refresh (Global refresh intentionally skips paid AWS Cost Explorer!)

    suspend fun refreshAllFreeBilling() = coroutineScope {
        reloadCredentialState()
        val jobs = buildList {
            if (isDigitalOceanConfigured) add(async { refreshDigitalOceanBilling() })
            if (isGCPBillingConfigured) add(async { refreshGCPBilling() })
            if (isVultrConfigured) add(async { refreshVultrBilling() })
            if (isAliyunConfigured) add(async { refreshAliyunBilling() })
            if (isAzureGlobalConfigured) add(async { refreshAzureBilling(AzureCloudEnvironment.GLOBAL) })
            if (isAzureChinaConfigured) add(async { refreshAzureBilling(AzureCloudEnvironment.CHINA) })
        }
        jobs.awaitAll()
    }

    suspend fun refreshAllAzureBilling() = coroutineScope {
        reloadCredentialState()
        val jobs = buildList {
            if (isAzureGlobalConfigured) add(async { refreshAzureBilling(AzureCloudEnvironment.GLOBAL) })
            if (isAzureChinaConfigured) add(async { refreshAzureBilling(AzureCloudEnvironment.CHINA) })
        }
        jobs.awaitAll()
    }

    suspend fun refreshAzureBilling(environment: AzureCloudEnvironment) {
        val creds = readAzureCredentials(environment)
        if (creds == null) {
            val msg = AzureException.MissingCredentials().message
            if (environment == AzureCloudEnvironment.GLOBAL) azureGlobalErrorMessage = msg
            else azureChinaErrorMessage = msg
            return
        }
        if (environment == AzureCloudEnvironment.GLOBAL) {
            isLoadingAzureGlobal = true
            azureGlobalErrorMessage = null
        } else {
            isLoadingAzureChina = true
            azureChinaErrorMessage = null
        }
        try {
            val summary = azureClient.fetchCurrentMonthBilling(creds)
            if (environment == AzureCloudEnvironment.GLOBAL) {
                azureGlobalSummary = summary
                saveJson(AzureBillingSummary.serializer(), summary, Keys.CACHED_AZURE_GLOBAL)
            } else {
                azureChinaSummary = summary
                saveJson(AzureBillingSummary.serializer(), summary, Keys.CACHED_AZURE_CHINA)
            }
        } catch (e: Exception) {
            if (environment == AzureCloudEnvironment.GLOBAL) azureGlobalErrorMessage = e.message
            else azureChinaErrorMessage = e.message
        } finally {
            if (environment == AzureCloudEnvironment.GLOBAL) isLoadingAzureGlobal = false
            else isLoadingAzureChina = false
        }
    }

    suspend fun refreshDigitalOceanBilling() {
        val token = secretStore.readSecret(SecretAccount.DIGITAL_OCEAN_TOKEN)
        if (token.isNullOrEmpty()) {
            doErrorMessage = DigitalOceanException.MissingToken().message
            return
        }
        isLoadingDO = true
        doErrorMessage = null
        try {
            val summary = doClient.fetchBillingSummary(token)
            doSummary = summary
            saveJson(DigitalOceanBillingSummary.serializer(), summary, Keys.CACHED_DO)
        } catch (e: Exception) {
            doErrorMessage = e.message
        } finally {
            isLoadingDO = false
        }
    }

    suspend fun refreshGCPBilling() {
        val rawJson = secretStore.readSecret(SecretAccount.GCP_SERVICE_ACCOUNT_JSON)
        if (rawJson.isNullOrEmpty() || !gcpConfig.hasBillingTable) {
            gcpErrorMessage = GCPBillingException.MissingCredentials().message
            return
        }
        isLoadingGCP = true
        gcpErrorMessage = null
        try {
            val saKey = GCPBillingService.parseServiceAccountJSON(rawJson)
            val summary = gcpBillingClient.fetchCurrentMonthBilling(saKey, gcpConfig)
            gcpSummary = summary
            saveJson(GCPBillingSummary.serializer(), summary, Keys.CACHED_GCP)
        } catch (e: Exception) {
            gcpErrorMessage = e.message
        } finally {
            isLoadingGCP = false
        }
    }

    suspend fun refreshVultrBilling() {
        val apiKey = secretStore.readSecret(SecretAccount.VULTR_API_KEY)
        if (apiKey.isNullOrEmpty()) {
            vultrErrorMessage = VultrException.MissingAPIKey().message
            return
        }
        isLoadingVultr = true
        vultrErrorMessage = null
        try {
            val summary = vultrClient.fetchBillingSummary(apiKey)
            vultrSummary = summary
            saveJson(VultrBillingSummary.serializer(), summary, Keys.CACHED_VULTR)
        } catch (e: Exception) {
            vultrErrorMessage = e.message
        } finally {
            isLoadingVultr = false
        }
    }

    suspend fun refreshAWSBilling() {
        val creds = readAWSCredentials()
        if (creds == null) {
            awsErrorMessage = AWSException.MissingCredentials().message
            return
        }
        isLoadingAWS = true
        awsErrorMessage = null
        try {
            val summary = awsClient.fetchCurrentMonthBilling(creds)
            awsSummary = summary
            saveJson(AWSBillingSummary.serializer(), summary, Keys.CACHED_AWS)
        } catch (e: Exception) {
            awsErrorMessage = e.message
        } finally {
            isLoadingAWS = false
        }
    }

    suspend fun refreshAliyunBilling() {
        val creds = readAliyunCredentials()
        if (creds == null) {
            aliyunErrorMessage = AliyunException.MissingCredentials().message
            return
        }
        isLoadingAliyun = true
        aliyunErrorMessage = null
        try {
            val summary = aliyunClient.fetchCurrentMonthBilling(creds)
            aliyunSummary = summary
            saveJson(AliyunBillingSummary.serializer(), summary, Keys.CACHED_ALIYUN)
        } catch (e: Exception) {
            aliyunErrorMessage = e.message
        } finally {
            isLoadingAliyun = false
        }
    }

    // MARK: - Unified Instance Sync Preview

    suspend fun fetchInstancesPreview(
        provider: CloudProvider,
        existingServers: List<ServerNode>
    ): CloudNodeSyncPreview? {
        syncingProvider = provider
        syncErrorByProvider = syncErrorByProvider - provider
        return try {
            val fetched: List<ServerNode> = when (provider) {
                CloudProvider.DIGITAL_OCEAN -> {
                    val token = secretStore.readSecret(SecretAccount.DIGITAL_OCEAN_TOKEN)
                        ?.takeIf { it.isNotEmpty() } ?: throw DigitalOceanException.MissingToken()
                    doClient.fetchDroplets(token)
                }
                CloudProvider.GCP -> {
                    val rawJson = secretStore.readSecret(SecretAccount.GCP_SERVICE_ACCOUNT_JSON)
                        ?: throw GCPBillingException.MissingCredentials()
                    val saKey = GCPBillingService.parseServiceAccountJSON(rawJson)
                    val projects = gcpConfig.resolvedComputeProjects(saKey.projectId)
                    gcpComputeClient.fetchInstances(saKey, projects)
                }
                CloudProvider.VULTR -> {
                    val key = secretStore.readSecret(SecretAccount.VULTR_API_KEY)
                        ?.takeIf { it.isNotEmpty() } ?: throw VultrException.MissingAPIKey()
                    vultrClient.fetchInstances(key)
                }
                CloudProvider.AWS -> {
                    val creds = readAWSCredentials() ?: throw AWSException.MissingCredentials()
                    awsClient.fetchInstances(creds, awsRegionConfig.regionList)
                }
                CloudProvider.ALIYUN -> {
                    val creds = readAliyunCredentials() ?: throw AliyunException.MissingCredentials()
                    aliyunClient.fetchInstances(creds, aliyunRegionConfig.regionList)
                }
                CloudProvider.AZURE -> {
                    val credsList = listOfNotNull(
                        readAzureCredentials(AzureCloudEnvironment.GLOBAL),
                        readAzureCredentials(AzureCloudEnvironment.CHINA)
                    )
                    if (credsList.isEmpty()) throw AzureException.MissingCredentials()
                    val combined = mutableListOf<ServerNode>()
                    var lastErr: Throwable? = null
                    for (creds in credsList) {
                        try {
                            combined.addAll(azureClient.fetchInstances(creds))
                        } catch (e: AzureException.EmptyInstances) {
                            lastErr = e
                        } catch (e: Exception) {
                            if (credsList.size == 1) throw e
                            lastErr = e
                        }
                    }
                    if (combined.isEmpty()) throw lastErr ?: AzureException.EmptyInstances()
                    combined
                }
                CloudProvider.OTHER -> return null
            }

            val enriched = enrichNodesWithIPGeoLocation(fetched)
            var matched = 0
            var newlyAdded = 0
            for (node in enriched) {
                if (findMatchingIndex(node, existingServers) != null) matched += 1 else newlyAdded += 1
            }

            CloudNodeSyncPreview(provider, enriched, matched, newlyAdded)
        } catch (e: Exception) {
            syncErrorByProvider = syncErrorByProvider + (provider to (e.message ?: "Sync failed"))
            null
        } finally {
            syncingProvider = null
        }
    }

    private suspend fun enrichNodesWithIPGeoLocation(nodes: List<ServerNode>): List<ServerNode> = coroutineScope {
        nodes.map { node ->
            async {
                val ip = node.ipAddress.trim()
                if (ip.isEmpty()) return@async node
                val geo = runCatching { geoLocator.locate(ip) }.getOrNull() ?: return@async node
                node.copy(
                    latitude = geo.latitude,
                    longitude = geo.longitude,
                    regionName = RegionPreset.localizeRegionName(geo.displayRegionName)
                )
            }
        }.awaitAll()
    }

    // MARK: - Helpers

    private fun readAzureCredentials(environment: AzureCloudEnvironment): AzureCredentials? {
        val raw = secretStore.readSecret(environment.keychainAccount) ?: return null
        return runCatching { json.decodeFromString(AzureCredentials.serializer(), raw) }.getOrNull()
    }

    private fun readAWSCredentials(): AWSCredentials? {
        val raw = secretStore.readSecret(SecretAccount.AWS_CREDENTIALS_JSON) ?: return null
        return runCatching { json.decodeFromString(AWSCredentials.serializer(), raw) }.getOrNull()
    }

    private fun readAliyunCredentials(): AliyunCredentials? {
        val raw = secretStore.readSecret(SecretAccount.ALIYUN_CREDENTIALS_JSON) ?: return null
        return runCatching { json.decodeFromString(AliyunCredentials.serializer(), raw) }.getOrNull()
    }

    private fun <T> saveJson(serializer: KSerializer<T>, value: T, key: String) {
        runCatching { keyValueStore.putString(key, json.encodeToString(serializer, value)) }
    }

    private fun <T> loadJson(serializer: KSerializer<T>, key: String): T? {
        val raw = keyValueStore.getString(key) ?: return null
        return runCatching { json.decodeFromString(serializer, raw) }.getOrNull()
    }

    private object Keys {
        const val GCP_CONFIG = "com.orbitnode.gcpBillingConfig"
        const val AWS_REGION_CONFIG = "com.orbitnode.awsRegionConfig"
        const val ALIYUN_REGION_CONFIG = "com.orbitnode.aliyunRegionConfig"
        const val CACHED_DO = "com.orbitnode.cachedDOBillingSummary"
        const val CACHED_GCP = "com.orbitnode.cachedGCPBillingSummary"
        const val CACHED_VULTR = "com.orbitnode.cachedVultrBillingSummary"
        const val CACHED_AWS = "com.orbitnode.cachedAWSBillingSummary"
        const val CACHED_ALIYUN = "com.orbitnode.cachedAliyunBillingSummary"
        const val CACHED_AZURE_GLOBAL = "com.orbitnode.cachedAzureGlobalBillingSummary"
        const val CACHED_AZURE_CHINA = "com.orbitnode.cachedAzureChinaBillingSummary"
    }

    companion object {
        private val cloudInstanceTagRegex = Regex(
            """(DO Droplet #\d+|GCP VM #\d+|Vultr #[A-Za-z0-9\-]+|AWS EC2 #[A-Za-z0-9\-]+|AWS Lightsail #[^|]+|Aliyun ECS #[A-Za-z0-9\-]+|Aliyun SWAS #[A-Za-z0-9\-]+|Azure CN VM #[A-Za-z0-9\-]+|Azure VM #[A-Za-z0-9\-]+)"""
        )

        fun extractCloudInstanceTag(notes: String): String? =
            cloudInstanceTagRegex.find(notes)?.value?.trim()

        fun findMatchingIndex(incoming: ServerNode, existing: List<ServerNode>): Int? {
            val tag = extractCloudInstanceTag(incoming.notes)
            if (tag != null) {
                val idx = existing.indexOfFirst { extractCloudInstanceTag(it.notes) == tag }
                if (idx >= 0) return idx
            }
            val ip = incoming.ipAddress.trim()
            if (ip.isNotEmpty()) {
                val idx = existing.indexOfFirst {
                    it.provider == incoming.provider && it.ipAddress.trim() == ip
                }
                if (idx >= 0) return idx
            }
            return null
        }

        private fun maskKey(key: String): String {
            if (key.length <= 8) return L10n.tr("common.configured_keychain")
            return "${key.take(4)}••••${key.takeLast(4)}"
        }
    }
}
