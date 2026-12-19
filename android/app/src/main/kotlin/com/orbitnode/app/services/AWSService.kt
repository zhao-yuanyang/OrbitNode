package com.orbitnode.app.services

import com.orbitnode.app.models.AWSBillingLineItem
import com.orbitnode.app.models.AWSBillingSummary
import com.orbitnode.app.models.AWSCredentials
import com.orbitnode.app.models.AWSRegionConfig
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.ServerNotesLocalizer
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import org.xml.sax.Attributes
import org.xml.sax.helpers.DefaultHandler
import java.io.ByteArrayInputStream
import java.net.URL
import java.security.MessageDigest
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Locale
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import javax.xml.parsers.SAXParserFactory
import kotlin.math.abs
import kotlin.math.max

sealed class AWSException(message: String) : Exception(message) {
    class MissingCredentials : AWSException(
        if (L10n.isEnglish) "Please configure AWS IAM AccessKey ID and Secret Access Key first."
        else "请先配置 AWS IAM AccessKey ID 与 Secret Access Key。"
    )

    class Unauthorized(detail: String) : AWSException(
        if (L10n.isEnglish) "AWS auth or permission error: $detail"
        else "AWS 鉴权或权限不足：$detail"
    )

    class HttpError(val statusCode: Int, detail: String) : AWSException(
        if (L10n.isEnglish) "AWS API error (HTTP $statusCode): $detail"
        else "AWS 接口返回错误（HTTP $statusCode）：$detail"
    )

    class DecodingError(detail: String) : AWSException(
        if (L10n.isEnglish) "Failed to parse AWS response: $detail"
        else "解析 AWS 响应失败：$detail"
    )

    class EmptyInstances(regions: List<String>) : AWSException(
        if (L10n.isEnglish) "No running EC2 or Lightsail instances found in regions: ${regions.joinToString(", ")}."
        else "在区域 ${regions.joinToString(", ")} 下未发现运行中的 EC2 或 Lightsail 实例。"
    )
}

interface AWSClient {
    suspend fun fetchCurrentMonthBilling(credentials: AWSCredentials): AWSBillingSummary
    suspend fun fetchInstances(credentials: AWSCredentials, regions: List<String>): List<ServerNode>
}

class AWSService(
    private val transport: HttpTransport = DefaultHttpTransport
) : AWSClient {

    override suspend fun fetchCurrentMonthBilling(credentials: AWSCredentials): AWSBillingSummary {
        validate(credentials)

        val todayUtc = LocalDate.now(ZoneOffset.UTC)
        val startDate = todayUtc.withDayOfMonth(1)
        val tomorrow = todayUtc.plusDays(1)
        val startStr = startDate.format(DateTimeFormatter.ISO_LOCAL_DATE)
        val endStr = tomorrow.format(DateTimeFormatter.ISO_LOCAL_DATE)

        val bodyObj = buildJsonObject {
            put("TimePeriod", buildJsonObject {
                put("Start", startStr)
                put("End", endStr)
            })
            put("Granularity", "MONTHLY")
            put("Metrics", buildJsonArray { add(JsonPrimitive("UnblendedCost")) })
            put("GroupBy", buildJsonArray {
                add(buildJsonObject {
                    put("Type", "DIMENSION")
                    put("Key", "SERVICE")
                })
            })
        }
        val bodyBytes = bodyObj.toString().toByteArray(Charsets.UTF_8)

        val req = signRequest(
            url = "https://ce.us-east-1.amazonaws.com/",
            method = "POST",
            region = "us-east-1",
            service = "ce",
            headers = mapOf(
                "Content-Type" to "application/x-amz-json-1.1",
                "X-Amz-Target" to "AWSInsightsIndexService.GetCostAndUsage"
            ),
            body = bodyBytes,
            credentials = credentials
        )

        val response = transport.execute(req)
        if (response.statusCode !in 200..299) {
            val msg = extractAWSErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
            if (response.statusCode == 401 || response.statusCode == 403) {
                val hint = if (L10n.isEnglish) {
                    " (ensure IAM grants ce:GetCostAndUsage and Cost Explorer is enabled)"
                } else {
                    "（请确认 IAM 已授予 ce:GetCostAndUsage 且已开启 Cost Explorer）"
                }
                throw AWSException.Unauthorized("$msg$hint")
            }
            throw AWSException.HttpError(response.statusCode, msg)
        }

        return parseCostExplorerResponse(response.bodyString, startStr, endStr)
    }

    override suspend fun fetchInstances(credentials: AWSCredentials, regions: List<String>): List<ServerNode> =
        coroutineScope {
            validate(credentials)
            val targetRegions = regions.ifEmpty { AWSRegionConfig().regionList }

            val tasks = targetRegions.flatMap { region ->
                listOf(
                    async {
                        runCatching { fetchLightsailInstances(credentials, region) }
                    },
                    async {
                        runCatching { fetchEC2Instances(credentials, region) }
                    }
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
                throw AWSException.EmptyInstances(targetRegions)
            }

            collected.sortBy { it.name.lowercase(Locale.ROOT) }
            collected
        }

    private suspend fun fetchLightsailInstances(credentials: AWSCredentials, region: String): List<ServerNode> {
        val req = signRequest(
            url = "https://lightsail.$region.amazonaws.com/",
            method = "POST",
            region = region,
            service = "lightsail",
            headers = mapOf(
                "Content-Type" to "application/x-amz-json-1.1",
                "X-Amz-Target" to "Lightsail_20161128.GetInstances"
            ),
            body = "{}".toByteArray(Charsets.UTF_8),
            credentials = credentials
        )
        val response = transport.execute(req)
        if (response.statusCode !in 200..299) {
            val msg = extractAWSErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
            if (response.statusCode == 401 || response.statusCode == 403) throw AWSException.Unauthorized(msg)
            throw AWSException.HttpError(response.statusCode, msg)
        }
        return parseLightsailResponse(response.bodyString, region)
    }

    private suspend fun fetchEC2Instances(credentials: AWSCredentials, region: String): List<ServerNode> {
        val body = "Action=DescribeInstances&Version=2016-11-15".toByteArray(Charsets.UTF_8)
        val req = signRequest(
            url = "https://ec2.$region.amazonaws.com/",
            method = "POST",
            region = region,
            service = "ec2",
            headers = mapOf("Content-Type" to "application/x-www-form-urlencoded; charset=utf-8"),
            body = body,
            credentials = credentials
        )
        val response = transport.execute(req)
        if (response.statusCode !in 200..299) {
            val msg = extractAWSErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
            if (response.statusCode == 401 || response.statusCode == 403) throw AWSException.Unauthorized(msg)
            throw AWSException.HttpError(response.statusCode, msg)
        }
        return parseEC2DescribeInstancesXML(response.body, region)
    }

    private fun validate(credentials: AWSCredentials) {
        if (credentials.accessKeyId.trim().isEmpty() || credentials.secretAccessKey.trim().isEmpty()) {
            throw AWSException.MissingCredentials()
        }
    }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }
        private val amzFormatter = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'", Locale.US)
            .withZone(ZoneOffset.UTC)

        fun signRequest(
            url: String,
            method: String,
            region: String,
            service: String,
            headers: Map<String, String>,
            body: ByteArray,
            credentials: AWSCredentials,
            instant: Instant = Instant.now()
        ): HttpRequestSpec {
            val parsedUrl = URL(url)
            val amzDate = amzFormatter.format(instant)
            val dateStamp = amzDate.substring(0, 8)
            val host = parsedUrl.host
            val payloadHash = sha256Hex(body)

            val lowerHeaders = mutableMapOf(
                "host" to host,
                "x-amz-date" to amzDate
            )
            for ((k, v) in headers) {
                lowerHeaders[k.lowercase(Locale.ROOT)] = v.trim()
            }

            val sortedKeys = lowerHeaders.keys.sorted()
            val canonicalHeaders = sortedKeys.joinToString("") { "$it:${lowerHeaders[it]}\n" }
            val signedHeaders = sortedKeys.joinToString(";")

            val canonicalUri = parsedUrl.path.ifEmpty { "/" }
            val canonicalQuery = parsedUrl.query.orEmpty()

            val canonicalRequest = listOf(
                method.uppercase(Locale.ROOT),
                canonicalUri,
                canonicalQuery,
                canonicalHeaders,
                signedHeaders,
                payloadHash
            ).joinToString("\n")

            val credentialScope = "$dateStamp/$region/$service/aws4_request"
            val stringToSign = listOf(
                "AWS4-HMAC-SHA256",
                amzDate,
                credentialScope,
                sha256Hex(canonicalRequest.toByteArray(Charsets.UTF_8))
            ).joinToString("\n")

            val kDate = hmacSha256("AWS4${credentials.secretAccessKey}".toByteArray(Charsets.UTF_8), dateStamp.toByteArray(Charsets.UTF_8))
            val kRegion = hmacSha256(kDate, region.toByteArray(Charsets.UTF_8))
            val kService = hmacSha256(kRegion, service.toByteArray(Charsets.UTF_8))
            val kSigning = hmacSha256(kService, "aws4_request".toByteArray(Charsets.UTF_8))
            val signature = hmacSha256(kSigning, stringToSign.toByteArray(Charsets.UTF_8)).toHexString()

            val authorization =
                "AWS4-HMAC-SHA256 Credential=${credentials.accessKeyId}/$credentialScope, SignedHeaders=$signedHeaders, Signature=$signature"

            val finalHeaders = LinkedHashMap<String, String>()
            finalHeaders["Host"] = host
            finalHeaders["X-Amz-Date"] = amzDate
            finalHeaders["Authorization"] = authorization
            for ((k, v) in headers) {
                finalHeaders[k] = v
            }

            return HttpRequestSpec(
                url = url,
                method = method.uppercase(Locale.ROOT),
                headers = finalHeaders,
                body = body,
                timeoutMs = 20_000
            )
        }

        private fun sha256Hex(data: ByteArray): String =
            MessageDigest.getInstance("SHA-256").digest(data).toHexString()

        private fun hmacSha256(key: ByteArray, data: ByteArray): ByteArray {
            val mac = Mac.getInstance("HmacSHA256")
            mac.init(SecretKeySpec(key, "HmacSHA256"))
            return mac.doFinal(data)
        }

        private fun ByteArray.toHexString(): String = joinToString("") { "%02x".format(it) }

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull
        private fun JsonObject.dbl(key: String): Double? =
            (this[key] as? JsonPrimitive)?.doubleOrNull ?: str(key)?.toDoubleOrNull()
        private fun JsonObject.intVal(key: String): Int? =
            (this[key] as? JsonPrimitive)?.intOrNull ?: str(key)?.toIntOrNull()

        fun parseCostExplorerResponse(
            raw: String,
            periodStart: String,
            periodEnd: String,
            referenceMillis: Long = System.currentTimeMillis()
        ): AWSBillingSummary {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val resultsByTime = (root["ResultsByTime"] as? JsonArray).orEmpty()
                val items = mutableListOf<AWSBillingLineItem>()
                var total = 0.0
                var currency = "USD"

                for (resElem in resultsByTime) {
                    val groups = ((resElem as? JsonObject)?.get("Groups") as? JsonArray).orEmpty()
                    groups.forEachIndexed { idx, groupElem ->
                        val group = groupElem as? JsonObject ?: return@forEachIndexed
                        val keys = (group["Keys"] as? JsonArray).orEmpty()
                        val serviceName = (keys.firstOrNull() as? JsonPrimitive)?.contentOrNull ?: "Other"
                        val metrics = group["Metrics"] as? JsonObject
                        val unblended = metrics?.get("UnblendedCost") as? JsonObject
                        val amount = unblended?.dbl("Amount") ?: 0.0
                        val unit = unblended?.str("Unit") ?: "USD"
                        currency = unit
                        total += amount
                        if (abs(amount) >= 0.0001) {
                            items.add(
                                AWSBillingLineItem(
                                    id = "$serviceName-$idx",
                                    serviceName = serviceName,
                                    amount = amount,
                                    currency = unit
                                )
                            )
                        }
                    }
                }

                items.sortByDescending { it.amount }
                AWSBillingSummary(
                    periodStart = periodStart,
                    periodEnd = periodEnd,
                    totalCost = total,
                    currency = currency,
                    items = items,
                    fetchedAtMillis = referenceMillis
                )
            } catch (e: Exception) {
                throw AWSException.DecodingError(e.message ?: "Invalid Cost Explorer JSON")
            }
        }

        fun parseLightsailResponse(raw: String, defaultRegion: String): List<ServerNode> {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val instances = (root["instances"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                instances.map { item ->
                    val name = item.str("name") ?: "Lightsail"
                    val location = item["location"] as? JsonObject
                    val region = location?.str("regionName") ?: defaultRegion
                    val coord = RegionPreset.awsCoordinate(region)

                    val hardware = item["hardware"] as? JsonObject
                    val totalDisk = (hardware?.get("disks") as? JsonArray).orEmpty()
                        .mapNotNull { (it as? JsonObject)?.intVal("sizeInGb") }
                        .sum()

                    val networking = item["networking"] as? JsonObject
                    val monthlyTransfer = networking?.get("monthlyTransfer") as? JsonObject
                    val transfer = monthlyTransfer?.intVal("gbPerMonthAllocated") ?: 0

                    val publicIp = item.str("publicIpAddress")?.takeIf { it.isNotEmpty() }
                    val ip = publicIp ?: item.str("privateIpAddress").orEmpty()

                    val bundleId = item.str("bundleId").orEmpty()
                    val notes = mutableListOf("AWS Lightsail #$region/$name")
                    item.str("blueprintName")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.IMAGE, it))
                    }
                    if (bundleId.isNotEmpty()) {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PLAN, bundleId))
                    }
                    (item["state"] as? JsonObject)?.str("name")?.takeIf { it.isNotEmpty() }?.let {
                        notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, it))
                    }

                    val estimatedPrice = estimateLightsailMonthlyPrice(bundleId)
                    ServerNode(
                        name = name,
                        provider = CloudProvider.AWS,
                        regionName = coord.regionName,
                        latitude = coord.latitude,
                        longitude = coord.longitude,
                        ipAddress = ip,
                        port = 22,
                        cpuCores = max(1, hardware?.intVal("cpuCount") ?: 1),
                        memoryGB = max(0.25, hardware?.dbl("ramSizeInGb") ?: 1.0),
                        diskGB = max(10, totalDisk),
                        monthlyTrafficGB = if (transfer > 0) transfer else null,
                        price = estimatedPrice,
                        currency = BillingCurrency.USD,
                        billingCycle = if (estimatedPrice > 0) BillingCycle.MONTHLY else BillingCycle.PAY_AS_YOU_GO,
                        renewalDateMillis = null,
                        notes = notes.joinToString(" | "),
                        isSample = false
                    )
                }
            } catch (e: Exception) {
                throw AWSException.DecodingError(e.message ?: "Invalid Lightsail JSON")
            }
        }

        private data class RawEC2Instance(
            var instanceId: String = "",
            var instanceType: String = "",
            var state: String = "",
            var publicIP: String = "",
            var privateIP: String = "",
            var availabilityZone: String = "",
            var nameTag: String = ""
        )

        fun parseEC2DescribeInstancesXML(data: ByteArray, region: String): List<ServerNode> {
            val rawInstances = mutableListOf<RawEC2Instance>()
            val factory = SAXParserFactory.newInstance()
            val parser = factory.newSAXParser()
            val handler = object : DefaultHandler() {
                private val path = ArrayDeque<String>()
                private var current: RawEC2Instance? = null
                private val textBuffer = StringBuilder()
                private var tagKey = ""
                private var tagValue = ""

                private fun suffix(n: Int): List<String> =
                    if (path.size >= n) path.toList().takeLast(n) else path.toList()

                override fun startElement(uri: String?, localName: String?, qName: String, attributes: Attributes?) {
                    val elem = qName.substringAfterLast(':')
                    path.addLast(elem)
                    textBuffer.setLength(0)
                    val s2 = suffix(2)
                    if (s2 == listOf("instancesSet", "item")) {
                        current = RawEC2Instance()
                    } else if (s2 == listOf("tagSet", "item")) {
                        tagKey = ""
                        tagValue = ""
                    }
                }

                override fun characters(ch: CharArray, start: Int, length: Int) {
                    textBuffer.append(ch, start, length)
                }

                override fun endElement(uri: String?, localName: String?, qName: String) {
                    val value = textBuffer.toString().trim()
                    val inst = current
                    if (inst != null) {
                        val s2 = suffix(2)
                        val s3 = suffix(3)
                        when {
                            s3 == listOf("instancesSet", "item", "instanceId") -> inst.instanceId = value
                            s3 == listOf("instancesSet", "item", "instanceType") -> inst.instanceType = value
                            s3 == listOf("instancesSet", "item", "ipAddress") -> inst.publicIP = value
                            s3 == listOf("instancesSet", "item", "privateIpAddress") -> inst.privateIP = value
                            s3 == listOf("item", "instanceState", "name") -> inst.state = value
                            s3 == listOf("item", "placement", "availabilityZone") -> inst.availabilityZone = value
                            s3 == listOf("tagSet", "item", "key") -> tagKey = value
                            s3 == listOf("tagSet", "item", "value") -> tagValue = value
                            s2 == listOf("tagSet", "item") -> {
                                if (tagKey == "Name") inst.nameTag = tagValue
                            }
                            s2 == listOf("instancesSet", "item") -> {
                                if (inst.instanceId.isNotEmpty()) rawInstances.add(inst)
                                current = null
                            }
                        }
                    }
                    if (path.isNotEmpty()) path.removeLast()
                    textBuffer.setLength(0)
                }
            }
            runCatching { parser.parse(ByteArrayInputStream(data), handler) }

            val coord = RegionPreset.awsCoordinate(region)
            return rawInstances.mapNotNull { raw ->
                if (raw.state.equals("terminated", ignoreCase = true)) return@mapNotNull null
                val ip = raw.publicIP.ifEmpty { raw.privateIP }
                val name = raw.nameTag.ifEmpty { raw.instanceId }
                val (vcpus, memoryGB) = estimateEC2Specs(raw.instanceType)

                val notes = mutableListOf("AWS EC2 #${raw.instanceId}")
                if (raw.availabilityZone.isNotEmpty()) {
                    notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.ZONE, raw.availabilityZone))
                }
                if (raw.instanceType.isNotEmpty()) {
                    notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.MACHINE, raw.instanceType))
                }
                if (raw.state.isNotEmpty()) {
                    notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, raw.state))
                }
                if (raw.publicIP.isEmpty() && raw.privateIP.isNotEmpty()) {
                    notes.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PRIVATE_IP_ONLY, raw.privateIP))
                }

                ServerNode(
                    name = name,
                    provider = CloudProvider.AWS,
                    regionName = coord.regionName,
                    latitude = coord.latitude,
                    longitude = coord.longitude,
                    ipAddress = ip,
                    port = 22,
                    cpuCores = vcpus,
                    memoryGB = memoryGB,
                    diskGB = 20,
                    monthlyTrafficGB = null,
                    price = 0.0,
                    currency = BillingCurrency.USD,
                    billingCycle = BillingCycle.PAY_AS_YOU_GO,
                    renewalDateMillis = null,
                    notes = notes.joinToString(" | "),
                    isSample = false
                )
            }
        }

        private fun estimateLightsailMonthlyPrice(bundleId: String): Double {
            val lower = bundleId.lowercase(Locale.ROOT)
            return when {
                lower.startsWith("nano_") -> 5.0
                lower.startsWith("micro_") -> 7.0
                lower.startsWith("small_") -> 12.0
                lower.startsWith("medium_") -> 24.0
                lower.startsWith("large_") -> 44.0
                lower.startsWith("xlarge_") -> 84.0
                lower.startsWith("2xlarge_") -> 164.0
                else -> 0.0
            }
        }

        fun estimateEC2Specs(instanceType: String): Pair<Int, Double> {
            val parts = instanceType.lowercase(Locale.ROOT).split(".")
            if (parts.size != 2) return 2 to 2.0
            val family = parts[0]
            val size = parts[1]
            val isT = family.startsWith("t")
            val isC = family.startsWith("c")
            val isR = family.startsWith("r")
            return when (size) {
                "nano" -> (if (isT) 2 else 1) to 0.5
                "micro" -> (if (isT) 2 else 1) to 1.0
                "small" -> (if (isT) 2 else 1) to 2.0
                "medium" -> 2 to 4.0
                "large" -> 2 to (if (isC) 4.0 else if (isR) 16.0 else 8.0)
                "xlarge" -> 4 to (if (isC) 8.0 else if (isR) 32.0 else 16.0)
                "2xlarge" -> 8 to (if (isC) 16.0 else if (isR) 64.0 else 32.0)
                "4xlarge" -> 16 to (if (isC) 32.0 else if (isR) 128.0 else 64.0)
                else -> 2 to 4.0
            }
        }

        private fun extractAWSErrorMessage(raw: String): String? {
            runCatching {
                val obj = json.parseToJsonElement(raw).jsonObject
                return obj.str("message") ?: obj.str("Message") ?: obj.str("__type")
            }
            val start = raw.indexOf("<Message>")
            val end = raw.indexOf("</Message>")
            if (start >= 0 && end > start + 9) {
                return raw.substring(start + 9, end)
            }
            return null
        }
    }
}
