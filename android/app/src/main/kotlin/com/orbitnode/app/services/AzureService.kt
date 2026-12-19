package com.orbitnode.app.services

import com.orbitnode.app.models.AzureBillingLineItem
import com.orbitnode.app.models.AzureBillingSummary
import com.orbitnode.app.models.AzureCloudEnvironment
import com.orbitnode.app.models.AzureCredentials
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.ServerNotesLocalizer
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import java.net.URL
import java.util.Locale
import kotlin.math.abs
import kotlin.math.max

sealed class AzureException(message: String) : Exception(message) {
    class MissingCredentials : AzureException(
        if (L10n.isEnglish) {
            "Please fill in Azure Tenant ID, Client ID, Client Secret, and Subscription ID first."
        } else {
            "请先完整填写 Azure Tenant ID、Client ID、Client Secret 与 Subscription ID。"
        }
    )

    class InvalidSubscriptionIds : AzureException(
        if (L10n.isEnglish) "Please enter at least one valid Azure Subscription ID."
        else "请至少填写一个有效的 Azure Subscription ID。"
    )

    class OAuthError(val statusCode: Int, detail: String) : AzureException(
        if (L10n.isEnglish) "Azure Entra ID authentication failed (HTTP $statusCode): $detail"
        else "Azure Entra ID 鉴权失败（HTTP $statusCode）：$detail"
    )

    class Unauthorized : AzureException(
        if (L10n.isEnglish) {
            "Azure API denied access (401/403). Verify the Service Principal has Reader (for VMs) and Cost Management Reader (for billing) on the subscription."
        } else {
            "Azure 接口无访问权限（401/403）：请确认服务主体在目标订阅下已授予「读者 / Reader」与「成本管理读者 / Cost Management Reader」只读角色。"
        }
    )

    class HttpError(val statusCode: Int, val detail: String) : AzureException(
        if (L10n.isEnglish) "Azure API error (HTTP $statusCode): $detail"
        else "Azure 接口错误（HTTP $statusCode）：$detail"
    )

    class DecodingError(detail: String) : AzureException(
        if (L10n.isEnglish) "Failed to parse Azure response: $detail"
        else "解析 Azure 响应数据失败：$detail"
    )

    class EmptyInstances : AzureException(
        if (L10n.isEnglish) "No Azure Virtual Machines found in the configured subscription(s)."
        else "在已配置的 Azure 订阅中未找到任何虚拟机实例。"
    )
}

interface AzureClient {
    suspend fun fetchCurrentMonthBilling(credentials: AzureCredentials): AzureBillingSummary
    suspend fun fetchInstances(credentials: AzureCredentials): List<ServerNode>
}

/**
 * Native Microsoft Azure REST client supporting both Azure Global and Azure China (21Vianet).
 */
class AzureService(
    private val transport: HttpTransport = DefaultHttpTransport
) : AzureClient {

    override suspend fun fetchCurrentMonthBilling(credentials: AzureCredentials): AzureBillingSummary {
        val subs = credentials.subscriptionIds
        if (subs.isEmpty()) throw AzureException.InvalidSubscriptionIds()

        val token = requestAccessToken(credentials)
        val baseUrl = credentials.environment.managementBaseURL

        val costByService = mutableMapOf<String, Double>()
        var resolvedCurrency = credentials.environment.defaultCurrency
        var totalCost = 0.0

        for (subId in subs) {
            val res = querySubscriptionMonthCost(baseUrl, subId, token, credentials.environment.defaultCurrency)
            totalCost += res.total
            if (res.currency.isNotEmpty()) resolvedCurrency = res.currency
            for (item in res.items) {
                costByService[item.serviceName] = (costByService[item.serviceName] ?: 0.0) + item.amount
            }
        }

        val mergedItems = costByService.entries
            .filter { abs(it.value) > 0.0001 }
            .map { AzureBillingLineItem(id = it.key, serviceName = it.key, amount = it.value, currency = resolvedCurrency) }
            .sortedByDescending { it.amount }

        return AzureBillingSummary(
            environment = credentials.environment,
            subscriptionCount = subs.size,
            totalCost = totalCost,
            currency = resolvedCurrency,
            items = mergedItems,
            fetchedAtMillis = System.currentTimeMillis()
        )
    }

    private suspend fun querySubscriptionMonthCost(
        baseUrl: String,
        subscriptionId: String,
        accessToken: String,
        fallbackCurrency: String
    ): ParsedCostResult {
        val encodedSub = formEncode(subscriptionId)
        val url = "$baseUrl/subscriptions/$encodedSub/providers/Microsoft.CostManagement/query?api-version=2023-11-01"

        return try {
            executeCostQuery(url, accessToken, "Cost", fallbackCurrency)
        } catch (e: AzureException.HttpError) {
            if (e.statusCode == 400 && (
                    e.detail.contains("cost", ignoreCase = true) ||
                        e.detail.contains("column", ignoreCase = true) ||
                        e.detail.contains("aggregation", ignoreCase = true)
                    )
            ) {
                executeCostQuery(url, accessToken, "PreTaxCost", fallbackCurrency)
            } else {
                throw e
            }
        }
    }

    private suspend fun executeCostQuery(
        url: String,
        accessToken: String,
        costColumnName: String,
        fallbackCurrency: String
    ): ParsedCostResult {
        val body = buildJsonObject {
            put("type", "ActualCost")
            put("timeframe", "MonthToDate")
            put("dataset", buildJsonObject {
                put("granularity", "None")
                put("aggregation", buildJsonObject {
                    put("totalCost", buildJsonObject {
                        put("name", costColumnName)
                        put("function", "Sum")
                    })
                })
                put("grouping", buildJsonArray {
                    add(buildJsonObject {
                        put("type", "Dimension")
                        put("name", "ServiceName")
                    })
                })
            })
        }

        val response = transport.execute(
            HttpRequestSpec(
                url = url,
                method = "POST",
                headers = mapOf(
                    "Authorization" to "Bearer $accessToken",
                    "Content-Type" to "application/json",
                    "Accept" to "application/json"
                ),
                body = body.toString().toByteArray(Charsets.UTF_8),
                timeoutMs = 20_000,
                bypassCache = true
            )
        )

        return when (response.statusCode) {
            in 200..299 -> parseCostManagementResponse(response.bodyString, fallbackCurrency)
            401, 403 -> throw AzureException.Unauthorized()
            else -> {
                val msg = extractAzureErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
                throw AzureException.HttpError(response.statusCode, msg)
            }
        }
    }

    override suspend fun fetchInstances(credentials: AzureCredentials): List<ServerNode> = coroutineScope {
        val subs = credentials.subscriptionIds
        if (subs.isEmpty()) throw AzureException.InvalidSubscriptionIds()

        val token = requestAccessToken(credentials)
        val baseUrl = credentials.environment.managementBaseURL
        val allNodes = mutableListOf<ServerNode>()

        for (subId in subs) {
            val encodedSub = formEncode(subId)
            val vmUrl = "$baseUrl/subscriptions/$encodedSub/providers/Microsoft.Compute/virtualMachines?api-version=2024-03-01&statusOnly=true"
            val nicUrl = "$baseUrl/subscriptions/$encodedSub/providers/Microsoft.Network/networkInterfaces?api-version=2023-11-01"
            val pipUrl = "$baseUrl/subscriptions/$encodedSub/providers/Microsoft.Network/publicIPAddresses?api-version=2023-11-01"

            val vmsDeferred = async { fetchAllARMValues(vmUrl, token, baseUrl) }
            val nicsDeferred = async { fetchAllARMValues(nicUrl, token, baseUrl) }
            val pipsDeferred = async { fetchAllARMValues(pipUrl, token, baseUrl) }

            val subNodes = buildServerNodes(
                vmPages = vmsDeferred.await(),
                nicPages = nicsDeferred.await(),
                publicIPPages = pipsDeferred.await(),
                environment = credentials.environment,
                subscriptionId = subId
            )
            allNodes.addAll(subNodes)
        }

        if (allNodes.isEmpty()) throw AzureException.EmptyInstances()
        allNodes
    }

    private suspend fun fetchAllARMValues(
        initialUrl: String,
        accessToken: String,
        expectedBaseUrl: String
    ): List<String> {
        val pages = mutableListOf<String>()
        var nextUrl: String? = initialUrl
        var pageCount = 0
        val expectedHost = runCatching { URL(expectedBaseUrl).host.lowercase(Locale.ROOT) }.getOrNull()

        while (nextUrl != null && pageCount < 10) {
            pageCount += 1
            val parsed = runCatching { URL(nextUrl) }.getOrNull()
            if (parsed == null || !parsed.protocol.equals("https", ignoreCase = true) ||
                !parsed.host.equals(expectedHost, ignoreCase = true)
            ) {
                break
            }

            val response = transport.execute(
                HttpRequestSpec(
                    url = nextUrl,
                    method = "GET",
                    headers = mapOf(
                        "Authorization" to "Bearer $accessToken",
                        "Accept" to "application/json"
                    ),
                    timeoutMs = 20_000,
                    bypassCache = true
                )
            )

            when (response.statusCode) {
                in 200..299 -> {
                    val body = response.bodyString
                    pages.add(body)
                    val obj = runCatching { json.parseToJsonElement(body).jsonObject }.getOrNull()
                    nextUrl = obj?.str("nextLink")?.takeIf { it.isNotEmpty() }
                }
                401, 403 -> throw AzureException.Unauthorized()
                else -> {
                    val msg = extractAzureErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
                    throw AzureException.HttpError(response.statusCode, msg)
                }
            }
        }
        return pages
    }

    suspend fun requestAccessToken(credentials: AzureCredentials): String {
        val req = makeOAuthTokenRequest(credentials)
        val response = transport.execute(req)
        val obj = runCatching { json.parseToJsonElement(response.bodyString).jsonObject }.getOrNull()
        val token = obj?.str("access_token")
        if (response.statusCode !in 200..299 || token.isNullOrEmpty()) {
            val msg = obj?.str("error_description") ?: obj?.str("error") ?: "HTTP ${response.statusCode}"
            throw AzureException.OAuthError(response.statusCode, msg)
        }
        return token
    }

    data class ParsedCostResult(
        val total: Double,
        val currency: String,
        val items: List<AzureBillingLineItem>
    )

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull
        private fun JsonObject.intVal(key: String): Int? =
            (this[key] as? JsonPrimitive)?.intOrNull ?: str(key)?.toIntOrNull()
        private fun JsonObject.bool(key: String): Boolean? = (this[key] as? JsonPrimitive)?.booleanOrNull

        fun makeOAuthTokenRequest(credentials: AzureCredentials): HttpRequestSpec {
            val tenant = credentials.tenantId.trim()
            val clientId = credentials.clientId.trim()
            val clientSecret = credentials.clientSecret.trim()
            if (tenant.isEmpty() || clientId.isEmpty() || clientSecret.isEmpty()) {
                throw AzureException.MissingCredentials()
            }

            val encodedTenant = formEncode(tenant)
            val url = "${credentials.environment.authorityHost}/$encodedTenant/oauth2/v2.0/token"
            val params = listOf(
                "grant_type" to "client_credentials",
                "client_id" to clientId,
                "client_secret" to clientSecret,
                "scope" to credentials.environment.oauthScope
            )
            val bodyStr = params.joinToString("&") { "${formEncode(it.first)}=${formEncode(it.second)}" }
            return HttpRequestSpec(
                url = url,
                method = "POST",
                headers = mapOf(
                    "Content-Type" to "application/x-www-form-urlencoded",
                    "Accept" to "application/json"
                ),
                body = bodyStr.toByteArray(Charsets.UTF_8),
                timeoutMs = 15_000,
                bypassCache = true
            )
        }

        fun parseCostManagementResponse(raw: String, fallbackCurrency: String = "USD"): ParsedCostResult {
            val root = runCatching { json.parseToJsonElement(raw).jsonObject }.getOrNull()
            val props = root?.get("properties") as? JsonObject
            val columns = props?.get("columns") as? JsonArray
            val rows = props?.get("rows") as? JsonArray
            if (columns == null || rows == null) {
                throw AzureException.DecodingError(
                    if (L10n.isEnglish) "Missing properties.columns or rows" else "缺少 properties.columns 或 rows 字段"
                )
            }

            val colNames = columns.map { ((it as? JsonObject)?.str("name").orEmpty()).lowercase(Locale.ROOT) }
            val costIdx = colNames.indexOfFirst { it == "cost" || it == "pretaxcost" || it == "totalcost" }
                .takeIf { it >= 0 } ?: 0
            val serviceIdx = colNames.indexOfFirst { it == "servicename" || it == "meter" }
                .takeIf { it >= 0 } ?: if (colNames.size > 1) 1 else -1
            val currencyIdx = colNames.indexOfFirst { it == "currency" }

            var resolvedCurrency = fallbackCurrency
            val byService = mutableMapOf<String, Double>()
            var total = 0.0

            for (rowElem in rows) {
                val row = rowElem as? JsonArray ?: continue
                if (costIdx !in 0 until row.size) continue
                val costPrim = row[costIdx] as? JsonPrimitive ?: continue
                val amount = costPrim.doubleOrNull ?: costPrim.contentOrNull?.toDoubleOrNull() ?: continue

                if (currencyIdx in 0 until row.size) {
                    val curr = (row[currencyIdx] as? JsonPrimitive)?.contentOrNull
                    if (!curr.isNullOrBlank()) resolvedCurrency = curr.uppercase(Locale.ROOT)
                }

                val serviceName = if (serviceIdx in 0 until row.size) {
                    (row[serviceIdx] as? JsonPrimitive)?.contentOrNull?.trim()?.takeIf { it.isNotEmpty() }
                } else {
                    null
                } ?: if (L10n.isEnglish) "Other Azure Services" else "其他 Azure 服务"

                total += amount
                byService[serviceName] = (byService[serviceName] ?: 0.0) + amount
            }

            val items = byService.entries
                .filter { abs(it.value) > 0.0001 }
                .map { AzureBillingLineItem(id = it.key, serviceName = it.key, amount = it.value, currency = resolvedCurrency) }
                .sortedByDescending { it.amount }

            return ParsedCostResult(total, resolvedCurrency, items)
        }

        fun parseVirtualMachinesResponse(
            vmJson: String,
            nicJson: String,
            publicIPJson: String,
            environment: AzureCloudEnvironment,
            subscriptionId: String
        ): List<ServerNode> = buildServerNodes(
            vmPages = listOf(vmJson),
            nicPages = listOf(nicJson),
            publicIPPages = listOf(publicIPJson),
            environment = environment,
            subscriptionId = subscriptionId
        )

        fun buildServerNodes(
            vmPages: List<String>,
            nicPages: List<String>,
            publicIPPages: List<String>,
            environment: AzureCloudEnvironment,
            subscriptionId: String
        ): List<ServerNode> {
            // 1. Public IP ID -> IPv4
            val publicIPByID = mutableMapOf<String, String>()
            for (pageStr in publicIPPages) {
                val valueList = parseValueArray(pageStr)
                for (pip in valueList) {
                    val id = pip.str("id")?.lowercase(Locale.ROOT) ?: continue
                    val ip = (pip["properties"] as? JsonObject)?.str("ipAddress")?.trim()
                    if (!ip.isNullOrEmpty()) publicIPByID[id] = ip
                }
            }

            // 2. NIC ID -> (publicIP, privateIP)
            val nicAddrByID = mutableMapOf<String, Pair<String?, String?>>()
            for (pageStr in nicPages) {
                val valueList = parseValueArray(pageStr)
                for (nic in valueList) {
                    val id = nic.str("id")?.lowercase(Locale.ROOT) ?: continue
                    val props = nic["properties"] as? JsonObject
                    val ipConfigs = (props?.get("ipConfigurations") as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                    var foundPublic: String? = null
                    var foundPrivate: String? = null
                    for (cfg in ipConfigs) {
                        val cfgProps = cfg["properties"] as? JsonObject ?: continue
                        if (foundPublic == null) {
                            val pipId = (cfgProps["publicIPAddress"] as? JsonObject)?.str("id")?.lowercase(Locale.ROOT)
                            if (pipId != null) foundPublic = publicIPByID[pipId]
                        }
                        if (foundPrivate == null) {
                            val priv = cfgProps.str("privateIPAddress")?.trim()
                            if (!priv.isNullOrEmpty()) foundPrivate = priv
                        }
                    }
                    nicAddrByID[id] = foundPublic to foundPrivate
                }
            }

            // 3. VMs -> ServerNodes
            val nodes = mutableListOf<ServerNode>()
            val defaultCurrency = if (environment == AzureCloudEnvironment.CHINA) BillingCurrency.CNY else BillingCurrency.USD

            for (pageStr in vmPages) {
                val vmList = parseValueArray(pageStr)
                for (vm in vmList) {
                    val name = vm.str("name") ?: continue
                    val location = vm.str("location").orEmpty()
                    val props = vm["properties"] as? JsonObject

                    val nicRefs = ((props?.get("networkProfile") as? JsonObject)?.get("networkInterfaces") as? JsonArray)
                        .orEmpty()
                        .mapNotNull { it as? JsonObject }
                        .sortedByDescending { (it["properties"] as? JsonObject)?.bool("primary") == true }

                    var publicIP: String? = null
                    var privateIP: String? = null
                    for (ref in nicRefs) {
                        val nicId = ref.str("id")?.lowercase(Locale.ROOT) ?: continue
                        val addr = nicAddrByID[nicId] ?: continue
                        if (publicIP == null) publicIP = addr.first
                        if (privateIP == null) privateIP = addr.second
                    }

                    val resolvedIP = publicIP ?: privateIP ?: ""
                    if (resolvedIP.isEmpty()) continue

                    val coord = RegionPreset.azureCoordinate(location, environment)
                    val vmSize = (props?.get("hardwareProfile") as? JsonObject)?.str("vmSize").orEmpty()
                    val (cpu, memoryGB) = estimateSpecs(vmSize)

                    val storageProfile = props?.get("storageProfile") as? JsonObject
                    val osDisk = storageProfile?.get("osDisk") as? JsonObject
                    val osProfile = props?.get("osProfile") as? JsonObject
                    val osType = osDisk?.str("osType")
                        ?: if (osProfile?.get("windowsConfiguration") != null) "Windows" else "Linux"
                    val isWindows = osType.equals("Windows", ignoreCase = true)
                    val diskGB = max(1, osDisk?.intVal("diskSizeGB") ?: if (isWindows) 127 else 30)

                    val uniqueTagId = props?.str("vmId")?.trim()?.takeIf { it.isNotEmpty() } ?: name
                    val tagPrefix = if (environment == AzureCloudEnvironment.CHINA) "Azure CN VM" else "Azure VM"

                    val noteParts = mutableListOf(
                        "$tagPrefix #$uniqueTagId",
                        ServerNotesLocalizer.field(ServerNotesLocalizer.Field.REGION, location)
                    )
                    if (vmSize.isNotEmpty()) {
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.MACHINE, vmSize))
                    }
                    val imgRef = storageProfile?.get("imageReference") as? JsonObject
                    val imgSummary = listOfNotNull(imgRef?.str("offer"), imgRef?.str("sku"))
                        .filter { it.isNotEmpty() }.joinToString(" ")
                    noteParts.add(
                        ServerNotesLocalizer.field(
                            ServerNotesLocalizer.Field.OS,
                            imgSummary.ifEmpty { osType }
                        )
                    )
                    val statuses = ((props?.get("instanceView") as? JsonObject)?.get("statuses") as? JsonArray)
                        .orEmpty().mapNotNull { it as? JsonObject }
                    statuses.firstOrNull { it.str("code").orEmpty().startsWith("PowerState/") }?.let { ps ->
                        val label = ps.str("displayStatus")
                            ?: ps.str("code")?.removePrefix("PowerState/").orEmpty()
                        if (label.isNotEmpty()) {
                            noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, label))
                        }
                    }
                    if (publicIP == null && privateIP != null) {
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PRIVATE_IP_ONLY, privateIP))
                    }
                    if (subscriptionId.isNotEmpty()) {
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PROJECT, subscriptionId.take(8)))
                    }

                    nodes.add(
                        ServerNode(
                            name = name,
                            provider = CloudProvider.AZURE,
                            regionName = coord.regionName,
                            latitude = coord.latitude,
                            longitude = coord.longitude,
                            ipAddress = resolvedIP,
                            port = if (isWindows) 3389 else 22,
                            cpuCores = cpu,
                            memoryGB = memoryGB,
                            diskGB = diskGB,
                            monthlyTrafficGB = null,
                            price = 0.0,
                            currency = defaultCurrency,
                            billingCycle = BillingCycle.PAY_AS_YOU_GO,
                            renewalDateMillis = null,
                            notes = noteParts.joinToString(" | "),
                            isSample = false
                        )
                    )
                }
            }
            return nodes
        }

        private fun parseValueArray(raw: String): List<JsonObject> {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                (root["value"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
            } catch (e: Exception) {
                throw AzureException.DecodingError(e.message ?: "Invalid ARM JSON")
            }
        }

        private val vmSizeRegex = Regex("""standard_([a-z]+)(\d+)""")

        fun estimateSpecs(vmSize: String): Pair<Int, Double> {
            val key = vmSize.trim().lowercase(Locale.ROOT)
            val exact = mapOf(
                "standard_b1ls" to (1 to 0.5),
                "standard_b1s" to (1 to 1.0),
                "standard_b1ms" to (1 to 2.0),
                "standard_b2s" to (2 to 4.0),
                "standard_b2ms" to (2 to 8.0),
                "standard_b2ats_v2" to (2 to 1.0),
                "standard_b2pts_v2" to (2 to 1.0),
                "standard_b2als_v2" to (2 to 4.0),
                "standard_b2pls_v2" to (2 to 4.0),
                "standard_b4ms" to (4 to 16.0),
                "standard_b8ms" to (8 to 32.0),
                "standard_d2s_v3" to (2 to 8.0),
                "standard_d2s_v4" to (2 to 8.0),
                "standard_d2s_v5" to (2 to 8.0),
                "standard_d2as_v5" to (2 to 8.0),
                "standard_d2ps_v5" to (2 to 8.0),
                "standard_d4s_v3" to (4 to 16.0),
                "standard_d4s_v4" to (4 to 16.0),
                "standard_d4s_v5" to (4 to 16.0),
                "standard_d8s_v5" to (8 to 32.0),
                "standard_e2s_v5" to (2 to 16.0),
                "standard_e4s_v5" to (4 to 32.0),
                "standard_f2s_v2" to (2 to 4.0),
                "standard_f4s_v2" to (4 to 8.0),
                "standard_f8s_v2" to (8 to 16.0)
            )
            exact[key]?.let { return it }

            val match = vmSizeRegex.find(key)
            if (match != null) {
                val family = match.groupValues[1]
                val vcpu = match.groupValues[2].toIntOrNull()
                if (vcpu != null && vcpu > 0) {
                    val ratio = when {
                        family.startsWith("e") || family.startsWith("m") -> 8.0
                        family.startsWith("f") -> 2.0
                        else -> 4.0
                    }
                    return vcpu to (vcpu * ratio)
                }
            }
            return 2 to 4.0
        }

        fun formEncode(value: String): String {
            val bytes = value.toByteArray(Charsets.UTF_8)
            val sb = StringBuilder(bytes.size)
            for (b in bytes) {
                val c = b.toInt() and 0xFF
                val isSafe = (c in 'A'.code..'Z'.code) ||
                    (c in 'a'.code..'z'.code) ||
                    (c in '0'.code..'9'.code) ||
                    c == '-'.code || c == '.'.code || c == '_'.code || c == '~'.code
                if (isSafe) sb.append(c.toChar())
                else sb.append(String.format(Locale.US, "%%%02X", c))
            }
            return sb.toString()
        }

        fun extractAzureErrorMessage(raw: String): String? {
            return runCatching {
                val obj = json.parseToJsonElement(raw).jsonObject
                val err = obj["error"] as? JsonObject
                err?.str("message")?.takeIf { it.isNotEmpty() } ?: obj.str("message")
            }.getOrNull()
        }
    }
}
