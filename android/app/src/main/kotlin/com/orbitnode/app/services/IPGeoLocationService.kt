package com.orbitnode.app.services

import com.orbitnode.app.models.RegionPreset
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.doubleOrNull
import kotlinx.serialization.json.jsonObject
import java.net.Inet4Address
import java.net.Inet6Address
import java.net.InetAddress
import java.util.Locale
import kotlin.math.abs

data class IPGeoLocationResult(
    val resolvedIP: String,
    val latitude: Double,
    val longitude: Double,
    val city: String,
    val region: String,
    val country: String,
    val isp: String?
) {
    val displayRegionName: String
        get() {
            val c = city.trim()
            val r = region.trim()
            val rawCountry = country.trim()
            val code = rawCountry.takeIf { it.length == 2 }?.uppercase(Locale.ROOT)
            val countryName = code?.let {
                val display = Locale.Builder().setRegion(it).build().getDisplayCountry(L10n.currentLanguage.effectiveLocale)
                if (display.isNotBlank() && !display.equals(it, ignoreCase = true)) {
                    RegionPreset.localizeRegionName(display)
                } else {
                    null
                }
            } ?: RegionPreset.localizeRegionName(rawCountry)

            val englishName = code?.let {
                val display = Locale.Builder().setRegion(it).build().getDisplayCountry(Locale.ENGLISH)
                display.takeIf { d -> d.isNotBlank() }
            } ?: rawCountry

            fun matchesCountry(name: String): Boolean {
                return name.isNotEmpty() && (
                    name.equals(englishName, ignoreCase = true) ||
                        name.equals(countryName, ignoreCase = true)
                    )
            }

            val cityIsCountry = matchesCountry(c)
            val parts = mutableListOf<String>()
            if (c.isNotEmpty() && !cityIsCountry) parts.add(c)
            if (
                r.isNotEmpty() &&
                !matchesCountry(r) &&
                !r.equals(c, ignoreCase = true) &&
                !(cityIsCountry && r.contains(c, ignoreCase = true))
            ) {
                parts.add(r)
            }
            if (countryName.isNotEmpty()) parts.add(countryName)
            return if (parts.isEmpty()) L10n.tr("geo.fallback_name") else parts.joinToString(", ")
        }
}

sealed class IPGeoLocationException(message: String) : Exception(message) {
    class EmptyHost : IPGeoLocationException(L10n.tr("geo.err.empty_host"))
    class PrivateOrReservedIP(val ip: String) : IPGeoLocationException(L10n.tr("geo.err.private_ip", ip))
    class DnsResolutionFailed(val host: String) : IPGeoLocationException(L10n.tr("geo.err.dns_failed", host))
    class LookupFailed(val detail: String) : IPGeoLocationException(L10n.tr("geo.err.lookup_failed", detail))
}

interface IPGeoLocating {
    suspend fun locate(hostOrIP: String): IPGeoLocationResult
    suspend fun locateCurrentDeviceIP(): IPGeoLocationResult {
        throw IPGeoLocationException.LookupFailed(
            if (L10n.isEnglish) "Local IP geolocation is unavailable" else "本机 IP 定位暂不可用"
        )
    }
}

class IPGeoLocationService(
    private val transport: HttpTransport = DefaultHttpTransport
) : IPGeoLocating {

    override suspend fun locate(hostOrIP: String): IPGeoLocationResult {
        val trimmed = hostOrIP.trim()
        if (trimmed.isEmpty()) throw IPGeoLocationException.EmptyHost()

        val targetIP = if (isIPLiteral(trimmed)) trimmed else resolveHostnameToIP(trimmed)
        if (isPrivateOrReservedIP(targetIP)) {
            throw IPGeoLocationException.PrivateOrReservedIP(targetIP)
        }

        var lastError = if (L10n.isEnglish) {
            "All geolocation services are temporarily unavailable"
        } else {
            "所有定位服务暂时不可用"
        }

        // Strict priority order: ipinfo.io -> api.ipapi.is -> ipwho.is -> get.geojs.io
        tryQuery(
            url = "https://ipinfo.io/$targetIP/json",
            parser = { parseIPInfoResponse(it, targetIP) },
            onError = { lastError = it }
        )?.let { return it }

        tryQuery(
            url = "https://api.ipapi.is/?q=$targetIP",
            parser = { parseIPAPIIsResponse(it, targetIP) },
            onError = { lastError = it }
        )?.let { return it }

        tryQuery(
            url = "https://ipwho.is/$targetIP",
            parser = { parseIPWhoisResponse(it, targetIP) },
            onError = { lastError = it }
        )?.let { return it }

        tryQuery(
            url = "https://get.geojs.io/v1/ip/geo/$targetIP.json",
            parser = { parseGeoJSResponse(it, targetIP) },
            onError = { lastError = it }
        )?.let { return it }

        throw IPGeoLocationException.LookupFailed(lastError)
    }

    override suspend fun locateCurrentDeviceIP(): IPGeoLocationResult {
        var lastError = if (L10n.isEnglish) {
            "All geolocation services are temporarily unavailable"
        } else {
            "所有定位服务暂时不可用"
        }

        tryQuery(
            url = "https://ipinfo.io/json",
            parser = { parseIPInfoResponse(it, "") },
            onError = { lastError = it }
        )?.let { return it }

        tryQuery(
            url = "https://api.ipapi.is/",
            parser = { parseIPAPIIsResponse(it, "") },
            onError = { lastError = it }
        )?.let { return it }

        tryQuery(
            url = "https://ipwho.is/",
            parser = { parseIPWhoisResponse(it, "") },
            onError = { lastError = it }
        )?.let { return it }

        tryQuery(
            url = "https://get.geojs.io/v1/ip/geo.json",
            parser = { parseGeoJSResponse(it, "") },
            onError = { lastError = it }
        )?.let { return it }

        throw IPGeoLocationException.LookupFailed(lastError)
    }

    private suspend fun tryQuery(
        url: String,
        parser: (String) -> IPGeoLocationResult,
        onError: (String) -> Unit
    ): IPGeoLocationResult? {
        return try {
            val response = transport.execute(
                HttpRequestSpec(
                    url = url,
                    method = "GET",
                    headers = mapOf(
                        "User-Agent" to "OrbitNode/1.1.2",
                        "Accept" to "application/json"
                    ),
                    timeoutMs = 5_000,
                    bypassCache = true
                )
            )
            if (response.statusCode !in 200..299) {
                onError(if (L10n.isEnglish) "Unexpected HTTP status" else "服务返回异常状态")
                return null
            }
            parser(response.bodyString)
        } catch (e: Exception) {
            onError(e.message ?: "Lookup failed")
            null
        }
    }

    companion object {
        private val json = Json { ignoreUnknownKeys = true }

        private fun JsonObject.str(key: String): String? =
            (this[key] as? JsonPrimitive)?.contentOrNull

        private fun JsonObject.dbl(key: String): Double? =
            (this[key] as? JsonPrimitive)?.doubleOrNull ?: str(key)?.toDoubleOrNull()

        private fun JsonObject.bool(key: String): Boolean? =
            (this[key] as? JsonPrimitive)?.booleanOrNull

        fun parseIPInfoResponse(raw: String, fallbackIP: String): IPGeoLocationResult {
            val obj = json.parseToJsonElement(raw).jsonObject
            if (obj.bool("bogon") == true) {
                throw IPGeoLocationException.PrivateOrReservedIP(obj.str("ip") ?: fallbackIP)
            }
            val loc = obj.str("loc") ?: throw IPGeoLocationException.LookupFailed(
                if (L10n.isEnglish) "ipinfo.io did not return coordinates" else "ipinfo.io 未返回 loc 坐标"
            )
            val coords = loc.split(",").map { it.trim() }
            val lat = coords.getOrNull(0)?.toDoubleOrNull()
            val lon = coords.getOrNull(1)?.toDoubleOrNull()
            if (coords.size != 2 || lat == null || lon == null || !isValidCoordinate(lat, lon)) {
                throw IPGeoLocationException.LookupFailed(
                    if (L10n.isEnglish) "ipinfo.io returned invalid coordinates" else "ipinfo.io 坐标格式无效"
                )
            }
            return IPGeoLocationResult(
                resolvedIP = obj.str("ip") ?: fallbackIP,
                latitude = lat,
                longitude = lon,
                city = obj.str("city") ?: "",
                region = obj.str("region") ?: "",
                country = obj.str("country") ?: "",
                isp = obj.str("org")
            )
        }

        fun parseIPAPIIsResponse(raw: String, fallbackIP: String): IPGeoLocationResult {
            val obj = json.parseToJsonElement(raw).jsonObject
            if (obj.bool("is_bogon") == true) {
                throw IPGeoLocationException.PrivateOrReservedIP(obj.str("ip") ?: fallbackIP)
            }
            val loc = obj["location"] as? JsonObject
            val lat = loc?.dbl("latitude")
            val lon = loc?.dbl("longitude")
            if (loc == null || lat == null || lon == null || !isValidCoordinate(lat, lon)) {
                throw IPGeoLocationException.LookupFailed(
                    if (L10n.isEnglish) "ipapi.is did not return valid coordinates" else "ipapi.is 未返回有效经纬度"
                )
            }
            val company = obj["company"] as? JsonObject
            return IPGeoLocationResult(
                resolvedIP = obj.str("ip") ?: fallbackIP,
                latitude = lat,
                longitude = lon,
                city = loc.str("city") ?: "",
                region = loc.str("state") ?: "",
                country = loc.str("country") ?: loc.str("country_code") ?: "",
                isp = company?.str("name")
            )
        }

        fun parseIPWhoisResponse(raw: String, fallbackIP: String): IPGeoLocationResult {
            val obj = json.parseToJsonElement(raw).jsonObject
            if (obj.bool("success") == false) {
                throw IPGeoLocationException.LookupFailed(
                    obj.str("message") ?: if (L10n.isEnglish) "ipwho.is lookup missed" else "ipwho.is 查询未命中"
                )
            }
            val lat = obj.dbl("latitude")
            val lon = obj.dbl("longitude")
            if (lat == null || lon == null || !isValidCoordinate(lat, lon)) {
                throw IPGeoLocationException.LookupFailed(
                    if (L10n.isEnglish) "No valid coordinates returned" else "未返回有效经纬度"
                )
            }
            val conn = obj["connection"] as? JsonObject
            return IPGeoLocationResult(
                resolvedIP = obj.str("ip") ?: fallbackIP,
                latitude = lat,
                longitude = lon,
                city = obj.str("city") ?: "",
                region = obj.str("region") ?: "",
                country = obj.str("country") ?: "",
                isp = conn?.str("isp") ?: conn?.str("org")
            )
        }

        fun parseGeoJSResponse(raw: String, fallbackIP: String): IPGeoLocationResult {
            val obj = json.parseToJsonElement(raw).jsonObject
            val lat = obj.dbl("latitude")
            val lon = obj.dbl("longitude")
            if (lat == null || lon == null || !isValidCoordinate(lat, lon)) {
                throw IPGeoLocationException.LookupFailed(
                    if (L10n.isEnglish) "geojs.io did not return valid coordinates" else "geojs.io 未返回有效经纬度"
                )
            }
            return IPGeoLocationResult(
                resolvedIP = obj.str("ip") ?: fallbackIP,
                latitude = lat,
                longitude = lon,
                city = obj.str("city") ?: "",
                region = obj.str("region") ?: "",
                country = obj.str("country") ?: "",
                isp = obj.str("organization_name")
            )
        }

        fun isValidCoordinate(lat: Double, lon: Double): Boolean {
            if (!lat.isFinite() || !lon.isFinite()) return false
            if (lat !in -90.0..90.0 || lon !in -180.0..180.0) return false
            if (abs(lat) < 0.0001 && abs(lon) < 0.0001) return false
            return true
        }

        private val ipv4Regex = Regex("""^(\d{1,3})\.(\d{1,3})\.(\d{1,3})\.(\d{1,3})$""")

        fun isIPLiteral(value: String): Boolean {
            val trimmed = value.trim()
            val v4 = ipv4Regex.matchEntire(trimmed)
            if (v4 != null) {
                return (1..4).all { (v4.groupValues[it].toIntOrNull() ?: -1) in 0..255 }
            }
            if (trimmed.contains(':')) {
                return runCatching {
                    val addr = InetAddress.getByName(trimmed)
                    addr is Inet6Address
                }.getOrDefault(false)
            }
            return false
        }

        fun isPrivateOrReservedIP(ip: String): Boolean {
            val lower = ip.trim().lowercase(Locale.ROOT)
            val v4 = ipv4Regex.matchEntire(lower)
            if (v4 != null) {
                val b0 = v4.groupValues[1].toIntOrNull() ?: return true
                val b1 = v4.groupValues[2].toIntOrNull() ?: return true
                val b2 = v4.groupValues[3].toIntOrNull() ?: return true
                if (b0 == 0 || b0 == 10 || b0 == 127) return true
                if (b0 == 100 && b1 in 64..127) return true
                if (b0 == 169 && b1 == 254) return true
                if (b0 == 172 && b1 in 16..31) return true
                if (b0 == 192 && b1 == 168) return true
                if (b0 == 192 && b1 == 0 && b2 == 2) return true
                if (b0 == 198 && b1 == 51 && b2 == 100) return true
                if (b0 == 203 && b1 == 0 && b2 == 113) return true
                if (b0 >= 224) return true
                return false
            }
            if (lower == "::1" || lower == "::" || lower.startsWith("fc") || lower.startsWith("fd") || lower.startsWith("fe80:")) {
                return true
            }
            return false
        }

        private suspend fun resolveHostnameToIP(hostname: String): String = withContext(Dispatchers.IO) {
            try {
                val addresses = InetAddress.getAllByName(hostname)
                val v4 = addresses.firstOrNull { it is Inet4Address }?.hostAddress
                v4 ?: addresses.firstOrNull()?.hostAddress
                    ?: throw IPGeoLocationException.DnsResolutionFailed(hostname)
            } catch (e: IPGeoLocationException) {
                throw e
            } catch (_: Exception) {
                throw IPGeoLocationException.DnsResolutionFailed(hostname)
            }
        }
    }
}
