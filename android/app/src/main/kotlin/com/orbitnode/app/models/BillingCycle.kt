package com.orbitnode.app.models

import com.orbitnode.app.services.L10n
import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.descriptors.SerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder
import java.util.Locale
import kotlin.math.abs

@Serializable(with = BillingCycleSerializer::class)
enum class BillingCycle(val rawValue: String) {
    MONTHLY("月付"),
    QUARTERLY("季付"),
    YEARLY("年付"),
    PAY_AS_YOU_GO("按量计费"),
    FREE_TIER("免费额度");

    val displayName: String
        get() = when (this) {
            MONTHLY -> L10n.tr("cycle.monthly")
            QUARTERLY -> L10n.tr("cycle.quarterly")
            YEARLY -> L10n.tr("cycle.yearly")
            PAY_AS_YOU_GO -> L10n.tr("cycle.payg")
            FREE_TIER -> L10n.tr("cycle.free")
        }

    val unitSuffix: String
        get() = when (this) {
            MONTHLY -> L10n.tr("cycle.unit.monthly")
            QUARTERLY -> L10n.tr("cycle.unit.quarterly")
            YEARLY -> L10n.tr("cycle.unit.yearly")
            PAY_AS_YOU_GO -> L10n.tr("cycle.unit.payg")
            FREE_TIER -> ""
        }

    companion object {
        fun parseFlexible(value: String): BillingCycle {
            return when (value.trim().lowercase(Locale.ROOT)) {
                "月付", "monthly", "month", "mo", "每月" -> MONTHLY
                "季付", "quarterly", "quarter", "每季" -> QUARTERLY
                "年付", "yearly", "annual", "annually", "year", "yr", "每年" -> YEARLY
                "按量", "按量计费", "payg", "payasyougo", "pay-as-you-go", "hourly" -> PAY_AS_YOU_GO
                "免费", "免费额度", "free", "freetier", "free tier", "free_tier" -> FREE_TIER
                else -> MONTHLY
            }
        }
    }
}

object BillingCycleSerializer : KSerializer<BillingCycle> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("BillingCycle", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: BillingCycle) {
        encoder.encodeString(value.rawValue)
    }

    override fun deserialize(decoder: Decoder): BillingCycle {
        return BillingCycle.parseFlexible(decoder.decodeString())
    }
}

@Serializable(with = BillingCurrencySerializer::class)
enum class BillingCurrency(val rawValue: String) {
    USD("USD"),
    CNY("CNY"),
    EUR("EUR"),
    GBP("GBP"),
    JPY("JPY"),
    HKD("HKD");

    val symbol: String
        get() = when (this) {
            USD -> "$"
            CNY -> "¥"
            EUR -> "€"
            GBP -> "£"
            JPY -> "JP¥"
            HKD -> "HK$"
        }

    val displayLabel: String
        get() = "$symbol $rawValue"

    companion object {
        fun parseFlexible(value: String): BillingCurrency {
            return when (value.trim().uppercase(Locale.ROOT)) {
                "USD", "$", "美元" -> USD
                "CNY", "RMB", "¥", "￥", "人民币" -> CNY
                "EUR", "€", "欧元" -> EUR
                "GBP", "£", "英镑" -> GBP
                "JPY", "日元" -> JPY
                "HKD", "HK$", "港币" -> HKD
                else -> USD
            }
        }
    }
}

object BillingCurrencySerializer : KSerializer<BillingCurrency> {
    override val descriptor: SerialDescriptor =
        PrimitiveSerialDescriptor("BillingCurrency", PrimitiveKind.STRING)

    override fun serialize(encoder: Encoder, value: BillingCurrency) {
        encoder.encodeString(value.rawValue)
    }

    override fun deserialize(decoder: Decoder): BillingCurrency {
        return BillingCurrency.parseFlexible(decoder.decodeString())
    }
}

object CurrencyFormatting {
    fun format(amount: Double, currencyCode: String): String {
        val code = currencyCode.uppercase(Locale.ROOT)
        val symbol = when (code) {
            "USD" -> "$"
            "CNY", "RMB" -> "¥"
            "EUR" -> "€"
            "GBP" -> "£"
            "JPY" -> "JP¥"
            "HKD" -> "HK$"
            else -> "$code "
        }
        val sign = if (amount < 0) "-" else ""
        return String.format(Locale.US, "%s%s%.2f", sign, symbol, abs(amount))
    }
}
