package com.orbitnode.app.services

import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerDateParser
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.ServerNotesLocalizer
import com.orbitnode.app.models.VultrBillingHistoryItem
import com.orbitnode.app.models.VultrBillingSummary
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
import java.net.URLEncoder
import kotlin.math.max

sealed class VultrException(message: String) : Exception(message) {
    class MissingAPIKey : VultrException(
        if (L10n.isEnglish) "Please configure your Vultr API Key first."
        else "请先配置 Vultr API Key。"
    )

    class Unauthorized : VultrException(
        if (L10n.isEnglish) {
            "Vultr auth failed (401/403): verify your API Key and check Vultr Access Control (IP allowlist)."
        } else {
            "Vultr 鉴权失败（401/403）：请检查 API Key 是否有效，并确认 Vultr Access Control（IP 白名单）允许当前网络访问。"
        }
    )

    class HttpError(val statusCode: Int, detail: String) : VultrException(
        if (L10n.isEnglish) "Vultr API error (HTTP $statusCode): $detail"
        else "Vultr 接口返回错误（HTTP $statusCode）：$detail"
    )

    class DecodingError(detail: String) : VultrException(
        if (L10n.isEnglish) "Failed to parse Vultr response: $detail"
        else "解析 Vultr 响应数据失败：$detail"
    )

    class EmptyInstances : VultrException(
        if (L10n.isEnglish) "No server instances found in this Vultr account."
        else "当前 Vultr 账号下未找到任何服务器实例。"
    )
}

interface VultrClient {
    suspend fun fetchBillingSummary(apiKey: String): VultrBillingSummary
    suspend fun fetchInstances(apiKey: String): List<ServerNode>
}

class VultrService(
    private val transport: HttpTransport = DefaultHttpTransport
) : VultrClient {

    override suspend fun fetchBillingSummary(apiKey: String): VultrBillingSummary = coroutineScope {
        val trimmed = apiKey.trim()
        if (trimmed.isEmpty()) throw VultrException.MissingAPIKey()

        val accountDeferred = async { performGet("https://api.vultr.com/v2/account", trimmed) }
        val historyDeferred = async {
            runCatching { performGet("https://api.vultr.com/v2/billing/history?per_page=10", trimmed) }.getOrNull()
        }

        val acct = parseAccountResponse(accountDeferred.await())
        val history = historyDeferred.await()?.let { runCatching { parseBillingHistoryResponse(it) }.getOrNull() }.orEmpty()

        VultrBillingSummary(
            balance = acct.balance,
            pendingCharges = acct.pendingCharges,
            lastPaymentAmount = acct.lastPaymentAmount,
            lastPaymentDateMillis = acct.lastPaymentDateMillis,
            recentHistory = history,
            fetchedAtMillis = System.currentTimeMillis()
        )
    }

    override suspend fun fetchInstances(apiKey: String): List<ServerNode> = coroutineScope {
        val trimmed = apiKey.trim()
        if (trimmed.isEmpty()) throw VultrException.MissingAPIKey()

        val plansDeferred = async { fetchPlanPriceMap(trimmed) }

        val rawInstances = mutableListOf<JsonObject>()
        var cursor: String? = null
        var pageCount = 0

        do {
            pageCount += 1
            val url = buildString {
                append("https://api.vultr.com/v2/instances?per_page=500")
                if (!cursor.isNullOrEmpty()) {
                    append("&cursor=")
                    append(URLEncoder.encode(cursor, "UTF-8"))
                }
            }
            val raw = performGet(url, trimmed)
            val obj = try {
                json.parseToJsonElement(raw).jsonObject
            } catch (e: Exception) {
                throw VultrException.DecodingError(e.message ?: "Invalid JSON")
            }
            val pageList = (obj["instances"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
            rawInstances.addAll(pageList)
            val meta = obj["meta"] as? JsonObject
            val links = meta?.get("links") as? JsonObject
            val next = links?.str("next").orEmpty()
            cursor = next.ifEmpty { null }
        } while (cursor != null && pageCount < 10)

        if (rawInstances.isEmpty()) throw VultrException.EmptyInstances()
        val prices = plansDeferred.await()
        mapInstances(rawInstances, prices)
    }

    private suspend fun fetchPlanPriceMap(apiKey: String): Map<String, Double> {
        return runCatching {
            val raw = performGet("https://api.vultr.com/v2/plans?per_page=500", apiKey)
            val obj = json.parseToJsonElement(raw).jsonObject
            val plans = obj["plans"] as? JsonArray ?: return emptyMap()
            val map = mutableMapOf<String, Double>()
            for (elem in plans) {
                val plan = elem as? JsonObject ?: continue
                val id = plan.str("id") ?: continue
                val cost = plan.dbl("monthly_cost") ?: continue
                map[id] = cost
            }
            map
        }.getOrDefault(emptyMap())
    }

    private suspend fun performGet(url: String, apiKey: String): String {
        val response = transport.execute(
            HttpRequestSpec(
                url = url,
                method = "GET",
                headers = mapOf(
                    "Authorization" to "Bearer $apiKey",
                    "Accept" to "application/json"
                ),
                timeoutMs = 15_000
            )
        )
        return when (response.statusCode) {
            in 200..299 -> response.bodyString
            401, 403 -> throw VultrException.Unauthorized()
            else -> {
                val msg = runCatching { json.parseToJsonElement(response.bodyString).jsonObject.str("error") }
                    .getOrNull() ?: "HTTP ${response.statusCode}"
                throw VultrException.HttpError(response.statusCode, msg)
            }
        }
    }

    data class ParsedAccount(
        val balance: Double,
        val pendingCharges: Double,
        val lastPaymentAmount: Double,
        val lastPaymentDateMillis: Long?
    )

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull
        private fun JsonObject.dbl(key: String): Double? =
            (this[key] as? JsonPrimitive)?.doubleOrNull ?: str(key)?.toDoubleOrNull()
        private fun JsonObject.intVal(key: String): Int? =
            (this[key] as? JsonPrimitive)?.intOrNull ?: str(key)?.toIntOrNull()

        fun parseAccountResponse(raw: String): ParsedAccount {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val acct = root["account"] as? JsonObject
                    ?: throw IllegalArgumentException("Missing account object")
                ParsedAccount(
                    balance = acct.dbl("balance") ?: 0.0,
                    pendingCharges = acct.dbl("pending_charges") ?: 0.0,
                    lastPaymentAmount = acct.dbl("last_payment_amount") ?: 0.0,
                    lastPaymentDateMillis = ServerDateParser.parse(acct.str("last_payment_date"))
                )
            } catch (e: Exception) {
                throw VultrException.DecodingError(e.message ?: "Invalid account JSON")
            }
        }

        fun parseBillingHistoryResponse(raw: String): List<VultrBillingHistoryItem> {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val list = root["billing_history"] as? JsonArray ?: return emptyList()
                list.mapNotNull { elem ->
                    val entry = elem as? JsonObject ?: return@mapNotNull null
                    val id = entry.str("id") ?: return@mapNotNull null
                    VultrBillingHistoryItem(
                        id = id,
                        description = entry.str("description") ?: entry.str("type")
                            ?: if (L10n.isEnglish) "Billing Entry" else "账单记录",
                        amount = entry.dbl("amount") ?: 0.0,
                        dateMillis = ServerDateParser.parse(entry.str("date")),
                        type = entry.str("type") ?: "charge"
                    )
                }
            } catch (e: Exception) {
                throw VultrException.DecodingError(e.message ?: "Invalid billing history JSON")
            }
        }

        fun parseInstancesResponse(
            raw: String,
            planMonthlyCost: Map<String, Double> = emptyMap()
        ): List<ServerNode> {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val list = (root["instances"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                mapInstances(list, planMonthlyCost)
            } catch (e: Exception) {
                throw VultrException.DecodingError(e.message ?: "Invalid instances JSON")
            }
        }

        private fun mapInstances(
            list: List<JsonObject>,
            planMonthlyCost: Map<String, Double>
        ): List<ServerNode> {
            return list.mapNotNull { item ->
                val id = item.str("id") ?: return@mapNotNull null
                val coord = RegionPreset.vultrCoordinate(item.str("region").orEmpty())
                val name = item.str("label")?.takeIf { it.isNotBlank() }
                    ?: item.str("hostname")?.takeIf { it.isNotBlank() }
                    ?: "Vultr-${id.take(6)}"
                val mainIp = item.str("main_ip")
                val ip = if (!mainIp.isNullOrBlank() && mainIp != "0.0.0.0") {
                    mainIp
                } else {
                    item.str("v6_main_ip").orEmpty()
                }
                val memoryGB = max(0.25, (item.intVal("ram") ?: 1024) / 1024.0)
                val plan = item.str("plan")
                val monthlyPrice = plan?.let { planMonthlyCost[it] } ?: 0.0

                val noteParts = mutableListOf("Vultr #$id")
                item.str("os")?.takeIf { it.isNotEmpty() }?.let {
                    noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.OS, it))
                }
                plan?.takeIf { it.isNotEmpty() }?.let {
                    noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PLAN, it))
                }
                (item.str("power_status") ?: item.str("status"))?.takeIf { it.isNotEmpty() }?.let {
                    noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, it))
                }
                val tags = (item["tags"] as? JsonArray).orEmpty().mapNotNull { (it as? JsonPrimitive)?.contentOrNull }
                if (tags.isNotEmpty()) {
                    noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.TAGS, tags.joinToString(", ")))
                }

                val allowedBw = item.intVal("allowed_bandwidth") ?: 0
                ServerNode(
                    name = name,
                    provider = CloudProvider.VULTR,
                    regionName = coord.regionName,
                    latitude = coord.latitude,
                    longitude = coord.longitude,
                    ipAddress = ip,
                    port = 22,
                    cpuCores = max(1, item.intVal("vcpu_count") ?: 1),
                    memoryGB = memoryGB,
                    diskGB = max(1, item.intVal("disk") ?: 25),
                    monthlyTrafficGB = if (allowedBw > 0) allowedBw else null,
                    price = monthlyPrice,
                    currency = BillingCurrency.USD,
                    billingCycle = if (monthlyPrice > 0) BillingCycle.MONTHLY else BillingCycle.PAY_AS_YOU_GO,
                    renewalDateMillis = null,
                    notes = noteParts.joinToString(" | "),
                    isSample = false
                )
            }
        }
    }
}
