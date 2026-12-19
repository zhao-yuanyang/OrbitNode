package com.orbitnode.app.services

import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.GCPServiceAccountKey
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.models.ServerNotesLocalizer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import java.net.URLEncoder
import java.util.Locale
import kotlin.math.max

sealed class GCPComputeException(message: String) : Exception(message) {
    class MissingProjectIds : GCPComputeException(
        if (L10n.isEnglish) {
            "No valid GCP Project ID found. Add one in Cloud Credentials or check your Service Account JSON."
        } else {
            "未找到有效的 GCP Project ID，请在凭据页补充或检查 Service Account JSON。"
        }
    )

    class Unauthorized : GCPComputeException(
        if (L10n.isEnglish) {
            "GCP Compute Engine auth failed (401/403): verify the Service Account has Compute Viewer (roles/compute.viewer) and Compute Engine API is enabled."
        } else {
            "GCP Compute Engine 鉴权失败（401/403）：请确认已为 Service Account 授予 Compute Viewer（roles/compute.viewer）只读权限，并已启用 Compute Engine API。"
        }
    )

    class HttpError(val statusCode: Int, detail: String) : GCPComputeException(
        if (L10n.isEnglish) "GCP Compute Engine API error (HTTP $statusCode): $detail"
        else "GCP Compute Engine 接口错误（HTTP $statusCode）：$detail"
    )

    class DecodingError(detail: String) : GCPComputeException(
        if (L10n.isEnglish) "Failed to parse GCP instances: $detail"
        else "解析 GCP 实例列表失败：$detail"
    )

    class EmptyInstances : GCPComputeException(
        if (L10n.isEnglish) "No Compute Engine VM instances found in the specified GCP project(s)."
        else "指定的 GCP 项目中未找到任何 Compute Engine 虚拟机实例。"
    )
}

interface GCPComputeClient {
    suspend fun fetchInstances(
        serviceAccount: GCPServiceAccountKey,
        projectIds: List<String>
    ): List<ServerNode>
}

class GCPComputeService(
    private val transport: HttpTransport = DefaultHttpTransport
) : GCPComputeClient {

    override suspend fun fetchInstances(
        serviceAccount: GCPServiceAccountKey,
        projectIds: List<String>
    ): List<ServerNode> {
        val validProjects = projectIds.map { it.trim() }.filter { it.isNotEmpty() }
        if (validProjects.isEmpty()) throw GCPComputeException.MissingProjectIds()

        val jwt = GCPBillingService.makeSignedJWT(
            key = serviceAccount,
            scope = "https://www.googleapis.com/auth/compute.readonly"
        )
        val accessToken = GCPBillingService.exchangeJWTForAccessToken(jwt, serviceAccount.tokenURI, transport)

        val allNodes = mutableListOf<ServerNode>()
        for (projectId in validProjects) {
            allNodes.addAll(fetchProjectInstances(projectId, accessToken))
        }
        if (allNodes.isEmpty()) throw GCPComputeException.EmptyInstances()
        return allNodes
    }

    private suspend fun fetchProjectInstances(projectId: String, accessToken: String): List<ServerNode> {
        val collected = mutableListOf<ServerNode>()
        var pageToken: String? = null
        var pageCount = 0

        do {
            pageCount += 1
            val url = buildString {
                append("https://compute.googleapis.com/compute/v1/projects/$projectId/aggregated/instances?maxResults=500")
                if (!pageToken.isNullOrEmpty()) {
                    append("&pageToken=")
                    append(URLEncoder.encode(pageToken, "UTF-8"))
                }
            }
            val response = transport.execute(
                HttpRequestSpec(
                    url = url,
                    method = "GET",
                    headers = mapOf(
                        "Authorization" to "Bearer $accessToken",
                        "Accept" to "application/json"
                    ),
                    timeoutMs = 20_000
                )
            )
            when (response.statusCode) {
                in 200..299 -> {
                    val page = parseAggregatedInstancesResponse(response.bodyString, projectId)
                    collected.addAll(page.nodes)
                    pageToken = page.nextPageToken
                }
                401, 403 -> throw GCPComputeException.Unauthorized()
                else -> {
                    val msg = GCPBillingService.extractGoogleErrorMessage(response.bodyString)
                        ?: "HTTP ${response.statusCode}"
                    throw GCPComputeException.HttpError(response.statusCode, msg)
                }
            }
        } while (!pageToken.isNullOrEmpty() && pageCount < 10)

        return collected
    }

    data class ParsedInstancesPage(
        val nodes: List<ServerNode>,
        val nextPageToken: String?
    )

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun JsonObject.str(key: String): String? = (this[key] as? JsonPrimitive)?.contentOrNull

        fun parseAggregatedInstancesResponse(raw: String, projectId: String): ParsedInstancesPage {
            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val itemsMap = root["items"] as? JsonObject
                val nodes = mutableListOf<ServerNode>()

                itemsMap?.values?.forEach { scopeElem ->
                    val scopeObj = scopeElem as? JsonObject ?: return@forEach
                    val instances = scopeObj["instances"] as? JsonArray ?: return@forEach
                    for (instElem in instances) {
                        val inst = instElem as? JsonObject ?: continue
                        val id = inst.str("id") ?: continue
                        val name = inst.str("name") ?: id
                        val zoneSlug = extractLastPathSegment(inst.str("zone"))
                        val coord = RegionPreset.gcpCoordinate(zoneSlug)
                        val machineSlug = extractLastPathSegment(inst.str("machineType"))
                        val (vcpus, memoryGB) = parseMachineTypeSpecs(machineSlug)

                        val netIfaces = (inst["networkInterfaces"] as? JsonArray).orEmpty().mapNotNull { it as? JsonObject }
                        val externalIP = netIfaces.firstNotNullOfOrNull { iface ->
                            (iface["accessConfigs"] as? JsonArray).orEmpty()
                                .mapNotNull { (it as? JsonObject)?.str("natIP") }
                                .firstOrNull { it.isNotEmpty() }
                        }
                        val internalIP = netIfaces.firstNotNullOfOrNull { iface ->
                            iface.str("networkIP")?.takeIf { it.isNotEmpty() }
                        }
                        val resolvedIP = externalIP ?: internalIP ?: ""

                        val totalDiskGB = (inst["disks"] as? JsonArray).orEmpty()
                            .mapNotNull { (it as? JsonObject)?.str("diskSizeGb")?.toIntOrNull() }
                            .sum()

                        val isAlwaysFreeEligible = machineSlug == "e2-micro" && (
                            zoneSlug.startsWith("us-west1-") ||
                                zoneSlug.startsWith("us-central1-") ||
                                zoneSlug.startsWith("us-east1-")
                            )

                        val noteParts = mutableListOf("GCP VM #$id")
                        noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PROJECT, projectId))
                        if (zoneSlug.isNotEmpty()) noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.ZONE, zoneSlug))
                        if (machineSlug.isNotEmpty()) noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.MACHINE, machineSlug))
                        inst.str("status")?.takeIf { it.isNotEmpty() }?.let {
                            noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.STATUS, it))
                        }
                        if (externalIP == null && internalIP != null) {
                            noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.PRIVATE_IP_ONLY, internalIP))
                        }
                        val labels = inst["labels"] as? JsonObject
                        if (labels != null && labels.isNotEmpty()) {
                            val summary = labels.entries.sortedBy { it.key }
                                .joinToString(", ") { "${it.key}=${(it.value as? JsonPrimitive)?.contentOrNull.orEmpty()}" }
                            noteParts.add(ServerNotesLocalizer.field(ServerNotesLocalizer.Field.TAGS, summary))
                        }

                        nodes.add(
                            ServerNode(
                                name = name,
                                provider = CloudProvider.GCP,
                                regionName = coord.regionName,
                                latitude = coord.latitude,
                                longitude = coord.longitude,
                                ipAddress = resolvedIP,
                                port = 22,
                                cpuCores = vcpus,
                                memoryGB = memoryGB,
                                diskGB = max(10, totalDiskGB),
                                monthlyTrafficGB = if (isAlwaysFreeEligible) 200 else null,
                                price = 0.0,
                                currency = BillingCurrency.USD,
                                billingCycle = if (isAlwaysFreeEligible) BillingCycle.FREE_TIER else BillingCycle.PAY_AS_YOU_GO,
                                renewalDateMillis = null,
                                notes = noteParts.joinToString(" | "),
                                isSample = false
                            )
                        )
                    }
                }

                nodes.sortBy { it.name.lowercase(Locale.ROOT) }
                ParsedInstancesPage(nodes, root.str("nextPageToken"))
            } catch (e: Exception) {
                throw GCPComputeException.DecodingError(e.message ?: "Invalid instances JSON")
            }
        }

        fun parseMachineTypeSpecs(slug: String): Pair<Int, Double> {
            val lower = slug.trim().lowercase(Locale.ROOT)
            when (lower) {
                "e2-micro" -> return 2 to 1.0
                "e2-small" -> return 2 to 2.0
                "e2-medium" -> return 2 to 4.0
                "f1-micro" -> return 1 to 0.6
                "g1-small" -> return 1 to 1.7
            }

            val parts = lower.split("-")
            val customIdx = parts.indexOf("custom")
            if (customIdx >= 0 && customIdx + 2 < parts.size) {
                val vcpus = parts[customIdx + 1].toIntOrNull()
                val memMB = parts[customIdx + 2].toDoubleOrNull()
                if (vcpus != null && memMB != null && vcpus > 0 && memMB > 0) {
                    return vcpus to max(0.25, memMB / 1024.0)
                }
            }

            if (parts.size >= 3) {
                val vcpus = parts.last().toIntOrNull()
                if (vcpus != null && vcpus > 0) {
                    val className = parts[parts.size - 2]
                    val mem = when (className) {
                        "standard" -> vcpus * 4.0
                        "highmem" -> vcpus * 8.0
                        "highcpu" -> max(0.5, vcpus * if (lower.startsWith("n1-")) 0.9 else 1.0)
                        "ultramem" -> vcpus * 24.0
                        else -> vcpus * 4.0
                    }
                    return vcpus to mem
                }
            }
            return 2 to 2.0
        }

        private fun extractLastPathSegment(urlOrName: String?): String {
            if (urlOrName.isNullOrEmpty()) return ""
            return urlOrName.substringAfterLast("/")
        }
    }
}
