package com.orbitnode.app.services

import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.DigitalOceanBillingHistoryItem
import com.orbitnode.app.models.DigitalOceanBillingSummary
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerDateParser
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.ServerNotesLocalizer
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject
import kotlin.math.max
import kotlin.math.roundToInt

sealed class DigitalOceanException(message: String) : Exception(message) {
    class MissingToken : DigitalOceanException(
        if (L10n.isEnglish) "Please configure your DigitalOcean API Token first."
        else "请先配置 DigitalOcean API Token。"
    )

    class Unauthorized(scopeHint: String) : DigitalOceanException(
        if (L10n.isEnglish) {
            "DigitalOcean auth failed (401/403): verify your token and ensure $scopeHint scope is enabled."
        } else {
            "DigitalOcean 鉴权失败（401/403）：请检查 Token 是否有效，并确认已勾选 $scopeHint 权限。"
        }
    )

    class HttpError(val statusCode: Int, detail: String) : DigitalOceanException(
        if (L10n.isEnglish) "DigitalOcean API error (HTTP $statusCode): $detail"
        else "DigitalOcean 接口返回错误（HTTP $statusCode）：$detail"
    )

    class DecodingError(detail: String) : DigitalOceanException(
        if (L10n.isEnglish) "Failed to parse DigitalOcean response: $detail"
        else "解析 DigitalOcean 响应数据失败：$detail"
    )

    class EmptyDroplets : DigitalOceanException(
        if (L10n.isEnglish) "No Droplets found in this DigitalOcean account."
        else "当前 DigitalOcean 账号下未找到任何 Droplet 实例。"
    )
}

interface DigitalOceanClient {
    suspend fun fetchBillingSummary(token: String): DigitalOceanBillingSummary
    suspend fun fetchDroplets(token: String): List<ServerNode>
}

class DigitalOceanService(
    private val transport: HttpTransport = DefaultHttpTransport
) : DigitalOceanClient {

    override suspend fun fetchBillingSummary(token: String): DigitalOceanBillingSummary = coroutineScope {
        val trimmed = token.trim()
        if (trimmed.isEmpty()) throw DigitalOceanException.MissingToken()

        val balanceDeferred = async {
            performGet("https://api.digitalocean.com/v2/customers/my/balance", trimmed, "billing:read")
        }
        val historyDeferred = async {
            runCatching {
                performGet("https://api.digitalocean.com/v2/customers/my/billing_history?per_page=10", trimmed, "billing:read")
            }.getOrNull()
        }

        val balance = parseBalanceResponse(balanceDeferred.await())
        val history = historyDeferred.await()?.let { runCatching { parseBillingHistoryResponse(it) }.getOrNull() }.orEmpty()

        DigitalOceanBillingSummary(
            monthToDateUsage = balance.monthToDateUsage,
            monthToDateBalance = balance.monthToDateBalance,
            accountBalance = balance.accountBalance,
            generatedAtMillis = balance.generatedAtMillis,
            recentHistory = history,
            fetchedAtMillis = System.currentTimeMillis()
        )
    }

    override suspend fun fetchDroplets(token: String): List<ServerNode> {
        val trimmed = token.trim()
        if (trimmed.isEmpty()) throw DigitalOceanException.MissingToken()

        val allNodes = mutableListOf<ServerNode>()
        var nextUrl: String? = "https://api.digitalocean.com/v2/droplets?per_page=200"
        var pageCount = 0

        while (nextUrl != null && pageCount < 10) {
            pageCount += 1
            val raw = performGet(nextUrl, trimmed, "droplet:read")
            val page = parseDropletsPage(raw)
            allNodes.addAll(page.nodes)
            nextUrl = page.nextUrl
        }

        if (allNodes.isEmpty()) throw DigitalOceanException.EmptyDroplets()
        return allNodes
    }

    private suspend fun performGet(url: String, token: String, scopeHint: String): String {
        val response = transport.execute(
            HttpRequestSpec(
                url = url,
                method = "GET",
                headers = mapOf(
                    "Authorization" to "Bearer $token",
                    "Accept" to "application/json"
                ),
                timeoutMs = 15_000
            )
        )
        return when (response.statusCode) {
            in 200..299 -> response.bodyString
            401, 403 -> throw DigitalOceanException.Unauthorized(scopeHint)
            else -> {
                val msg = extractAPIErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
                throw DigitalOceanException.HttpError(response.statusCode, msg)
            }
        }
    }

    data class ParsedBalance(
        val monthToDateUsage: Double,
        val monthToDateBalance: Double,
        val accountBalance: Double,
        val generatedAtMillis: Long?
    )

    data class ParsedDropletsPage(
        val nodes: List<ServerNode>,
        val nextUrl: String?
    )

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull
        private fun JsonObject.flexDouble(key: String): Double {
            val p = this[key] as? JsonPrimitive ?: return 0.0
            return p.doubleOrNull ?: p.contentOrNull?.toDoubleOrNull() ?: 0.0
        }
        private fun JsonObject.intVal(key: String): Int? =
            (this[key] as? JsonPrimitive)?.intOrNull ?: str(key)?.toIntOrNull()

        fun parseBalanceResponse(raw: String): ParsedBalance {
            return try {
                val obj = json.parseToJsonElement(raw).jsonObject
                ParsedBalance(
                    monthToDateUsage = obj.flexDouble("month_to_date_usage"),
                    monthToDateBalance = obj.flexDouble("month_to_date_balance"),
                    accountBalance = obj.flexDouble("account_balance"),
                    generatedAtMillis = ServerDateParser.parse(obj.str("generated_at"))
                )
            } catch (e: Exception) {
                throw DigitalOceanException.DecodingError(e.message ?: "Invalid balance JSON")
            }
        }

        fun parseBillingHistoryResponse(raw: String): List<DigitalOceanBillingHistoryItem> {
            return try {
                val obj = json.parseToJsonElement(raw).jsonObject
                val list = obj["billing_history"] as? JsonArray ?: return emptyList()
                list.mapIndexedNotNull { idx, elem ->
                    val entry = elem as? JsonObject ?: return@mapIndexedNotNull null
                    val id = entry.str("invoice_uuid") ?: entry.str("invoice_id")
                        ?: "${entry.str("date").orEmpty()}-$idx"
                    DigitalOceanBillingHistoryItem(
                        id = id,
                        description = entry.str("description") ?: entry.str("type")
                            ?: if (L10n.isEnglish) "Billing Entry" else "账单记录",
                        amount = entry.flexDouble("amount"),
                        dateMillis = ServerDateParser.parse(entry.str("date")),
                        type = entry.str("type") ?: "Entry"
                    )
                }
            } catch (e: Exception) {
                throw DigitalOceanException.DecodingError(e.message ?: "Invalid billing history JSON")
            }
        }

        fun parseDropletsPage(raw: String): ParsedDropletsPage {
            return try {
                val obj = json.parseToJsonElement(raw).jsonObject
                val droplets = obj["droplets"] as? JsonArray ?: JsonArray(emptyList())
                val nodes = droplets.mapNotNull { elem ->
                    val d = elem as? JsonObject ?: return@mapNotNull null
                    val id = d.intVal("id") ?: return@mapNotNull null
                    val name = d.str("name") ?: "Droplet-$id"
                    val regionObj = d["region"] as? JsonObject
                    val coord = RegionPreset.digitalOceanCoordinate(
                        slug = regionObj?.str("slug").orEmpty(),
                        fallbackName = regionObj?.str("name")
                    )

                    val networks = d["networks"] as? JsonObject
                    val v4List = (networks?.get("v4") as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                    val v6List = (networks?.get("v6") as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                    val ip = v4List.firstOrNull { it.str("type") == "public" }?.str("ip_address")
                        ?: v6List.firstOrNull { it.str("type") == "public" }?.str("ip_address")
                        ?: v4List.firstOrNull()?.str("ip_address")
                        ?: ""

                    val memoryMB = d.intVal("memory") ?: 1024
                    val memoryGB = max(0.25, memoryMB / 1024.0)
                    val sizeObj = d["size"] as? JsonObject
                    val transferTB = sizeObj?.flexDouble("transfer") ?: 0.0
                    val transferGB = if (transferTB > 0) (transferTB * 1000.0).roundToInt() else null
                    val priceMonthly = sizeObj?.flexDouble("price_monthly") ?: 0.0

                    val noteParts = mutableListOf("DO Droplet #$id")
                    (d["image"] as? JsonObject)?.let { img ->
                        val os = listOfNotNull(img.str("distribution"), img.str("name"))
                            .filter { it.isNotBlank() }.joinToString(" ")
                        if (os.isNotEmpty()) noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.OS, os))
                    }
                    d.str("size_slug")?.takeIf { it.isNotEmpty() }?.let {
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.SPEC, it))
                    }
                    d.str("status")?.takeIf { it.isNotEmpty() }?.let {
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, it))
                    }
                    val tags = (d["tags"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
                    if (tags.isNotEmpty()) {
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.TAGS, tags.joinToString(", ")))
                    }

                    ServerNode(
                        name = name,
                        provider = CloudProvider.DIGITAL_OCEAN,
                        regionName = coord.regionName,
                        latitude = coord.latitude,
                        longitude = coord.longitude,
                        ipAddress = ip,
                        port = 22,
                        cpuCores = max(1, d.intVal("vcpus") ?: 1),
                        memoryGB = memoryGB,
                        diskGB = max(1, d.intVal("disk") ?: 25),
                        monthlyTrafficGB = transferGB,
                        price = priceMonthly,
                        currency = BillingCurrency.USD,
                        billingCycle = BillingCycle.MONTHLY,
                        renewalDateMillis = null,
                        notes = noteParts.joinToString(" | "),
                        isSample = false
                    )
                }

                val links = obj["links"] as? JsonObject
                val pages = links?.get("pages") as? JsonObject
                val nextUrl = pages?.str("next")?.takeIf { it.isNotBlank() }
                ParsedDropletsPage(nodes, nextUrl)
            } catch (e: Exception) {
                throw DigitalOceanException.DecodingError(e.message ?: "Invalid droplets JSON")
            }
        }

        private fun extractAPIErrorMessage(raw: String): String? = runCatching {
            json.parseToJsonElement(raw).jsonObject.str("message")
        }.getOrNull()
    }
}
