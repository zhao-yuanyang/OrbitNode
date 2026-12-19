package com.orbitnode.app.models

import com.orbitnode.app.services.L10n
import kotlinx.serialization.KSerializer
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.util.Locale
import java.util.UUID
import kotlin.math.abs

@Serializable
data class ServerNode(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val provider: CloudProvider = CloudProvider.OTHER,
    val regionName: String = "",
    val latitude: Double,
    val longitude: Double,
    val ipAddress: String,
    val port: Int = 22,
    val cpuCores: Int = 1,
    val memoryGB: Double = 1.0,
    val diskGB: Int = 20,
    val monthlyTrafficGB: Int? = null,
    val price: Double = 0.0,
    val currency: BillingCurrency = BillingCurrency.USD,
    val billingCycle: BillingCycle = BillingCycle.MONTHLY,
    @SerialName("renewalDate")
    @Serializable(with = FlexibleDateMillisSerializer::class)
    val renewalDateMillis: Long? = null,
    val notes: String = "",
    val isSample: Boolean = false
) {
    val localizedRegionName: String
        get() = RegionPreset.localizeRegionName(
            regionName.ifBlank { L10n.tr("editor.custom_location") }
        )

    val localizedNotes: String
        get() = ServerNotesLocalizer.localize(notes)

    val endpointDisplay: String
        get() = "$ipAddress:$port"

    val formattedCoordinate: String
        get() {
            val latDir = if (latitude >= 0) "N" else "S"
            val lonDir = if (longitude >= 0) "E" else "W"
            return String.format(Locale.US, "%.2f°%s  %.2f°%s", abs(latitude), latDir, abs(longitude), lonDir)
        }

    val formattedMemory: String
        get() = if (memoryGB % 1.0 == 0.0) {
            "${memoryGB.toInt()} GB"
        } else {
            String.format(Locale.US, "%.1f GB", memoryGB)
        }

    val formattedPrice: String
        get() {
            if (billingCycle == BillingCycle.FREE_TIER || price <= 0.0) {
                return L10n.tr("cycle.free")
            }
            val priceText = if (price % 1.0 == 0.0) {
                "${price.toInt()}"
            } else {
                String.format(Locale.US, "%.2f", price)
            }
            return "${currency.symbol}$priceText${billingCycle.unitSuffix}"
        }

    fun daysUntilRenewal(
        referenceMillis: Long = System.currentTimeMillis(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): Int? {
        val renewal = renewalDateMillis ?: return null
        val startOfToday = Instant.ofEpochMilli(referenceMillis).atZone(zoneId).toLocalDate()
        val startOfRenewal = Instant.ofEpochMilli(renewal).atZone(zoneId).toLocalDate()
        return ChronoUnit.DAYS.between(startOfToday, startOfRenewal).toInt()
    }

    fun isRenewalExpiringSoon(
        referenceMillis: Long = System.currentTimeMillis(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): Boolean {
        val days = daysUntilRenewal(referenceMillis, zoneId) ?: return false
        return days <= 7
    }

    fun renewalCountdownText(
        referenceMillis: Long = System.currentTimeMillis(),
        zoneId: ZoneId = ZoneId.systemDefault()
    ): String? {
        val days = daysUntilRenewal(referenceMillis, zoneId) ?: return null
        return when {
            days < 0 -> L10n.tr("renewal.overdue", abs(days))
            days == 0 -> L10n.tr("renewal.today")
            else -> L10n.tr("renewal.remaining", days)
        }
    }
}

object FlexibleDateMillisSerializer : KSerializer<Long?> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("FlexibleDateMillis", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: Long?) {
        if (value == null) {
            encoder.encodeString("")
        } else {
            encoder.encodeString(DateTimeFormatter.ISO_INSTANT.format(Instant.ofEpochMilli(value)))
        }
    }

    override fun deserialize(decoder: Decoder): Long? {
        val raw = decoder.decodeString()
        return ServerDateParser.parse(raw)
    }
}

object ServerDateParser {
    private val utcMinuteFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm'Z'", Locale.US)
    private val utcSecondFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss'Z'", Locale.US)
    private val dateSlashFormatter = DateTimeFormatter.ofPattern("yyyy/MM/dd", Locale.US)
    private val dateTimeSpaceFormatter = DateTimeFormatter.ofPattern("yyyy-MM-dd HH:mm:ss", Locale.US)

    fun parse(string: String?): Long? {
        val trimmed = string?.trim() ?: return null
        if (trimmed.isEmpty()) return null

        // Epoch numeric fallback
        trimmed.toLongOrNull()?.let { numeric ->
            return if (numeric > 10_000_000_000L) numeric else numeric * 1000L
        }

        // Standard ISO-8601 instant / offset datetime (with or without fractional seconds)
        runCatching { return Instant.parse(trimmed).toEpochMilli() }
        runCatching { return OffsetDateTime.parse(trimmed).toInstant().toEpochMilli() }

        // Aliyun ECS/SWAS format without seconds ("2026-12-20T16:00Z")
        runCatching {
            val ldt = LocalDateTime.parse(trimmed, utcMinuteFormatter)
            return ldt.toInstant(ZoneOffset.UTC).toEpochMilli()
        }
        runCatching {
            val ldt = LocalDateTime.parse(trimmed, utcSecondFormatter)
            return ldt.toInstant(ZoneOffset.UTC).toEpochMilli()
        }

        // Local date formats ("yyyy-MM-dd", "yyyy/MM/dd", "yyyy-MM-dd HH:mm:ss")
        runCatching {
            val ld = LocalDate.parse(trimmed, DateTimeFormatter.ISO_LOCAL_DATE)
            return ld.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
        }
        runCatching {
            val ld = LocalDate.parse(trimmed, dateSlashFormatter)
            return ld.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli()
        }
        runCatching {
            val ldt = LocalDateTime.parse(trimmed, dateTimeSpaceFormatter)
            return ldt.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
        }

        return null
    }
}

object ServerNotesLocalizer {
    enum class Field(val zhLabel: String, val enLabel: String) {
        PROJECT("项目", "Project"),
        ZONE("可用区", "Zone"),
        REGION("区域", "Region"),
        MACHINE("机型", "Machine"),
        SPEC("规格", "Spec"),
        OS("系统", "OS"),
        IMAGE("镜像", "Image"),
        PLAN("套餐", "Plan"),
        STATUS("状态", "Status"),
        TAGS("标签", "Tags"),
        PRIVATE_IP_ONLY("仅内网 IP", "Private IP only")
    }

    fun field(field: Field, value: String, english: Boolean = L10n.isEnglish): String =
        if (english) "${field.enLabel}: $value" else "${field.zhLabel}：$value"

    private val sampleNotePairs = listOf(
        "示例节点（北美洲）：GCP Always Free e2-micro，部署轻量级个人博客与监控探针。" to
            "Sample node (North America): GCP Always Free e2-micro running a lightweight personal blog and monitoring probe.",
        "示例节点（亚洲）：轻量应用服务器，运行 Docker Compose、Nginx 反向代理与个人 API 网关。" to
            "Sample node (Asia): Simple Application Server running Docker Compose, Nginx reverse proxy, and personal API gateway.",
        "示例节点（欧洲）：AWS Lightsail 实例，用于欧洲区自动化爬虫与 PostgreSQL 备份。" to
            "Sample node (Europe): AWS Lightsail instance for EU automation jobs and PostgreSQL backups.",
        "示例节点（大洋洲）：使用 RFC 5737 保留地址用于演示测速超时/离线状态。" to
            "Sample node (Oceania): Uses an RFC 5737 documentation IP to demonstrate timeout/offline probe states."
    )

    private val zhToEnPrefixes = listOf(
        listOf("项目：", "项目:") to "Project",
        listOf("可用区：", "可用区:") to "Zone",
        listOf("区域：", "区域:", "地域：", "地域:") to "Region",
        listOf("机型：", "机型:") to "Machine",
        listOf("规格：", "规格:") to "Spec",
        listOf("系统：", "系统:") to "OS",
        listOf("镜像：", "镜像:") to "Image",
        listOf("套餐：", "套餐:") to "Plan",
        listOf("状态：", "状态:") to "Status",
        listOf("标签：", "标签:") to "Tags",
        listOf("仅内网 IP：", "仅内网 IP:", "仅内网IP：", "仅内网IP:") to "Private IP only"
    )

    private val enToZhPrefixes = listOf(
        listOf("Project:") to "项目",
        listOf("Zone:") to "可用区",
        listOf("Region:") to "区域",
        listOf("Machine:", "Type:") to "机型",
        listOf("Spec:", "Size:") to "规格",
        listOf("OS:") to "系统",
        listOf("Image:", "Blueprint:") to "镜像",
        listOf("Plan:", "Bundle:") to "套餐",
        listOf("Status:") to "状态",
        listOf("Tags:", "Labels:") to "标签",
        listOf("Private IP only:") to "仅内网 IP"
    )

    fun localize(raw: String, english: Boolean = L10n.isEnglish): String {
        val trimmed = raw.trim()
        if (trimmed.isEmpty()) return raw

        for ((zh, en) in sampleNotePairs) {
            if (english && trimmed == zh) return en
            if (!english && trimmed == en) return zh
        }

        return raw.split("\n").joinToString("\n") { line ->
            line.split(" | ").joinToString(" | ") { segment ->
                translateSegment(segment, english)
            }
        }
    }

    private fun translateSegment(segment: String, english: Boolean): String {
        val trimmed = segment.trim()
        if (english) {
            for ((prefixes, enLabel) in zhToEnPrefixes) {
                for (prefix in prefixes) {
                    if (trimmed.startsWith(prefix)) {
                        val value = trimmed.removePrefix(prefix).trim()
                        return "$enLabel: $value"
                    }
                }
            }
        } else {
            for ((prefixes, zhLabel) in enToZhPrefixes) {
                for (prefix in prefixes) {
                    if (trimmed.startsWith(prefix, ignoreCase = true)) {
                        val value = trimmed.substring(prefix.length).trim()
                        return "$zhLabel：$value"
                    }
                }
            }
        }
        return segment
    }
}
