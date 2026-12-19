package com.orbitnode.app.models

import androidx.compose.ui.graphics.Color
import com.orbitnode.app.services.L10n
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.util.Locale

@Serializable(with = CloudProviderSerializer::class)
enum class CloudProvider(val rawValue: String) {
    AWS("AWS"),
    GCP("GCP"),
    AZURE("Azure"),
    ALIYUN("阿里云"),
    DIGITAL_OCEAN("DigitalOcean"),
    VULTR("Vultr"),
    OTHER("其他");

    val displayName: String
        get() = when (this) {
            GCP -> "GCP"
            AZURE -> "Azure"
            DIGITAL_OCEAN -> "DigitalOcean"
            AWS -> "AWS"
            VULTR -> "Vultr"
            ALIYUN -> L10n.tr("provider.aliyun")
            OTHER -> L10n.tr("provider.other")
        }

    val shortCode: String
        get() = when (this) {
            GCP -> "GCP"
            AZURE -> "Azure"
            DIGITAL_OCEAN -> "DO"
            AWS -> "AWS"
            VULTR -> "VULTR"
            ALIYUN -> if (L10n.isEnglish) "Aliyun" else "阿里云"
            OTHER -> "VPS"
        }

    val tintColor: Color
        get() = when (this) {
            GCP -> Color(0.49f, 0.70f, 1.00f)
            AZURE -> Color(0.08f, 0.65f, 1.00f)
            DIGITAL_OCEAN -> Color(0.32f, 0.80f, 1.00f)
            AWS -> Color(1.00f, 0.74f, 0.31f)
            VULTR -> Color(0.54f, 0.57f, 1.00f)
            ALIYUN -> Color(1.00f, 0.56f, 0.32f)
            OTHER -> Color(0.66f, 0.48f, 0.98f)
        }

    companion object {
        val integratedProviders: List<CloudProvider> = listOf(
            AWS, GCP, AZURE, ALIYUN, DIGITAL_OCEAN, VULTR
        )

        fun parseFlexible(value: String): CloudProvider {
            return when (value.trim().lowercase(Locale.ROOT)) {
                "gcp", "google", "google cloud", "google cloud platform" -> GCP
                "azure", "microsoft azure", "ms azure", "azure global", "azure china",
                "azurecn", "21vianet", "世纪互联", "微软云", "微软" -> AZURE
                "digitalocean", "digital ocean", "do", "droplet" -> DIGITAL_OCEAN
                "aws", "amazon", "amazon web services", "lightsail", "ec2" -> AWS
                "vultr" -> VULTR
                "阿里云", "aliyun", "alibaba", "alibaba cloud", "alicloud" -> ALIYUN
                else -> OTHER
            }
        }
    }
}

object CloudProviderSerializer : KSerializer<CloudProvider> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("CloudProvider", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: CloudProvider) {
        encoder.encodeString(value.rawValue)
    }

    override fun deserialize(decoder: Decoder): CloudProvider {
        return CloudProvider.parseFlexible(decoder.decodeString())
    }
}
