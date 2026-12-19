package com.orbitnode.app.services

import com.orbitnode.app.models.AliyunBillingLineItem
import com.orbitnode.app.models.AliyunBillingSummary
import com.orbitnode.app.models.AliyunCredentials
import com.orbitnode.app.models.AliyunRegionConfig
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerDateParser
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.ServerNotesLocalizer
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import java.security.MessageDigest
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import kotlin.math.abs
import kotlin.math.max

sealed class AliyunException(message: String) : Exception(message) {
    class MissingCredentials : AliyunException(
        if (L10n.isEnglish) "Please configure Alibaba Cloud RAM AccessKey ID and AccessKey Secret first."
        else "请先配置阿里云 RAM 子账号 AccessKey ID 与 AccessKey Secret。"
    )

    class Unauthorized(detail: String) : AliyunException(
        if (L10n.isEnglish) "Alibaba Cloud auth or RAM permission error: $detail"
        else "阿里云鉴权或 RAM 权限不足：$detail"
    )

    class ApiError(val code: String, detail: String) : AliyunException(
        if (L10n.isEnglish) "Alibaba Cloud API error ($code): $detail"
        else "阿里云接口返回错误（$code）：$detail"
    )

    class DecodingError(detail: String) : AliyunException(
        if (L10n.isEnglish) "Failed to parse Alibaba Cloud response: $detail"
        else "解析阿里云响应失败：$detail"
    )

    class EmptyInstances(regions: List<String>) : AliyunException(
        if (L10n.isEnglish) "No ECS or SWAS instances found in regions: ${regions.joinToString(", ")}."
        else "在区域 ${regions.joinToString(", ")} 下未发现 ECS 或轻量应用服务器实例。"
    )
}

interface AliyunClient {
    suspend fun fetchCurrentMonthBilling(credentials: AliyunCredentials): AliyunBillingSummary
    suspend fun fetchInstances(credentials: AliyunCredentials, regions: List<String>): List<ServerNode>
}

class AliyunService(
    private val transport: HttpTransport = DefaultHttpTransport
) : AliyunClient {

    override suspend fun fetchCurrentMonthBilling(credentials: AliyunCredentials): AliyunBillingSummary = coroutineScope {
        validate(credentials)

        val billingCycle = LocalDate.now().format(DateTimeFormatter.ofPattern("yyyy-MM", Locale.US))

        val balanceReq = makeSignedRequest(
            host = "business.aliyuncs.com",
            action = "QueryAccountBalance",
            version = "2017-12-14",
            queryParams = emptyMap(),
            credentials = credentials
        )
        val billReq = makeSignedRequest(
            host = "business.aliyuncs.com",
            action = "QueryBillOverview",
            version = "2017-12-14",
            queryParams = mapOf("BillingCycle" to billingCycle),
            credentials = credentials
        )

        val balanceDeferred = async { performRequest(balanceReq) }
        val billDeferred = async { performRequest(billReq) }

        val balance = parseAccountBalanceResponse(balanceDeferred.await())
        val overview = parseBillOverviewResponse(billDeferred.await(), billingCycle)

        AliyunBillingSummary(
            billingCycle = billingCycle,
            availableBalance = balance.availableAmount,
            monthTotalPretax = overview.totalPretax,
            monthTotalDiscount = overview.totalDiscount,
            currency = overview.currency.ifEmpty { balance.currency },
            items = overview.items,
            fetchedAtMillis = System.currentTimeMillis()
        )
    }

    override suspend fun fetchInstances(credentials: AliyunCredentials, regions: List<String>): List<ServerNode> =
        coroutineScope {
            validate(credentials)
            val targetRegions = regions.ifEmpty { AliyunRegionConfig().regionList }

            val tasks = targetRegions.flatMap { region ->
                listOf(
                    async { runCatching { fetchECSInstances(credentials, region) } },
                    async { runCatching { fetchSWASInstances(credentials, region) } }
                )
            }
            val results = tasks.awaitAll()
            val collected = mutableListOf<ServerNode>()
            var firstError: Throwable? = null

            for (res in results) {
                res.onSuccess { collected.addAll(it) }
                res.onFailure { if (firstError == null) firstError = it }
            }

            if (collected.isEmpty()) {
                if (firstError != null) throw firstError
                throw AliyunException.EmptyInstances(targetRegions)
            }

            collected.sortBy { it.name.lowercase(Locale.ROOT) }
            collected
        }

    private suspend fun fetchECSInstances(credentials: AliyunCredentials, region: String): List<ServerNode> {
        val req = makeSignedRequest(
            host = "ecs.$region.aliyuncs.com",
            action = "DescribeInstances",
            version = "2014-05-26",
            queryParams = mapOf("RegionId" to region, "PageSize" to "100"),
            credentials = credentials
        )
        return parseECSInstancesResponse(performRequest(req), region)
    }

    private suspend fun fetchSWASInstances(credentials: AliyunCredentials, region: String): List<ServerNode> {
        val req = makeSignedRequest(
            host = "swas.$region.aliyuncs.com",
            action = "ListInstances",
            version = "2020-06-01",
            queryParams = mapOf("RegionId" to region, "PageSize" to "100"),
            credentials = credentials
        )
        return parseSWASInstancesResponse(performRequest(req), region)
    }

    private suspend fun performRequest(request: HttpRequestSpec): String {
        val response = transport.execute(request)
        if (response.statusCode !in 200..299) {
            val obj = runCatching { json.parseToJsonElement(response.bodyString).jsonObject }.getOrNull()
            val code = obj?.str("Code")
            if (!code.isNullOrEmpty()) {
                val msg = obj.str("Message") ?: code
                if (
                    response.statusCode == 401 || response.statusCode == 403 ||
                    code.contains("Forbidden") || code.contains("InvalidAccessKey") ||
                    code.contains("SignatureDoesNotMatch")
                ) {
                    throw AliyunException.Unauthorized("$code: $msg")
                }
                throw AliyunException.ApiError(code, msg)
            }
            throw AliyunException.ApiError("HTTP ${response.statusCode}", "HTTP ${response.statusCode}")
        }
        return response.bodyString
    }

    private fun validate(credentials: AliyunCredentials) {
        if (credentials.accessKeyId.trim().isEmpty() || credentials.accessKeySecret.trim().isEmpty()) {
            throw AliyunException.MissingCredentials()
        }
    }

    data class ParsedBalance(val availableAmount: Double, val currency: String)
    data class ParsedBillOverview(
        val totalPretax: Double,
        val totalDiscount: Double,
        val currency: String,
        val items: List<AliyunBillingLineItem>
    )

    companion object {
        private val json = Json { ignoreUnknownKeys = true }
        private val utcFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
            .withZone(ZoneOffset.UTC)

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull
        private fun JsonObject.dbl(key: String): Double? =
            (this[key] as? JsonPrimitive)?.doubleOrNull ?: str(key)?.replace(",", "")?.toDoubleOrNull()
        private fun JsonObject.intVal(key: String): Int? =
            (this[key] as? JsonPrimitive)?.intOrNull ?: str(key)?.toIntOrNull()
        private fun JsonObject.bool(key: String): Boolean? = (this[key] as? JsonPrimitive)?.booleanOrNull

        fun makeSignedRequest(
            host: String,
            action: String,
            version: String,
            queryParams: Map<String, String>,
            credentials: AliyunCredentials,
            instant: Instant = Instant.now(),
            nonce: String = UUID.randomUUID().toString()
        ): HttpRequestSpec {
            val timestamp = utcFormatter.format(instant)
            val emptyPayloadHash = sha256Hex(ByteArray(0))

            val encodedPairs = queryParams.entries
                .map { rfc3986Encode(it.key) to rfc3986Encode(it.value) }
                .sortedWith(compareBy({ it.first }, { it.second }))
            val canonicalQueryString = encodedPairs.joinToString("&") { "${it.first}=${it.second}" }

            val headersMap = linkedMapOf(
                "host" to host,
                "x-acs-action" to action,
                "x-acs-content-sha256" to emptyPayloadHash,
                "x-acs-date" to timestamp,
                "x-acs-signature-nonce" to nonce,
                "x-acs-version" to version
            )
            val sortedHeaderKeys = headersMap.keys.sorted()
            val canonicalHeaders = sortedHeaderKeys.joinToString("") { "$it:${headersMap[it]}\n" }
            val signedHeaders = sortedHeaderKeys.joinToString(";")

            val canonicalRequest = listOf(
                "GET",
                "/",
                canonicalQueryString,
                canonicalHeaders,
                signedHeaders,
                emptyPayloadHash
            ).joinToString("\n")

            val stringToSign = "ACS3-HMAC-SHA256\n${sha256Hex(canonicalRequest.toByteArray(Charsets.UTF_8))}"
            val signature = hmacSha256Hex(
                credentials.accessKeySecret.toByteArray(Charsets.UTF_8),
                stringToSign.toByteArray(Charsets.UTF_8)
            )
            val authorization =
                "ACS3-HMAC-SHA256 Credential=${credentials.accessKeyId},SignedHeaders=$signedHeaders,Signature=$signature"

            val url = if (canonicalQueryString.isEmpty()) "https://$host/" else "https://$host/?$canonicalQueryString"
            val reqHeaders = mapOf(
                "host" to host,
                "x-acs-action" to action,
                "x-acs-version" to version,
                "x-acs-date" to timestamp,
                "x-acs-signature-nonce" to nonce,
                "x-acs-content-sha256" to emptyPayloadHash,
                "Authorization" to authorization,
                "Accept" to "application/json"
            )
            return HttpRequestSpec(url = url, method = "GET", headers = reqHeaders, timeoutMs = 20_000)
        }

        fun rfc3986Encode(value: String): String {
            val bytes = value.toByteArray(Charsets.UTF_8)
            val sb = StringBuilder(bytes.size)
            for (b in bytes) {
                val c = b.toInt() and 0xFF
                val isUnreserved = (c in 'A'.code..'Z'.code) ||
                    (c in 'a'.code..'z'.code) ||
                    (c in '0'.code..'9'.code) ||
                    c == '-'.code || c == '_'.code || c == '.'.code || c == '~'.code
                if (isUnreserved) {
                    sb.append(c.toChar())
                } else {
                    sb.append(String.format(Locale.US, "%%%02X", c))
                }
            }
            return sb.toString()
        }

        private fun sha256Hex(data: ByteArray): String =
            MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it) }

        private fun hmacSha256Hex(key: ByteArray, data: ByteArray): String {
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(key, "HmacSHA256"))
            return mac.doFinal(data).joinToString("") { "%02x".format(it) }
        }

        fun parseAccountBalanceResponse(raw: String): ParsedBalance {
            return try {
                val obj = json.parseToJsonElement(raw).jsonObject
                if (obj.bool("Success") == false) {
                    throw AliyunException.ApiError(
                        obj.str("Code") ?: "Error",
                        obj.str("Message") ?: if (L10n.isEnglish) "Failed to query balance" else "查询余额失败"
                    )
                }
                val dataObj = obj["Data"] as? JsonObject
                val amount = dataObj?.dbl("AvailableAmount") ?: 0.0
                val currency = dataObj?.str("Currency") ?: "CNY"
                ParsedBalance(amount, currency)
            } catch (e: AliyunException) {
                throw e
            } catch (e: Exception) {
                throw AliyunException.DecodingError(e.message ?: "Invalid balance JSON")
            }
        }

        fun parseBillOverviewResponse(raw: String, billingCycle: String): ParsedBillOverview {
            return try {
                val obj = json.parseToJsonElement(raw).jsonObject
                if (obj.bool("Success") == false) {
                    throw AliyunException.ApiError(
                        obj.str("Code") ?: "Error",
                        obj.str("Message") ?: if (L10n.isEnglish) "Failed to query monthly bill" else "查询月账单失败"
                    )
                }
                val dataObj = obj["Data"] as? JsonObject
                val itemsContainer = dataObj?.get("Items") as? JsonObject
                val rawItems = (itemsContainer?.get("Item") as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }

                val grouped = mutableMapOf<String, Triple<Double, Double, String>>()
                var totalPretax = 0.0
                var totalDiscount = 0.0
                var currency = "CNY"

                for (entry in rawItems) {
                    val name = entry.str("ProductName") ?: entry.str("ProductDetail")
                        ?: if (L10n.isEnglish) "Other Services" else "其他服务"
                    val pretax = entry.dbl("PretaxAmount") ?: 0.0
                    val discount = entry.dbl("InvoiceDiscount") ?: 0.0
                    val curr = entry.str("Currency") ?: "CNY"
                    currency = curr
                    totalPretax += pretax
                    totalDiscount += discount

                    val existing = grouped[name]
                    grouped[name] = Triple(
                        (existing?.first ?: 0.0) + pretax,
                        (existing?.second ?: 0.0) + discount,
                        curr
                    )
                }

                val items = grouped.entries.map { (k, v) ->
                    AliyunBillingLineItem(
                        id = "$billingCycle-$k",
                        productName = k,
                        pretaxAmount = v.first,
                        discountAmount = v.second,
                        currency = v.third
                    )
                }
                    .filter { abs(it.pretaxAmount) >= 0.001 || abs(it.discountAmount) >= 0.001 }
                    .sortedByDescending { it.pretaxAmount }

                ParsedBillOverview(totalPretax, totalDiscount, currency, items)
            } catch (e: AliyunException) {
                throw e
            } catch (e: Exception) {
                throw AliyunException.DecodingError(e.message ?: "Invalid bill overview JSON")
            }
        }

        fun parseECSInstancesResponse(raw: String, defaultRegion: String): List<ServerNode> {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val container = root["Instances"] as? JsonObject
                val list = (container?.get("Instance") as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                list.mapNotNull { inst ->
                    val instanceId = inst.str("InstanceId") ?: return@mapNotNull null
                    val region = inst.str("RegionId") ?: defaultRegion
                    val coord = RegionPreset.aliyunCoordinate(region)

                    val pubList = ((inst["PublicIpAddress"] as? JsonObject)?.get("IpAddress") as? JsonArray).orEmpty()
                        .mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.firstOrNull { it.isNotEmpty() }
                    val eip = (inst["EipAddress"] as? JsonObject)?.str("IpAddress")?.takeIf { it.isNotEmpty() }
                    val privList = (((inst["VpcAttributes"] as? JsonObject)?.get("PrivateIpAddress") as? JsonObject)
                        ?.get("IpAddress") as? JsonArray).orEmpty()
                        .mapNotNull { (it as? JsonPrimitive)?.contentOrNull }.firstOrNull { it.isNotEmpty() }
                    val ip = pubList ?: eip ?: privList ?: ""

                    val name = inst.str("InstanceName")?.takeIf { it.isNotEmpty() } ?: instanceId
                    val memoryGB = max(0.25, (inst.intVal("Memory") ?: 1024) / 1024.0)
                    val renewalMillis = ServerDateParser.parse(inst.str("ExpiredTime"))
                    val cycle = if (inst.str("InstanceChargeType") == "PrePaid") BillingCycle.MONTHLY else BillingCycle.PAY_AS_YOU_GO

                    val notes = mutableListOf("Aliyun ECS #$instanceId")
                    inst.str("InstanceType")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.SPEC, it))
                    }
                    inst.str("OSName")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.OS, it))
                    }
                    inst.str("Status")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, it))
                    }

                    ServerNode(
                        name = name,
                        provider = CloudProvider.ALIYUN,
                        regionName = coord.regionName,
                        latitude = coord.latitude,
                        longitude = coord.longitude,
                        ipAddress = ip,
                        port = 22,
                        cpuCores = max(1, inst.intVal("Cpu") ?: 1),
                        memoryGB = memoryGB,
                        diskGB = 40,
                        monthlyTrafficGB = null,
                        price = 0.0,
                        currency = BillingCurrency.CNY,
                        billingCycle = cycle,
                        renewalDateMillis = renewalMillis,
                        notes = notes.joinToString(" | "),
                        isSample = false
                    )
                }
            } catch (e: Exception) {
                throw AliyunException.DecodingError(e.message ?: "Invalid ECS JSON")
            }
        }

        fun parseSWASInstancesResponse(raw: String, defaultRegion: String): List<ServerNode> {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val list = (root["Instances"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                list.mapNotNull { inst ->
                    val instanceId = inst.str("InstanceId") ?: return@mapNotNull null
                    val region = inst.str("RegionId") ?: defaultRegion
                    val coord = RegionPreset.aliyunCoordinate(region)
                    val ip = inst.str("PublicIpAddress")?.takeIf { it.isNotEmpty() }
                        ?: inst.str("InnerIpAddress").orEmpty()
                    val name = inst.str("InstanceName")?.takeIf { it.isNotEmpty() } ?: instanceId
                    val renewalMillis = ServerDateParser.parse(inst.str("ExpiredTime"))
                    val spec = inst["ResourceSpec"] as? JsonObject
                    val flow = spec?.intVal("Flow") ?: 0

                    val notes = mutableListOf("Aliyun SWAS #$instanceId")
                    inst.str("PlanId")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PLAN, it))
                    }
                    inst.str("Status")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, it))
                    }

                    ServerNode(
                        name = name,
                        provider = CloudProvider.ALIYUN,
                        regionName = coord.regionName,
                        latitude = coord.latitude,
                        longitude = coord.longitude,
                        ipAddress = ip,
                        port = 22,
                        cpuCores = max(1, spec?.intVal("Cpu") ?: 1),
                        memoryGB = max(0.5, spec?.dbl("Memory") ?: 1.0),
                        diskGB = max(20, spec?.intVal("DiskSize") ?: 40),
                        monthlyTrafficGB = if (flow > 0) flow else null,
                        price = 0.0,
                        currency = BillingCurrency.CNY,
                        billingCycle = BillingCycle.MONTHLY,
                        renewalDateMillis = renewalMillis,
                        notes = notes.joinToString(" | "),
                        isSample = false
                    )
                }
            } catch (e: Exception) {
                throw AliyunException.DecodingError(e.message ?: "Invalid SWAS JSON")
            }
        }
    }
}
