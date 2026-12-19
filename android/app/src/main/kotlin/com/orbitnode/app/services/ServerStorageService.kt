package com.orbitnode.app.services

import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.ServerDateParser
import com.orbitnode.app.models.ServerNode
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID

sealed class StorageException(message: String) : Exception(message) {
    class EmptyInput : StorageException(L10n.tr("storage.err.empty"))
    class InvalidJsonFormat(detail: String) : StorageException(L10n.tr("storage.err.invalid_json", detail))
    class InvalidServerNode(index: Int, reason: String) :
        StorageException(L10n.tr("storage.err.invalid_node", index + 1, reason))
    class EncodingFailed : StorageException(L10n.tr("storage.err.encoding"))
}

class ServerStorageService(
    private val file: File,
    private val keyValueStore: KeyValueStore,
    private val seededKey: String = "com.orbitnode.hasSeededSampleServers"
) {
    private val prettyJson = Json {
        prettyPrint = true
        encodeDefaults = true
        ignoreUnknownKeys = true
        explicitNulls = false
    }

    fun loadInitialServers(): List<ServerNode> {
        if (file.exists()) {
            return try {
                val raw = file.readText(Charsets.UTF_8)
                parseFlexibleArray(raw)
            } catch (_: Exception) {
                if (!keyValueStore.getBoolean(seededKey)) {
                    seedDefaultSampleServers()
                } else {
                    emptyList()
                }
            }
        }
        if (!keyValueStore.getBoolean(seededKey)) {
            return seedDefaultSampleServers()
        }
        return emptyList()
    }

    fun seedDefaultSampleServers(): List<ServerNode> {
        val samples = SampleServers.makeDefault()
        keyValueStore.putBoolean(seededKey, true)
        runCatching { saveServers(samples) }
        return samples
    }

    fun saveServers(servers: List<ServerNode>) {
        val parent = file.parentFile
        if (parent != null && !parent.exists()) {
            parent.mkdirs()
        }
        val text = exportJSON(servers)
        val tempFile = File(parent ?: file.absoluteFile.parentFile, "${file.name}.tmp")
        tempFile.writeText(text, Charsets.UTF_8)
        if (!tempFile.renameTo(file)) {
            file.writeText(text, Charsets.UTF_8)
            tempFile.delete()
        }
    }

    fun exportJSON(servers: List<ServerNode>): String {
        return try {
            prettyJson.encodeToString(servers)
        } catch (_: Exception) {
            throw StorageException.EncodingFailed()
        }
    }

    fun parseImportJSON(rawText: String): List<ServerNode> {
        val cleaned = stripMarkdownCodeFences(rawText)
        if (cleaned.isEmpty()) {
            throw StorageException.EmptyInput()
        }

        val parsedNodes = try {
            parseFlexibleArray(cleaned)
        } catch (e: StorageException) {
            throw e
        } catch (e: Exception) {
            throw StorageException.InvalidJsonFormat(e.message ?: "Malformed JSON")
        }

        if (parsedNodes.isEmpty()) {
            throw StorageException.InvalidJsonFormat(L10n.tr("storage.err.empty_nodes"))
        }

        parsedNodes.forEachIndexed { index, node ->
            if (node.name.trim().isEmpty()) {
                throw StorageException.InvalidServerNode(index, L10n.tr("storage.err.name_empty"))
            }
            if (node.ipAddress.trim().isEmpty()) {
                throw StorageException.InvalidServerNode(index, L10n.tr("storage.err.ip_empty"))
            }
            if (node.port !in 1..65535) {
                throw StorageException.InvalidServerNode(index, L10n.tr("storage.err.port_range"))
            }
            if (node.latitude !in -90.0..90.0 || node.longitude !in -180.0..180.0) {
                throw StorageException.InvalidServerNode(index, L10n.tr("storage.err.coords_range"))
            }
        }

        return parsedNodes
    }

    private fun parseFlexibleArray(jsonText: String): List<ServerNode> {
        val element = prettyJson.parseToJsonElement(jsonText)
        val objects: List<JsonObject> = when (element) {
            is JsonArray -> element.map { it.jsonObject }
            is JsonObject -> {
                val wrapped = element["servers"]
                if (wrapped is JsonArray) {
                    wrapped.map { it.jsonObject }
                } else {
                    listOf(element)
                }
            }
            else -> throw StorageException.InvalidJsonFormat("Expected JSON array or object")
        }
        return objects.map { decodeServerObject(it) }
    }

    private fun decodeServerObject(obj: JsonObject): ServerNode {
        fun str(key: String): String? = (obj[key] as? JsonPrimitive)?.contentOrNull
        fun numDouble(key: String): Double? = (obj[key] as? JsonPrimitive)?.doubleOrNull
            ?: str(key)?.toDoubleOrNull()
        fun numInt(key: String): Int? = (obj[key] as? JsonPrimitive)?.intOrNull
            ?: str(key)?.toIntOrNull()
        fun bool(key: String): Boolean? = (obj[key] as? JsonPrimitive)?.booleanOrNull

        val name = str("name") ?: throw StorageException.InvalidJsonFormat("Missing required field \"name\"")
        val latitude = numDouble("latitude")
            ?: throw StorageException.InvalidJsonFormat("Missing required field \"latitude\"")
        val longitude = numDouble("longitude")
            ?: throw StorageException.InvalidJsonFormat("Missing required field \"longitude\"")
        val ipAddress = str("ipAddress")
            ?: throw StorageException.InvalidJsonFormat("Missing required field \"ipAddress\"")

        val rawId = str("id")?.takeIf { it.isNotBlank() } ?: UUID.randomUUID().toString()
        val provider = str("provider")?.let { CloudProvider.parseFlexible(it) } ?: CloudProvider.OTHER
        val regionName = str("regionName")?.takeIf { it.isNotBlank() } ?: L10n.tr("editor.custom_location")
        val port = numInt("port") ?: 22
        val cpuCores = maxOf(1, numInt("cpuCores") ?: 1)
        val memoryGB = maxOf(0.25, numDouble("memoryGB") ?: 1.0)
        val diskGB = maxOf(1, numInt("diskGB") ?: 20)
        val monthlyTrafficGB = numInt("monthlyTrafficGB")
        val price = maxOf(0.0, numDouble("price") ?: 0.0)
        val currency = str("currency")?.let { BillingCurrency.parseFlexible(it) } ?: BillingCurrency.USD
        val billingCycle = str("billingCycle")?.let { BillingCycle.parseFlexible(it) } ?: BillingCycle.MONTHLY

        val renewalElem: JsonElement? = obj["renewalDate"]
        val renewalDateMillis = when (renewalElem) {
            is JsonPrimitive -> {
                val content = renewalElem.contentOrNull
                if (content.isNullOrBlank()) null else ServerDateParser.parse(content)
            }
            else -> null
        }

        val notes = str("notes") ?: ""
        val isSample = bool("isSample") ?: false

        return ServerNode(
            id = rawId,
            name = name,
            provider = provider,
            regionName = regionName,
            latitude = latitude,
            longitude = longitude,
            ipAddress = ipAddress,
            port = port,
            cpuCores = cpuCores,
            memoryGB = memoryGB,
            diskGB = diskGB,
            monthlyTrafficGB = monthlyTrafficGB,
            price = price,
            currency = currency,
            billingCycle = billingCycle,
            renewalDateMillis = renewalDateMillis,
            notes = notes,
            isSample = isSample
        )
    }

    private fun stripMarkdownCodeFences(input: String): String {
        var text = input.trim()
        if (text.startsWith("```")) {
            val lines = text.lines().drop(1).toMutableList()
            if (lines.isNotEmpty() && lines.last().trim().startsWith("```")) {
                lines.removeAt(lines.lastIndex)
            }
            text = lines.joinToString("\n").trim()
        }
        return text
    }
}

object SampleServers {
    fun makeDefault(
        referenceMillis: Long = System.currentTimeMillis(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): List<ServerNode> {
        val baseDate = Instant.ofEpochMilli(referenceMillis).atZone(zoneId)
        fun daysFromNow(offset: Long): Long =
            baseDate.plus(offset, ChronoUnit.DAYS).toInstant().toEpochMilli()

        val isEN = L10n.isEnglish
        return listOf(
            ServerNode(
                name = "Oregon Edge",
                provider = CloudProvider.GCP,
                regionName = if (isEN) "GCP us-west1 Oregon" else "GCP us-west1 俄勒冈",
                latitude = 45.5946,
                longitude = -121.1787,
                ipAddress = "8.8.8.8",
                port = 443,
                cpuCores = 2,
                memoryGB = 1.0,
                diskGB = 30,
                monthlyTrafficGB = 200,
                price = 0.0,
                currency = BillingCurrency.USD,
                billingCycle = BillingCycle.FREE_TIER,
                renewalDateMillis = null,
                notes = if (isEN) {
                    "Sample node (North America): GCP Always Free e2-micro running a lightweight personal blog and monitoring probe."
                } else {
                    "示例节点（北美洲）：GCP Always Free e2-micro，部署轻量级个人博客与监控探针。"
                },
                isSample = true
            ),
            ServerNode(
                name = "Hong Kong Gateway",
                provider = CloudProvider.ALIYUN,
                regionName = if (isEN) "Alibaba Cloud Hong Kong" else "阿里云 中国香港",
                latitude = 22.3193,
                longitude = 114.1694,
                ipAddress = "1.1.1.1",
                port = 443,
                cpuCores = 2,
                memoryGB = 2.0,
                diskGB = 40,
                monthlyTrafficGB = 1000,
                price = 24.0,
                currency = BillingCurrency.CNY,
                billingCycle = BillingCycle.MONTHLY,
                renewalDateMillis = daysFromNow(5),
                notes = if (isEN) {
                    "Sample node (Asia): Simple Application Server running Docker Compose, Nginx reverse proxy, and personal API gateway."
                } else {
                    "示例节点（亚洲）：轻量应用服务器，运行 Docker Compose、Nginx 反向代理与个人 API 网关。"
                },
                isSample = true
            ),
            ServerNode(
                name = "Frankfurt Core",
                provider = CloudProvider.AWS,
                regionName = if (isEN) "AWS eu-central-1 Frankfurt" else "AWS eu-central-1 法兰克福",
                latitude = 50.1109,
                longitude = 8.6821,
                ipAddress = "9.9.9.9",
                port = 443,
                cpuCores = 2,
                memoryGB = 4.0,
                diskGB = 80,
                monthlyTrafficGB = 2000,
                price = 12.0,
                currency = BillingCurrency.USD,
                billingCycle = BillingCycle.MONTHLY,
                renewalDateMillis = daysFromNow(22),
                notes = if (isEN) {
                    "Sample node (Europe): AWS Lightsail instance for EU automation jobs and PostgreSQL backups."
                } else {
                    "示例节点（欧洲）：AWS Lightsail 实例，用于欧洲区自动化爬虫与 PostgreSQL 备份。"
                },
                isSample = true
            ),
            ServerNode(
                name = "Sydney Lab",
                provider = CloudProvider.VULTR,
                regionName = if (isEN) "Sydney" else "悉尼",
                latitude = -33.8688,
                longitude = 151.2093,
                ipAddress = "198.51.100.42",
                port = 22,
                cpuCores = 1,
                memoryGB = 2.0,
                diskGB = 55,
                monthlyTrafficGB = 2000,
                price = 60.0,
                currency = BillingCurrency.USD,
                billingCycle = BillingCycle.YEARLY,
                renewalDateMillis = daysFromNow(140),
                notes = if (isEN) {
                    "Sample node (Oceania): Uses an RFC 5737 documentation IP to demonstrate timeout/offline probe states."
                } else {
                    "示例节点（大洋洲）：使用 RFC 5737 保留地址用于演示测速超时/离线状态。"
                },
                isSample = true
            )
        )
    }
}
