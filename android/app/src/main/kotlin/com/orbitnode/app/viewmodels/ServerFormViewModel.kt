package com.orbitnode.app.viewmodels

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.orbitnode.app.models.BillingCurrency
import com.orbitnode.app.models.BillingCycle
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.models.RegionPreset
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.IPGeoLocating
import com.orbitnode.app.services.IPGeoLocationException
import com.orbitnode.app.services.IPGeoLocationService
import com.orbitnode.app.services.L10n
import java.time.Instant
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.UUID

enum class ServerFormValidationError(val messageKey: String) {
    EMPTY_NAME("form.err.empty_name"),
    EMPTY_IP("form.err.empty_ip"),
    INVALID_PORT("form.err.invalid_port"),
    INVALID_LATITUDE("form.err.invalid_lat"),
    INVALID_LONGITUDE("form.err.invalid_lon"),
    INVALID_MEMORY("form.err.invalid_mem"),
    INVALID_DISK("form.err.invalid_disk"),
    INVALID_TRAFFIC("form.err.invalid_traffic"),
    INVALID_PRICE("form.err.invalid_price");

    val localizedMessage: String get() = L10n.tr(messageKey)
}

sealed class FormBuildResult {
    data class Success(val node: ServerNode) : FormBuildResult()
    data class Failure(val error: ServerFormValidationError) : FormBuildResult()
}

class ServerFormViewModel(
    server: ServerNode? = null,
    private val geoLocator: IPGeoLocating = IPGeoLocationService(),
    private val onLocationActivity: (Boolean) -> Unit = {}
) {
    val editingId: String? = server?.id
    val originalIsSample: Boolean = server?.isSample ?: false

    private val defaultNextMonthMillis: Long = Instant.now()
        .atZone(ZoneId.systemDefault())
        .plus(30, ChronoUnit.DAYS)
        .toInstant()
        .toEpochMilli()

    var name by mutableStateOf(server?.name ?: "")
    var provider by mutableStateOf(server?.provider ?: CloudProvider.AWS)
    var regionName by mutableStateOf(server?.localizedRegionName ?: "")
    var latitudeText by mutableStateOf(server?.let { String.format(Locale.US, "%.4f", it.latitude) } ?: "")
    var longitudeText by mutableStateOf(server?.let { String.format(Locale.US, "%.4f", it.longitude) } ?: "")

    var ipAddress by mutableStateOf(server?.ipAddress ?: "")
    var portText by mutableStateOf(server?.port?.toString() ?: "22")

    var cpuCores by mutableIntStateOf(server?.cpuCores ?: 2)
    var memoryGBText by mutableStateOf(
        if (server == null) "2"
        else if (server.memoryGB % 1.0 == 0.0) "${server.memoryGB.toInt()}"
        else String.format(Locale.US, "%.1f", server.memoryGB)
    )
    var diskGBText by mutableStateOf(server?.diskGB?.toString() ?: "40")
    var hasTrafficLimit by mutableStateOf(if (server == null) true else server.monthlyTrafficGB != null)
    var monthlyTrafficGBText by mutableStateOf(server?.monthlyTrafficGB?.toString() ?: "1000")

    var billingCycle by mutableStateOf(server?.billingCycle ?: BillingCycle.MONTHLY)
    var currency by mutableStateOf(server?.currency ?: BillingCurrency.USD)
    var priceText by mutableStateOf(
        if (server == null) "5"
        else if (server.price == 0.0) "0"
        else if (server.price % 1.0 == 0.0) "${server.price.toInt()}"
        else String.format(Locale.US, "%.2f", server.price)
    )
    var hasRenewalDate by mutableStateOf(if (server == null) true else server.renewalDateMillis != null)
    var renewalDateMillis by mutableLongStateOf(server?.renewalDateMillis ?: defaultNextMonthMillis)

    var notes by mutableStateOf(server?.localizedNotes ?: "")
    var validationMessage by mutableStateOf<String?>(null)
    var isLocatingByIP by mutableStateOf(false)
        private set
    var geoStatusMessage by mutableStateOf<String?>(null)
    var geoErrorMessage by mutableStateOf<String?>(null)

    val isEditing: Boolean get() = editingId != null

    val hasCoordinatesFilled: Boolean
        get() = latitudeText.trim().isNotEmpty() && longitudeText.trim().isNotEmpty()

    fun applyPreset(preset: RegionPreset) {
        regionName = preset.localizedDisplayName
        latitudeText = String.format(Locale.US, "%.4f", preset.latitude)
        longitudeText = String.format(Locale.US, "%.4f", preset.longitude)
        preset.providerHint?.let { provider = it }
        geoErrorMessage = null
        geoStatusMessage = L10n.tr("editor.preset_applied", preset.localizedDisplayName)
    }

    suspend fun locateFromIPAddress(): Boolean {
        val host = ipAddress.trim()
        if (host.isEmpty()) {
            geoErrorMessage = IPGeoLocationException.EmptyHost().message
            geoStatusMessage = null
            return false
        }

        isLocatingByIP = true
        onLocationActivity(true)
        geoErrorMessage = null
        geoStatusMessage = null
        return try {
            val geo = geoLocator.locate(host)
            val localizedRegion = RegionPreset.localizeRegionName(geo.displayRegionName)
            latitudeText = String.format(Locale.US, "%.4f", geo.latitude)
            longitudeText = String.format(Locale.US, "%.4f", geo.longitude)
            regionName = localizedRegion
            val ispSuffix = geo.isp?.let { " · $it" }.orEmpty()
            geoStatusMessage = L10n.tr("editor.geo_located", "$localizedRegion$ispSuffix")
            true
        } catch (e: Exception) {
            geoErrorMessage = e.message
            false
        } finally {
            isLocatingByIP = false
            onLocationActivity(false)
        }
    }

    fun buildServerNode(): FormBuildResult {
        val trimmedName = name.trim()
        if (trimmedName.isEmpty()) return FormBuildResult.Failure(ServerFormValidationError.EMPTY_NAME)

        val trimmedIP = ipAddress.trim()
        if (trimmedIP.isEmpty()) return FormBuildResult.Failure(ServerFormValidationError.EMPTY_IP)

        val port = portText.trim().toIntOrNull()
        if (port == null || port !in 1..65535) return FormBuildResult.Failure(ServerFormValidationError.INVALID_PORT)

        val lat = latitudeText.trim().toDoubleOrNull()
        if (lat == null || lat !in -90.0..90.0) return FormBuildResult.Failure(ServerFormValidationError.INVALID_LATITUDE)

        val lon = longitudeText.trim().toDoubleOrNull()
        if (lon == null || lon !in -180.0..180.0) return FormBuildResult.Failure(ServerFormValidationError.INVALID_LONGITUDE)

        val memGB = memoryGBText.trim().toDoubleOrNull()
        if (memGB == null || memGB <= 0.0) return FormBuildResult.Failure(ServerFormValidationError.INVALID_MEMORY)

        val diskGB = diskGBText.trim().toIntOrNull()
        if (diskGB == null || diskGB <= 0) return FormBuildResult.Failure(ServerFormValidationError.INVALID_DISK)

        val trafficGB: Int? = if (hasTrafficLimit) {
            val parsed = monthlyTrafficGBText.trim().toIntOrNull()
            if (parsed == null || parsed <= 0) return FormBuildResult.Failure(ServerFormValidationError.INVALID_TRAFFIC)
            parsed
        } else {
            null
        }

        val price: Double = if (billingCycle == BillingCycle.FREE_TIER) {
            0.0
        } else {
            val parsed = priceText.trim().toDoubleOrNull()
            if (parsed == null || parsed < 0.0) return FormBuildResult.Failure(ServerFormValidationError.INVALID_PRICE)
            parsed
        }

        val trimmedRegion = regionName.trim()
        val node = ServerNode(
            id = editingId ?: UUID.randomUUID().toString(),
            name = trimmedName,
            provider = provider,
            regionName = trimmedRegion.ifEmpty { L10n.tr("editor.custom_location") },
            latitude = lat,
            longitude = lon,
            ipAddress = trimmedIP,
            port = port,
            cpuCores = maxOf(1, cpuCores),
            memoryGB = memGB,
            diskGB = diskGB,
            monthlyTrafficGB = trafficGB,
            price = price,
            currency = currency,
            billingCycle = billingCycle,
            renewalDateMillis = if (hasRenewalDate) renewalDateMillis else null,
            notes = notes.trim(),
            isSample = if (editingId != null) false else originalIsSample
        )
        return FormBuildResult.Success(node)
    }
}
