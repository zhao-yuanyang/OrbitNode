package com.orbitnode.app.services

import com.orbitnode.app.models.GCPBillingConfig
import com.orbitnode.app.models.GCPBillingLineItem
import com.orbitnode.app.models.GCPBillingSummary
import com.orbitnode.app.models.GCPServiceAccountKey
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.put
import java.io.ByteArrayOutputStream
import java.net.URLEncoder
import java.security.KeyFactory
import java.security.PrivateKey
import java.security.Signature
import java.security.spec.PKCS8EncodedKeySpec
import java.time.Instant
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.util.Base64

sealed class GCPBillingException(message: String) : Exception(message) {
    class MissingCredentials : GCPBillingException(
        if (L10n.isEnglish) "Please configure GCP Service Account JSON and BigQuery billing table FQN first."
        else "请先配置 GCP Service Account JSON 与 BigQuery 账单表名。"
    )

    class InvalidServiceAccountJSON(detail: String) : GCPBillingException(
        if (L10n.isEnglish) "Invalid Service Account JSON: $detail"
        else "Service Account JSON 无效：$detail"
    )

    class InvalidTableName : GCPBillingException(
        if (L10n.isEnglish) {
            "Invalid BigQuery table FQN. Use project.dataset.table format (e.g. my-proj.billing_export.gcp_billing_export_v1_XXXXXX)."
        } else {
            "BigQuery 账单表名格式无效，请使用 project.dataset.table 格式（如 my-proj.billing_export.gcp_billing_export_v1_XXXXXX）。"
        }
    )

    class InvalidPrivateKey(detail: String) : GCPBillingException(
        if (L10n.isEnglish) "Failed to parse GCP RSA private key: $detail"
        else "解析 GCP RSA 私钥失败：$detail"
    )

    class JwtSigningFailed(detail: String) : GCPBillingException(
        if (L10n.isEnglish) "Failed to sign OAuth2 JWT: $detail"
        else "生成 OAuth2 JWT 签名失败：$detail"
    )

    class OAuthError(val statusCode: Int, detail: String) : GCPBillingException(
        if (L10n.isEnglish) "GCP OAuth2 auth failed (HTTP $statusCode): $detail"
        else "GCP OAuth2 鉴权失败（HTTP $statusCode）：$detail"
    )

    class BigQueryError(val statusCode: Int, detail: String) : GCPBillingException(
        if (L10n.isEnglish) "GCP BigQuery query failed (HTTP $statusCode): $detail"
        else "GCP BigQuery 查询失败（HTTP $statusCode）：$detail"
    )

    class DecodingError(detail: String) : GCPBillingException(
        if (L10n.isEnglish) "Failed to parse BigQuery billing response: $detail"
        else "解析 BigQuery 账单结果失败：$detail"
    )
}

interface GCPBillingClient {
    suspend fun fetchCurrentMonthBilling(
        serviceAccount: GCPServiceAccountKey,
        config: GCPBillingConfig
    ): GCPBillingSummary
}

class GCPBillingService(
    private val transport: HttpTransport = DefaultHttpTransport
) : GCPBillingClient {

    override suspend fun fetchCurrentMonthBilling(
        serviceAccount: GCPServiceAccountKey,
        config: GCPBillingConfig
    ): GCPBillingSummary {
        val tableFQN = sanitizeAndValidateTableFQN(config.billingTableFQN)
        val projectId = config.queryProjectId.trim().ifEmpty { serviceAccount.projectId.trim() }
        if (projectId.isEmpty()) {
            throw GCPBillingException.InvalidServiceAccountJSON(
                if (L10n.isEnglish) "No valid GCP Project ID found" else "未找到有效的 GCP Project ID"
            )
        }

        val jwt = makeSignedJWT(serviceAccount)
        val accessToken = exchangeJWTForAccessToken(jwt, serviceAccount.tokenURI, transport)
        val sql = buildCurrentMonthSQL(tableFQN)
        val queryUrl = "https://bigquery.googleapis.com/bigquery/v2/projects/$projectId/queries"

        val payload = buildJsonObject {
            put("query", sql)
            put("useLegacySql", false)
            put("timeoutMs", 15000)
        }
        val response = transport.execute(
            HttpRequestSpec(
                url = queryUrl,
                method = "POST",
                headers = mapOf(
                    "Authorization" to "Bearer $accessToken",
                    "Content-Type" to "application/json"
                ),
                body = payload.toString().toByteArray(Charsets.UTF_8),
                timeoutMs = 20_000
            )
        )
        if (response.statusCode !in 200..299) {
            val msg = extractGoogleErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
            throw GCPBillingException.BigQueryError(response.statusCode, msg)
        }

        return parseBigQueryResponse(response.bodyString, projectId, tableFQN)
    }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        fun parseServiceAccountJSON(rawJSON: String): GCPServiceAccountKey {
            val trimmed = rawJSON.trim()
            if (trimmed.isEmpty()) {
                throw GCPBillingException.InvalidServiceAccountJSON(
                    if (L10n.isEnglish) "Empty content" else "内容为空"
                )
            }
            return try {
                val key = json.decodeFromString(GCPServiceAccountKey.serializer(), trimmed)
                if (key.clientEmail.trim().isEmpty()) {
                    throw GCPBillingException.InvalidServiceAccountJSON(
                        if (L10n.isEnglish) "Missing client_email" else "缺少 client_email"
                    )
                }
                if (key.privateKey.trim().isEmpty()) {
                    throw GCPBillingException.InvalidServiceAccountJSON(
                        if (L10n.isEnglish) "Missing private_key" else "缺少 private_key"
                    )
                }
                // Validate key early
                parseRSAPrivateKey(key.privateKey)
                key
            } catch (e: GCPBillingException) {
                throw e
            } catch (e: Exception) {
                throw GCPBillingException.InvalidServiceAccountJSON(e.message ?: "Malformed JSON")
            }
        }

        fun sanitizeAndValidateTableFQN(raw: String): String {
            val cleaned = raw.trim().trim('`', '"', '\'').trim()
            val parts = cleaned.split(".")
            if (parts.size != 3 || parts.any { it.isEmpty() }) {
                throw GCPBillingException.InvalidTableName()
            }
            val validPattern = Regex("^[A-Za-z0-9_.-]+$")
            if (!validPattern.matches(cleaned)) {
                throw GCPBillingException.InvalidTableName()
            }
            return cleaned
        }

        suspend fun exchangeJWTForAccessToken(
            jwt: String,
            tokenURI: String,
            transport: HttpTransport = DefaultHttpTransport
        ): String {
            val resolvedURI = tokenURI.trim().ifEmpty { "https://oauth2.googleapis.com/token" }
            val body = "grant_type=${URLEncoder.encode("urn:ietf:params:oauth:grant-type:jwt-bearer", "UTF-8")}" +
                "&assertion=${URLEncoder.encode(jwt, "UTF-8")}"

            val response = transport.execute(
                HttpRequestSpec(
                    url = resolvedURI,
                    method = "POST",
                    headers = mapOf("Content-Type" to "application/x-www-form-urlencoded"),
                    body = body.toByteArray(Charsets.UTF_8),
                    timeoutMs = 15_000
                )
            )
            if (response.statusCode !in 200..299) {
                val msg = extractGoogleErrorMessage(response.bodyString) ?: "HTTP ${response.statusCode}"
                throw GCPBillingException.OAuthError(response.statusCode, msg)
            }

            val obj = runCatching { json.parseToJsonElement(response.bodyString).jsonObject }.getOrNull()
            val token = (obj?.get("access_token") as? JsonPrimitive)?.contentOrNull
            if (token.isNullOrEmpty()) {
                throw GCPBillingException.OAuthError(
                    response.statusCode,
                    if (L10n.isEnglish) "Missing access_token in response" else "响应缺少 access_token"
                )
            }
            return token
        }

        fun makeSignedJWT(
            key: GCPServiceAccountKey,
            nowEpochSeconds: Long = System.currentTimeMillis() / 1000L,
            scope: String = "https://www.googleapis.com/auth/bigquery.readonly"
        ): String {
            val headerJson = """{"alg":"RS256","typ":"JWT"}"""
            val audience = key.tokenURI.ifEmpty { "https://oauth2.googleapis.com/token" }
            val claimsObj = buildJsonObject {
                put("aud", audience)
                put("exp", nowEpochSeconds + 3600)
                put("iat", nowEpochSeconds)
                put("iss", key.clientEmail)
                put("scope", scope)
            }
            val claimsJson = json.encodeToString(claimsObj)

            val signingInput = "${base64URLEncode(headerJson.toByteArray(Charsets.UTF_8))}.${base64URLEncode(claimsJson.toByteArray(Charsets.UTF_8))}"
            val privateKey = parseRSAPrivateKey(key.privateKey)
            return try {
                val signature = Signature.getInstance("SHA256withRSA")
                signature.initSign(privateKey)
                signature.update(signingInput.toByteArray(Charsets.UTF_8))
                val sigBytes = signature.sign()
                "$signingInput.${base64URLEncode(sigBytes)}"
            } catch (e: Exception) {
                throw GCPBillingException.JwtSigningFailed(e.message ?: "RSA signing failed")
            }
        }

        fun parseRSAPrivateKey(pem: String): PrivateKey {
            val normalized = pem.replace("\\n", "\n").trim()
            val isPKCS1 = normalized.contains("BEGIN RSA PRIVATE KEY")
            val base64Body = normalized
                .lines()
                .filter { !it.trim().startsWith("-----") }
                .joinToString("")
                .replace(Regex("\\s+"), "")

            val derBytes = try {
                Base64.getDecoder().decode(base64Body)
            } catch (e: Exception) {
                throw GCPBillingException.InvalidPrivateKey(
                    if (L10n.isEnglish) "Failed to decode PEM Base64" else "PEM Base64 解码失败"
                )
            }
            if (derBytes.isEmpty()) {
                throw GCPBillingException.InvalidPrivateKey(
                    if (L10n.isEnglish) "Empty PEM body" else "私钥内容为空"
                )
            }

            val pkcs8Bytes = if (isPKCS1) wrapPKCS1IntoPKCS8(derBytes) else derBytes
            return try {
                val kf = KeyFactory.getInstance("RSA")
                kf.generatePrivate(PKCS8EncodedKeySpec(pkcs8Bytes))
            } catch (e: Exception) {
                // Retry wrapping as PKCS#1 if header was stripped
                if (!isPKCS1) {
                    runCatching {
                        val kf = KeyFactory.getInstance("RSA")
                        return kf.generatePrivate(PKCS8EncodedKeySpec(wrapPKCS1IntoPKCS8(derBytes)))
                    }
                }
                throw GCPBillingException.InvalidPrivateKey(e.message ?: "Unsupported RSA key")
            }
        }

        /** Wraps a PKCS#1 RSAPrivateKey DER into RFC 5208 PKCS#8 PrivateKeyInfo DER for JCA. */
        fun wrapPKCS1IntoPKCS8(pkcs1: ByteArray): ByteArray {
            val version = byteArrayOf(0x02, 0x01, 0x00)
            // rsaEncryption OID 1.2.840.113549.1.1.1 + NULL
            val algId = byteArrayOf(
                0x30, 0x0D,
                0x06, 0x09, 0x2A, 0x86.toByte(), 0x48, 0x86.toByte(), 0xF7.toByte(), 0x0D, 0x01, 0x01, 0x01,
                0x05, 0x00
            )
            val octetString = derWrap(0x04, pkcs1)
            val inner = ByteArrayOutputStream().apply {
                write(version)
                write(algId)
                write(octetString)
            }.toByteArray()
            return derWrap(0x30, inner)
        }

        private fun derWrap(tag: Int, content: ByteArray): ByteArray {
            val out = ByteArrayOutputStream()
            out.write(tag)
            val len = content.size
            when {
                len < 0x80 -> out.write(len)
                len <= 0xFF -> {
                    out.write(0x81)
                    out.write(len)
                }
                len <= 0xFFFF -> {
                    out.write(0x82)
                    out.write((len shr 8) and 0xFF)
                    out.write(len and 0xFF)
                }
                else -> {
                    out.write(0x83)
                    out.write((len shr 16) and 0xFF)
                    out.write((len shr 8) and 0xFF)
                    out.write(len and 0xFF)
                }
            }
            out.write(content)
            return out.toByteArray()
        }

        fun base64URLEncode(bytes: ByteArray): String =
            Base64.getUrlEncoder().withoutPadding().encodeToString(bytes)

        fun buildCurrentMonthSQL(tableFQN: String): String = """
SELECT
  IFNULL(service.description, 'Other') AS service_name,
  IFNULL(location.region, 'global') AS region,
  ROUND(SUM(cost), 4) AS gross_cost,
  ROUND(SUM(IFNULL((SELECT SUM(c.amount) FROM UNNEST(credits) c), 0)), 4) AS credits,
  ROUND(SUM(cost) + SUM(IFNULL((SELECT SUM(c.amount) FROM UNNEST(credits) c), 0)), 4) AS net_cost,
  IFNULL(ANY_VALUE(currency), 'USD') AS currency
FROM `$tableFQN`
WHERE invoice.month = FORMAT_DATE('%Y%m', CURRENT_DATE())
GROUP BY service_name, region
ORDER BY net_cost DESC, gross_cost DESC
LIMIT 50
        """.trimIndent()

        fun parseBigQueryResponse(
            raw: String,
            projectId: String,
            tableName: String,
            referenceMillis: Long = System.currentTimeMillis()
        ): GCPBillingSummary {
            val currentMonth = DateTimeFormatter.ofPattern("yyyyMM")
                .withZone(ZoneOffset.UTC)
                .format(Instant.ofEpochMilli(referenceMillis))

            return try {
                val root = json.parseToJsonElement(raw).jsonObject
                val rows = root["rows"] as? JsonArray ?: JsonArray(emptyList())
                val items = mutableListOf<GCPBillingLineItem>()
                var totalGross = 0.0
                var totalCredits = 0.0
                var totalNet = 0.0
                var currency = "USD"

                rows.forEachIndexed { idx, rowElem ->
                    val fields = (rowElem as? JsonObject)?.get("f") as? JsonArray ?: return@forEachIndexed
                    if (fields.size < 6) return@forEachIndexed
                    fun cell(i: Int): String? =
                        ((fields[i] as? JsonObject)?.get("v") as? JsonPrimitive)?.contentOrNull

                    val serviceName = cell(0) ?: "Other"
                    val region = cell(1) ?: "global"
                    val gross = cell(2)?.toDoubleOrNull() ?: 0.0
                    val credits = cell(3)?.toDoubleOrNull() ?: 0.0
                    val net = cell(4)?.toDoubleOrNull() ?: (gross + credits)
                    val rowCurrency = cell(5) ?: "USD"

                    currency = rowCurrency
                    totalGross += gross
                    totalCredits += credits
                    totalNet += net

                    items.add(
                        GCPBillingLineItem(
                            id = "$serviceName-$region-$idx",
                            serviceName = serviceName,
                            region = region,
                            grossCost = gross,
                            credits = credits,
                            netCost = net,
                            currency = rowCurrency
                        )
                    )
                }

                GCPBillingSummary(
                    invoiceMonth = currentMonth,
                    projectId = projectId,
                    tableName = tableName,
                    grossCost = totalGross,
                    creditsTotal = totalCredits,
                    netCost = totalNet,
                    currency = currency,
                    items = items,
                    fetchedAtMillis = referenceMillis
                )
            } catch (e: Exception) {
                throw GCPBillingException.DecodingError(e.message ?: "Invalid BigQuery JSON")
            }
        }

        fun extractGoogleErrorMessage(raw: String): String? {
            runCatching {
                val obj = json.parseToJsonElement(raw).jsonObject
                val errObj = obj["error"] as? JsonObject
                val msg = (errObj?.get("message") as? JsonPrimitive)?.contentOrNull
                if (!msg.isNullOrEmpty()) return msg
                val desc = (obj["error_description"] as? JsonPrimitive)?.contentOrNull
                if (!desc.isNullOrEmpty()) return desc
            }
            return raw.takeIf { it.isNotBlank() }?.take(180)
        }
    }
}
