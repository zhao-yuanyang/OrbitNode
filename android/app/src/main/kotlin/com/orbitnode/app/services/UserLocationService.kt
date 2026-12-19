package com.orbitnode.app.services

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.location.Geocoder
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Build
import android.os.Bundle
import android.os.CancellationSignal
import android.os.Looper
import androidx.core.content.ContextCompat
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import java.util.Locale
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException
import kotlin.math.abs
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.sin
import kotlin.math.sqrt

@Serializable
enum class UserLocationMode(val rawValue: String) {
    @SerialName("off")
    OFF("off"),
    @SerialName("device_gps")
    DEVICE_GPS("device_gps"),
    @SerialName("local_ip")
    LOCAL_IP("local_ip");

    val displayName: String
        get() = when (this) {
            OFF -> L10n.tr("location.mode.off")
            DEVICE_GPS -> L10n.tr("location.mode.gps")
            LOCAL_IP -> L10n.tr("location.mode.ip")
        }

    companion object {
        fun fromRawValue(raw: String?): UserLocationMode? =
            entries.firstOrNull { it.rawValue == raw }
    }
}

@Serializable
enum class UserLocationSource(val rawValue: String) {
    @SerialName("device_gps")
    DEVICE_GPS("device_gps"),
    @SerialName("local_ip")
    LOCAL_IP("local_ip");

    val badgeText: String
        get() = when (this) {
            DEVICE_GPS -> L10n.tr("location.source.gps")
            LOCAL_IP -> L10n.tr("location.source.ip")
        }
}

@Serializable
data class UserLocationSnapshot(
    val latitude: Double,
    val longitude: Double,
    val regionName: String,
    val source: UserLocationSource,
    val ipAddress: String? = null,
    val isp: String? = null,
    val accuracyMeters: Double? = null,
    val updatedAtMillis: Long = System.currentTimeMillis()
) {
    val isValid: Boolean
        get() = latitude.isFinite() && longitude.isFinite() &&
            latitude in -90.0..90.0 && longitude in -180.0..180.0

    val localizedRegionName: String
        get() {
            val localized = RegionPreset.localizeRegionName(regionName)
            return if (localized.trim().isEmpty()) L10n.tr("location.pin_title") else localized
        }

    val shortPinLabel: String
        get() {
            val full = localizedRegionName
            val firstPart = full.split(",").firstOrNull()?.trim().orEmpty()
            return if (firstPart.isEmpty()) L10n.tr("location.pin_title") else firstPart
        }

    val formattedCoordinate: String
        get() {
            val latDir = if (latitude >= 0) "N" else "S"
            val lonDir = if (longitude >= 0) "E" else "W"
            return String.format(Locale.US, "%.2f°%s  %.2f°%s", abs(latitude), latDir, abs(longitude), lonDir)
        }

    fun distanceKilometers(targetLat: Double, targetLon: Double): Double =
        haversineKilometers(latitude, longitude, targetLat, targetLon)

    fun nearestServer(servers: List<ServerNode>): Pair<ServerNode, Double>? {
        var best: Pair<ServerNode, Double>? = null
        for (server in servers) {
            val km = distanceKilometers(server.latitude, server.longitude)
            if (best == null || km < best.second) {
                best = server to km
            }
        }
        return best
    }

    companion object {
        fun haversineKilometers(lat1: Double, lon1: Double, lat2: Double, lon2: Double): Double {
            val earthRadiusKm = 6_371.0
            val dLat = Math.toRadians(lat2 - lat1)
            val dLon = Math.toRadians(lon2 - lon1)
            val rLat1 = Math.toRadians(lat1)
            val rLat2 = Math.toRadians(lat2)
            val a = sin(dLat / 2) * sin(dLat / 2) +
                cos(rLat1) * cos(rLat2) * sin(dLon / 2) * sin(dLon / 2)
            val c = 2 * atan2(sqrt(a), sqrt(max(0.0, 1.0 - a)))
            return earthRadiusKm * c
        }

        fun formatPlacemarkRegion(
            city: String?,
            administrativeArea: String?,
            country: String?,
            isoCountryCode: String?
        ): String {
            val geo = IPGeoLocationResult(
                resolvedIP = "",
                latitude = 0.0,
                longitude = 0.0,
                city = city.orEmpty(),
                region = administrativeArea.orEmpty(),
                country = (isoCountryCode?.takeIf { it.length == 2 } ?: country).orEmpty(),
                isp = null
            )
            val formatted = geo.displayRegionName
            return if (formatted == L10n.tr("geo.fallback_name")) L10n.tr("location.source.gps") else formatted
        }
    }
}

sealed class UserLocationException(message: String) : Exception(message) {
    class PermissionDenied : UserLocationException(L10n.tr("location.err.denied"))
    class ServicesDisabled : UserLocationException(L10n.tr("location.err.disabled"))
    class Timeout : UserLocationException(L10n.tr("location.err.timeout"))
    class Failed(detail: String) : UserLocationException(L10n.tr("location.err.failed", detail))
}

interface DeviceLocationProviding {
    suspend fun requestCurrentLocation(): UserLocationSnapshot
}

class AndroidDeviceLocationService(
    private val context: Context
) : DeviceLocationProviding {

    private fun hasLocationPermission(): Boolean {
        val fine = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_FINE_LOCATION) == PackageManager.PERMISSION_GRANTED
        val coarse = ContextCompat.checkSelfPermission(context, Manifest.permission.ACCESS_COARSE_LOCATION) == PackageManager.PERMISSION_GRANTED
        return fine || coarse
    }

    @SuppressLint("MissingPermission")
    override suspend fun requestCurrentLocation(): UserLocationSnapshot {
        if (!hasLocationPermission()) {
            throw UserLocationException.PermissionDenied()
        }

        val manager = context.getSystemService(Context.LOCATION_SERVICE) as? LocationManager
            ?: throw UserLocationException.ServicesDisabled()

        val enabledProviders = listOf(
            LocationManager.FUSED_PROVIDER,
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER
        ).filter { provider ->
            runCatching { manager.isProviderEnabled(provider) }.getOrDefault(false)
        }

        if (enabledProviders.isEmpty()) {
            throw UserLocationException.ServicesDisabled()
        }

        val location = try {
            withTimeout(12_000L) {
                fetchOneShotLocation(manager, enabledProviders)
            }
        } catch (e: UserLocationException) {
            throw e
        } catch (_: kotlinx.coroutines.TimeoutCancellationException) {
            // Fall back to fresh last-known location if available
            val fallback = enabledProviders.mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }
                .maxByOrNull { it.time }
            fallback ?: throw UserLocationException.Timeout()
        } catch (e: Exception) {
            throw UserLocationException.Failed(e.message ?: "Location failed")
        }

        val regionName = reverseGeocode(location)
        val accuracy = if (location.hasAccuracy()) location.accuracy.toDouble() else null
        return UserLocationSnapshot(
            latitude = location.latitude,
            longitude = location.longitude,
            regionName = regionName,
            source = UserLocationSource.DEVICE_GPS,
            ipAddress = null,
            isp = null,
            accuracyMeters = accuracy,
            updatedAtMillis = System.currentTimeMillis()
        )
    }

    @SuppressLint("MissingPermission")
    private suspend fun fetchOneShotLocation(
        manager: LocationManager,
        providers: List<String>
    ): Location = withContext(Dispatchers.Main) {
        suspendCancellableCoroutine { cont ->
            val preferred = providers.first()
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                val signal = CancellationSignal()
                cont.invokeOnCancellation { signal.cancel() }
                try {
                    manager.getCurrentLocation(
                        preferred,
                        signal,
                        context.mainExecutor
                    ) { loc ->
                        if (!cont.isActive) return@getCurrentLocation
                        if (loc != null) {
                            cont.resume(loc)
                        } else {
                            val last = providers.mapNotNull { runCatching { manager.getLastKnownLocation(it) }.getOrNull() }
                                .maxByOrNull { it.time }
                            if (last != null) {
                                cont.resume(last)
                            } else {
                                cont.resumeWithException(UserLocationException.Timeout())
                            }
                        }
                    }
                } catch (e: Exception) {
                    if (cont.isActive) {
                        cont.resumeWithException(UserLocationException.Failed(e.message ?: "Error"))
                    }
                }
            } else {
                val listener = object : LocationListener {
                    override fun onLocationChanged(loc: Location) {
                        manager.removeUpdates(this)
                        if (cont.isActive) cont.resume(loc)
                    }

                    @Deprecated("Deprecated in Android API")
                    override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) = Unit
                    override fun onProviderEnabled(provider: String) = Unit
                    override fun onProviderDisabled(provider: String) = Unit
                }
                cont.invokeOnCancellation { manager.removeUpdates(listener) }
                try {
                    @Suppress("DEPRECATION")
                    manager.requestSingleUpdate(preferred, listener, Looper.getMainLooper())
                } catch (e: Exception) {
                    manager.removeUpdates(listener)
                    if (cont.isActive) {
                        cont.resumeWithException(UserLocationException.Failed(e.message ?: "Error"))
                    }
                }
            }
        }
    }

    private suspend fun reverseGeocode(location: Location): String = withContext(Dispatchers.IO) {
        if (!Geocoder.isPresent()) return@withContext L10n.tr("location.source.gps")
        try {
            val geocoder = Geocoder(context, L10n.currentLanguage.effectiveLocale)
            @Suppress("DEPRECATION")
            val addresses = geocoder.getFromLocation(location.latitude, location.longitude, 1)
            val place = addresses?.firstOrNull()
            if (place != null) {
                return@withContext UserLocationSnapshot.formatPlacemarkRegion(
                    city = place.locality ?: place.subAdminArea,
                    administrativeArea = place.adminArea,
                    country = place.countryName,
                    isoCountryCode = place.countryCode
                )
            }
        } catch (_: Exception) {
            // Silent fallback when offline or rate-limited
        }
        L10n.tr("location.source.gps")
    }
}
