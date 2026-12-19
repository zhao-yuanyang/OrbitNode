package com.orbitnode.app.models

import com.orbitnode.app.services.L10n
import java.util.Locale

data class ResolvedRegionCoord(
    val regionName: String,
    val latitude: Double,
    val longitude: Double
)

data class RegionPreset(
    val id: String,
    val displayName: String,
    val city: String,
    val continent: String,
    val providerHint: CloudProvider?,
    val latitude: Double,
    val longitude: Double
) {
    val localizedDisplayName: String
        get() = if (!L10n.isEnglish) displayName else englishNames[id]?.first ?: displayName

    val localizedCity: String
        get() = if (!L10n.isEnglish) city else englishNames[id]?.second ?: city

    val localizedContinent: String
        get() = when (continent) {
            "亚洲" -> L10n.tr("continent.asia")
            "北美洲" -> L10n.tr("continent.north_america")
            "欧洲" -> L10n.tr("continent.europe")
            "大洋洲" -> L10n.tr("continent.oceania")
            "南美洲" -> L10n.tr("continent.south_america")
            "非洲" -> L10n.tr("continent.africa")
            else -> continent
        }

    private data class BilingualRegionEntry(
        val zh: String,
        val en: String,
        val latitude: Double,
        val longitude: Double
    ) {
        val localizedName: String get() = if (L10n.isEnglish) en else zh
    }

    companion object {
        private val englishNames: Map<String, Pair<String, String>> = mapOf(
            "aws-us-east-1" to ("AWS us-east-1 N. Virginia" to "Virginia, USA"),
            "aws-us-west-2" to ("AWS us-west-2 Oregon" to "Oregon, USA"),
            "aws-ap-northeast-1" to ("AWS ap-northeast-1 Tokyo" to "Tokyo, Japan"),
            "aws-ap-southeast-1" to ("AWS ap-southeast-1 Singapore" to "Singapore"),
            "aws-eu-central-1" to ("AWS eu-central-1 Frankfurt" to "Frankfurt, Germany"),
            "aws-eu-west-2" to ("AWS eu-west-2 London" to "London, UK"),
            "gcp-us-west1" to ("GCP us-west1 Oregon" to "The Dalles, Oregon"),
            "gcp-us-central1" to ("GCP us-central1 Iowa" to "Council Bluffs, Iowa"),
            "gcp-us-east1" to ("GCP us-east1 South Carolina" to "Moncks Corner, SC"),
            "gcp-asia-east1" to ("GCP asia-east1 Taiwan" to "Changhua, Taiwan"),
            "gcp-asia-northeast1" to ("GCP asia-northeast1 Tokyo" to "Tokyo, Japan"),
            "gcp-asia-southeast1" to ("GCP asia-southeast1 Singapore" to "Singapore"),
            "gcp-europe-west3" to ("GCP europe-west3 Frankfurt" to "Frankfurt, Germany"),
            "azure-eastus" to ("Azure East US Virginia" to "Virginia, USA"),
            "azure-westus2" to ("Azure West US 2 Washington" to "Washington, USA"),
            "azure-eastasia" to ("Azure East Asia Hong Kong" to "Hong Kong"),
            "azure-southeastasia" to ("Azure Southeast Asia Singapore" to "Singapore"),
            "azure-japaneast" to ("Azure Japan East Tokyo" to "Tokyo, Japan"),
            "azure-westeurope" to ("Azure West Europe Netherlands" to "Amsterdam, Netherlands"),
            "azure-chinaeast2" to ("Azure China East 2 Shanghai (21Vianet)" to "Shanghai, China"),
            "azure-chinanorth3" to ("Azure China North 3 Hebei (21Vianet)" to "Hebei, China"),
            "aliyun-hk" to ("Alibaba Cloud Hong Kong" to "Hong Kong"),
            "aliyun-sg" to ("Alibaba Cloud Singapore" to "Singapore"),
            "aliyun-hz" to ("Alibaba Cloud Hangzhou" to "Hangzhou, China"),
            "aliyun-sh" to ("Alibaba Cloud Shanghai" to "Shanghai, China"),
            "aliyun-bj" to ("Alibaba Cloud Beijing" to "Beijing, China"),
            "aliyun-sz" to ("Alibaba Cloud Shenzhen" to "Shenzhen, China"),
            "aliyun-sv" to ("Alibaba Cloud Silicon Valley" to "San Jose, USA"),
            "do-nyc3" to ("DigitalOcean NYC3 New York" to "New York, USA"),
            "do-sfo3" to ("DigitalOcean SFO3 San Francisco" to "San Francisco, USA"),
            "do-tor1" to ("DigitalOcean TOR1 Toronto" to "Toronto, Canada"),
            "do-sgp1" to ("DigitalOcean SGP1 Singapore" to "Singapore"),
            "do-blr1" to ("DigitalOcean BLR1 Bangalore" to "Bangalore, India"),
            "do-lon1" to ("DigitalOcean LON1 London" to "London, UK"),
            "do-fra1" to ("DigitalOcean FRA1 Frankfurt" to "Frankfurt, Germany"),
            "do-ams3" to ("DigitalOcean AMS3 Amsterdam" to "Amsterdam, Netherlands"),
            "do-syd1" to ("DigitalOcean SYD1 Sydney" to "Sydney, Australia"),
            "do-atl1" to ("DigitalOcean ATL1 Atlanta" to "Atlanta, USA"),
            "global-la" to ("US West · Los Angeles" to "Los Angeles, USA"),
            "global-sj" to ("US West · San Jose" to "San Jose, USA"),
            "global-sea" to ("US West · Seattle" to "Seattle, USA"),
            "global-ny" to ("US East · New York / NJ" to "New York, USA"),
            "global-tokyo" to ("Tokyo" to "Tokyo, Japan"),
            "global-osaka" to ("Osaka" to "Osaka, Japan"),
            "global-seoul" to ("Seoul" to "Seoul, South Korea"),
            "global-hk" to ("Hong Kong" to "Hong Kong"),
            "global-sg" to ("Singapore" to "Singapore"),
            "global-fra" to ("Frankfurt" to "Frankfurt, Germany"),
            "global-lon" to ("London" to "London, UK"),
            "global-ams" to ("Amsterdam" to "Amsterdam, Netherlands"),
            "global-syd" to ("Sydney" to "Sydney, Australia"),
            "global-gru" to ("São Paulo" to "São Paulo, Brazil"),
            "global-jnb" to ("Johannesburg" to "Johannesburg, South Africa")
        )

        val allPresets: List<RegionPreset> = listOf(
            // AWS
            RegionPreset("aws-us-east-1", "AWS us-east-1 弗吉尼亚", "美国弗吉尼亚", "北美洲", CloudProvider.AWS, 39.0438, -77.4874),
            RegionPreset("aws-us-west-2", "AWS us-west-2 俄勒冈", "美国俄勒冈", "北美洲", CloudProvider.AWS, 45.8400, -119.7000),
            RegionPreset("aws-ap-northeast-1", "AWS ap-northeast-1 东京", "日本东京", "亚洲", CloudProvider.AWS, 35.6895, 139.6917),
            RegionPreset("aws-ap-southeast-1", "AWS ap-southeast-1 新加坡", "新加坡", "亚洲", CloudProvider.AWS, 1.2897, 103.8501),
            RegionPreset("aws-eu-central-1", "AWS eu-central-1 法兰克福", "德国法兰克福", "欧洲", CloudProvider.AWS, 50.1109, 8.6821),
            RegionPreset("aws-eu-west-2", "AWS eu-west-2 伦敦", "英国伦敦", "欧洲", CloudProvider.AWS, 51.5074, -0.1278),

            // GCP
            RegionPreset("gcp-us-west1", "GCP us-west1 俄勒冈", "俄勒冈 · The Dalles", "北美洲", CloudProvider.GCP, 45.5946, -121.1787),
            RegionPreset("gcp-us-central1", "GCP us-central1 爱荷华", "爱荷华 · Council Bluffs", "北美洲", CloudProvider.GCP, 41.2619, -95.8608),
            RegionPreset("gcp-us-east1", "GCP us-east1 南卡罗来纳", "南卡罗来纳 · Moncks Corner", "北美洲", CloudProvider.GCP, 33.1960, -80.0131),
            RegionPreset("gcp-asia-east1", "GCP asia-east1 台湾彰化", "台湾彰化", "亚洲", CloudProvider.GCP, 24.0518, 120.5161),
            RegionPreset("gcp-asia-northeast1", "GCP asia-northeast1 东京", "日本东京", "亚洲", CloudProvider.GCP, 35.6762, 139.6503),
            RegionPreset("gcp-asia-southeast1", "GCP asia-southeast1 新加坡", "新加坡", "亚洲", CloudProvider.GCP, 1.3521, 103.8198),
            RegionPreset("gcp-europe-west3", "GCP europe-west3 法兰克福", "德国法兰克福", "欧洲", CloudProvider.GCP, 50.1109, 8.6821),

            // Azure
            RegionPreset("azure-eastus", "Azure East US 弗吉尼亚", "美国弗吉尼亚", "北美洲", CloudProvider.AZURE, 37.3719, -79.8164),
            RegionPreset("azure-westus2", "Azure West US 2 华盛顿", "美国华盛顿州", "北美洲", CloudProvider.AZURE, 47.2330, -119.8520),
            RegionPreset("azure-eastasia", "Azure East Asia 中国香港", "中国香港", "亚洲", CloudProvider.AZURE, 22.2670, 114.1880),
            RegionPreset("azure-southeastasia", "Azure Southeast Asia 新加坡", "新加坡", "亚洲", CloudProvider.AZURE, 1.2830, 103.8330),
            RegionPreset("azure-japaneast", "Azure Japan East 东京", "日本东京", "亚洲", CloudProvider.AZURE, 35.6800, 139.7700),
            RegionPreset("azure-westeurope", "Azure West Europe 荷兰", "荷兰阿姆斯特丹", "欧洲", CloudProvider.AZURE, 52.3667, 4.9000),
            RegionPreset("azure-chinaeast2", "Azure 中国东部 2 上海（世纪互联）", "中国上海", "亚洲", CloudProvider.AZURE, 31.2304, 121.4737),
            RegionPreset("azure-chinanorth3", "Azure 中国北部 3 河北（世纪互联）", "中国河北", "亚洲", CloudProvider.AZURE, 40.8244, 114.8875),

            // Aliyun
            RegionPreset("aliyun-hk", "阿里云 中国香港", "中国香港", "亚洲", CloudProvider.ALIYUN, 22.3193, 114.1694),
            RegionPreset("aliyun-sg", "阿里云 新加坡", "新加坡", "亚洲", CloudProvider.ALIYUN, 1.3521, 103.8198),
            RegionPreset("aliyun-hz", "阿里云 华东1 杭州", "中国杭州", "亚洲", CloudProvider.ALIYUN, 30.2741, 120.1551),
            RegionPreset("aliyun-sh", "阿里云 华东2 上海", "中国上海", "亚洲", CloudProvider.ALIYUN, 31.2304, 121.4737),
            RegionPreset("aliyun-bj", "阿里云 华北2 北京", "中国北京", "亚洲", CloudProvider.ALIYUN, 39.9042, 116.4074),
            RegionPreset("aliyun-sz", "阿里云 华南1 深圳", "中国深圳", "亚洲", CloudProvider.ALIYUN, 22.5431, 114.0579),
            RegionPreset("aliyun-sv", "阿里云 美国硅谷", "美国圣何塞", "北美洲", CloudProvider.ALIYUN, 37.3382, -121.8863),

            // DigitalOcean
            RegionPreset("do-nyc3", "DigitalOcean NYC3 纽约", "美国纽约", "北美洲", CloudProvider.DIGITAL_OCEAN, 40.7128, -74.0060),
            RegionPreset("do-sfo3", "DigitalOcean SFO3 旧金山", "美国旧金山", "北美洲", CloudProvider.DIGITAL_OCEAN, 37.7749, -122.4194),
            RegionPreset("do-tor1", "DigitalOcean TOR1 多伦多", "加拿大多伦多", "北美洲", CloudProvider.DIGITAL_OCEAN, 43.6532, -79.3832),
            RegionPreset("do-sgp1", "DigitalOcean SGP1 新加坡", "新加坡", "亚洲", CloudProvider.DIGITAL_OCEAN, 1.3521, 103.8198),
            RegionPreset("do-blr1", "DigitalOcean BLR1 班加罗尔", "印度班加罗尔", "亚洲", CloudProvider.DIGITAL_OCEAN, 12.9716, 77.5946),
            RegionPreset("do-lon1", "DigitalOcean LON1 伦敦", "英国伦敦", "欧洲", CloudProvider.DIGITAL_OCEAN, 51.5074, -0.1278),
            RegionPreset("do-fra1", "DigitalOcean FRA1 法兰克福", "德国法兰克福", "欧洲", CloudProvider.DIGITAL_OCEAN, 50.1109, 8.6821),
            RegionPreset("do-ams3", "DigitalOcean AMS3 阿姆斯特丹", "荷兰阿姆斯特丹", "欧洲", CloudProvider.DIGITAL_OCEAN, 52.3676, 4.9041),
            RegionPreset("do-syd1", "DigitalOcean SYD1 悉尼", "澳大利亚悉尼", "大洋洲", CloudProvider.DIGITAL_OCEAN, -33.8688, 151.2093),
            RegionPreset("do-atl1", "DigitalOcean ATL1 亚特兰大", "美国亚特兰大", "北美洲", CloudProvider.DIGITAL_OCEAN, 33.7490, -84.3880),

            // Global
            RegionPreset("global-la", "美西洛杉矶", "美国洛杉矶", "北美洲", CloudProvider.VULTR, 34.0522, -118.2437),
            RegionPreset("global-sj", "美西圣何塞", "美国圣何塞", "北美洲", null, 37.3382, -121.8863),
            RegionPreset("global-sea", "美西西雅图", "美国西雅图", "北美洲", null, 47.6062, -122.3321),
            RegionPreset("global-ny", "美东纽约/新泽西", "美国纽约", "北美洲", CloudProvider.VULTR, 40.7128, -74.0060),
            RegionPreset("global-tokyo", "东京", "日本东京", "亚洲", CloudProvider.VULTR, 35.6762, 139.6503),
            RegionPreset("global-osaka", "大阪", "日本大阪", "亚洲", null, 34.6937, 135.5023),
            RegionPreset("global-seoul", "首尔", "韩国首尔", "亚洲", null, 37.5665, 126.9780),
            RegionPreset("global-hk", "香港", "中国香港", "亚洲", null, 22.3193, 114.1694),
            RegionPreset("global-sg", "新加坡", "新加坡", "亚洲", null, 1.3521, 103.8198),
            RegionPreset("global-fra", "法兰克福", "德国法兰克福", "欧洲", null, 50.1109, 8.6821),
            RegionPreset("global-lon", "伦敦", "英国伦敦", "欧洲", null, 51.5074, -0.1278),
            RegionPreset("global-ams", "阿姆斯特丹", "荷兰阿姆斯特丹", "欧洲", null, 52.3676, 4.9041),
            RegionPreset("global-syd", "悉尼", "澳大利亚悉尼", "大洋洲", CloudProvider.VULTR, -33.8688, 151.2093),
            RegionPreset("global-gru", "圣保罗", "巴西圣保罗", "南美洲", null, -23.5505, -46.6333),
            RegionPreset("global-jnb", "约翰内斯堡", "南非约翰内斯堡", "非洲", null, -26.2041, 28.0473)
        )

        private val doCityByPrefix: Map<String, BilingualRegionEntry> = mapOf(
            "nyc" to BilingualRegionEntry("纽约", "New York", 40.7128, -74.0060),
            "sfo" to BilingualRegionEntry("旧金山", "San Francisco", 37.7749, -122.4194),
            "tor" to BilingualRegionEntry("多伦多", "Toronto", 43.6532, -79.3832),
            "sgp" to BilingualRegionEntry("新加坡", "Singapore", 1.3521, 103.8198),
            "blr" to BilingualRegionEntry("班加罗尔", "Bangalore", 12.9716, 77.5946),
            "lon" to BilingualRegionEntry("伦敦", "London", 51.5074, -0.1278),
            "fra" to BilingualRegionEntry("法兰克福", "Frankfurt", 50.1109, 8.6821),
            "ams" to BilingualRegionEntry("阿姆斯特丹", "Amsterdam", 52.3676, 4.9041),
            "syd" to BilingualRegionEntry("悉尼", "Sydney", -33.8688, 151.2093),
            "atl" to BilingualRegionEntry("亚特兰大", "Atlanta", 33.7490, -84.3880)
        )

        fun digitalOceanCoordinate(slug: String, fallbackName: String? = null): ResolvedRegionCoord {
            val code = slug.trim().lowercase(Locale.ROOT)
            val prefix = code.take(3)
            val upper = code.uppercase(Locale.ROOT)
            val hit = doCityByPrefix[prefix]
            if (hit != null) {
                return ResolvedRegionCoord("DigitalOcean $upper ${hit.localizedName}", hit.latitude, hit.longitude)
            }
            val label = if (!fallbackName.isNullOrBlank()) "DigitalOcean $fallbackName" else "DigitalOcean $upper"
            return ResolvedRegionCoord(label, 37.7749, -122.4194)
        }

        private val gcpRegionMap: Map<String, BilingualRegionEntry> = mapOf(
            "us-west1" to BilingualRegionEntry("GCP us-west1 俄勒冈", "GCP us-west1 Oregon", 45.5946, -121.1787),
            "us-west2" to BilingualRegionEntry("GCP us-west2 洛杉矶", "GCP us-west2 Los Angeles", 34.0522, -118.2437),
            "us-west3" to BilingualRegionEntry("GCP us-west3 盐湖城", "GCP us-west3 Salt Lake City", 40.7608, -111.8910),
            "us-west4" to BilingualRegionEntry("GCP us-west4 拉斯维加斯", "GCP us-west4 Las Vegas", 36.1699, -115.1398),
            "us-central1" to BilingualRegionEntry("GCP us-central1 爱荷华", "GCP us-central1 Iowa", 41.2619, -95.8608),
            "us-east1" to BilingualRegionEntry("GCP us-east1 南卡罗来纳", "GCP us-east1 South Carolina", 33.1960, -80.0131),
            "us-east4" to BilingualRegionEntry("GCP us-east4 北弗吉尼亚", "GCP us-east4 N. Virginia", 39.0438, -77.4874),
            "us-east5" to BilingualRegionEntry("GCP us-east5 哥伦布", "GCP us-east5 Columbus", 39.9612, -82.9988),
            "us-south1" to BilingualRegionEntry("GCP us-south1 达拉斯", "GCP us-south1 Dallas", 32.7767, -96.7970),
            "northamerica-northeast1" to BilingualRegionEntry("GCP 蒙特利尔", "GCP Montreal", 45.5017, -73.5673),
            "northamerica-northeast2" to BilingualRegionEntry("GCP 多伦多", "GCP Toronto", 43.6532, -79.3832),
            "southamerica-east1" to BilingualRegionEntry("GCP 圣保罗", "GCP São Paulo", -23.5505, -46.6333),
            "southamerica-west1" to BilingualRegionEntry("GCP 圣地亚哥", "GCP Santiago", -33.4489, -70.6693),
            "europe-west1" to BilingualRegionEntry("GCP 比利时", "GCP Belgium", 50.4542, 3.8184),
            "europe-west2" to BilingualRegionEntry("GCP 伦敦", "GCP London", 51.5074, -0.1278),
            "europe-west3" to BilingualRegionEntry("GCP 法兰克福", "GCP Frankfurt", 50.1109, 8.6821),
            "europe-west4" to BilingualRegionEntry("GCP 荷兰", "GCP Netherlands", 53.4400, 6.8350),
            "europe-west6" to BilingualRegionEntry("GCP 苏黎世", "GCP Zurich", 47.3769, 8.5417),
            "europe-west8" to BilingualRegionEntry("GCP 米兰", "GCP Milan", 45.4642, 9.1900),
            "europe-west9" to BilingualRegionEntry("GCP 巴黎", "GCP Paris", 48.8566, 2.3522),
            "europe-west10" to BilingualRegionEntry("GCP 柏林", "GCP Berlin", 52.5200, 13.4050),
            "europe-west12" to BilingualRegionEntry("GCP 都灵", "GCP Turin", 45.0703, 7.6869),
            "europe-north1" to BilingualRegionEntry("GCP 芬兰", "GCP Finland", 60.5693, 27.1878),
            "europe-central2" to BilingualRegionEntry("GCP 华沙", "GCP Warsaw", 52.2297, 21.0122),
            "europe-southwest1" to BilingualRegionEntry("GCP 马德里", "GCP Madrid", 40.4168, -3.7038),
            "asia-east1" to BilingualRegionEntry("GCP asia-east1 台湾彰化", "GCP asia-east1 Taiwan", 24.0518, 120.5161),
            "asia-east2" to BilingualRegionEntry("GCP asia-east2 香港", "GCP asia-east2 Hong Kong", 22.3193, 114.1694),
            "asia-northeast1" to BilingualRegionEntry("GCP asia-northeast1 东京", "GCP asia-northeast1 Tokyo", 35.6762, 139.6503),
            "asia-northeast2" to BilingualRegionEntry("GCP asia-northeast2 大阪", "GCP asia-northeast2 Osaka", 34.6937, 135.5023),
            "asia-northeast3" to BilingualRegionEntry("GCP asia-northeast3 首尔", "GCP asia-northeast3 Seoul", 37.5665, 126.9780),
            "asia-southeast1" to BilingualRegionEntry("GCP asia-southeast1 新加坡", "GCP asia-southeast1 Singapore", 1.3521, 103.8198),
            "asia-southeast2" to BilingualRegionEntry("GCP asia-southeast2 雅加达", "GCP asia-southeast2 Jakarta", -6.2088, 106.8456),
            "asia-south1" to BilingualRegionEntry("GCP asia-south1 孟买", "GCP asia-south1 Mumbai", 19.0760, 72.8777),
            "asia-south2" to BilingualRegionEntry("GCP asia-south2 德里", "GCP asia-south2 Delhi", 28.6139, 77.2090),
            "australia-southeast1" to BilingualRegionEntry("GCP 悉尼", "GCP Sydney", -33.8688, 151.2093),
            "australia-southeast2" to BilingualRegionEntry("GCP 墨尔本", "GCP Melbourne", -37.8136, 144.9631),
            "me-west1" to BilingualRegionEntry("GCP 特拉维夫", "GCP Tel Aviv", 32.0853, 34.7818),
            "me-central1" to BilingualRegionEntry("GCP 多哈", "GCP Doha", 25.2854, 51.5310),
            "me-central2" to BilingualRegionEntry("GCP 达曼", "GCP Dammam", 26.4207, 50.0888),
            "africa-south1" to BilingualRegionEntry("GCP 约翰内斯堡", "GCP Johannesburg", -26.2041, 28.0473)
        )

        fun gcpCoordinate(zoneOrRegion: String): ResolvedRegionCoord {
            val raw = zoneOrRegion.trim().lowercase(Locale.ROOT)
            val parts = raw.split("-")
            val region = if (parts.size >= 3 && parts.last().length == 1) {
                parts.dropLast(1).joinToString("-")
            } else {
                raw
            }
            val hit = gcpRegionMap[region]
            return if (hit != null) {
                ResolvedRegionCoord(hit.localizedName, hit.latitude, hit.longitude)
            } else {
                ResolvedRegionCoord("GCP $region", 37.4220, -122.0841)
            }
        }

        private val vultrRegionMap: Map<String, BilingualRegionEntry> = mapOf(
            "nrt" to BilingualRegionEntry("Vultr 东京 (NRT)", "Vultr Tokyo (NRT)", 35.6762, 139.6503),
            "itm" to BilingualRegionEntry("Vultr 大阪 (ITM)", "Vultr Osaka (ITM)", 34.6937, 135.5023),
            "sgp" to BilingualRegionEntry("Vultr 新加坡 (SGP)", "Vultr Singapore (SGP)", 1.3521, 103.8198),
            "icn" to BilingualRegionEntry("Vultr 首尔 (ICN)", "Vultr Seoul (ICN)", 37.5665, 126.9780),
            "bom" to BilingualRegionEntry("Vultr 孟买 (BOM)", "Vultr Mumbai (BOM)", 19.0760, 72.8777),
            "del" to BilingualRegionEntry("Vultr 德里 (DEL)", "Vultr Delhi (DEL)", 28.6139, 77.2090),
            "blr" to BilingualRegionEntry("Vultr 班加罗尔 (BLR)", "Vultr Bangalore (BLR)", 12.9716, 77.5946),
            "tlv" to BilingualRegionEntry("Vultr 特拉维夫 (TLV)", "Vultr Tel Aviv (TLV)", 32.0853, 34.7818),
            "syd" to BilingualRegionEntry("Vultr 悉尼 (SYD)", "Vultr Sydney (SYD)", -33.8688, 151.2093),
            "mel" to BilingualRegionEntry("Vultr 墨尔本 (MEL)", "Vultr Melbourne (MEL)", -37.8136, 144.9631),
            "ewr" to BilingualRegionEntry("Vultr 纽约/新泽西 (EWR)", "Vultr New York / NJ (EWR)", 40.7128, -74.0060),
            "ord" to BilingualRegionEntry("Vultr 芝加哥 (ORD)", "Vultr Chicago (ORD)", 41.8781, -87.6298),
            "dfw" to BilingualRegionEntry("Vultr 达拉斯 (DFW)", "Vultr Dallas (DFW)", 32.7767, -96.7970),
            "sea" to BilingualRegionEntry("Vultr 西雅图 (SEA)", "Vultr Seattle (SEA)", 47.6062, -122.3321),
            "lax" to BilingualRegionEntry("Vultr 洛杉矶 (LAX)", "Vultr Los Angeles (LAX)", 34.0522, -118.2437),
            "sjc" to BilingualRegionEntry("Vultr 硅谷 (SJC)", "Vultr Silicon Valley (SJC)", 37.3382, -121.8863),
            "atl" to BilingualRegionEntry("Vultr 亚特兰大 (ATL)", "Vultr Atlanta (ATL)", 33.7490, -84.3880),
            "mia" to BilingualRegionEntry("Vultr 迈阿密 (MIA)", "Vultr Miami (MIA)", 25.7617, -80.1918),
            "hnl" to BilingualRegionEntry("Vultr 檀香山 (HNL)", "Vultr Honolulu (HNL)", 21.3069, -157.8583),
            "yto" to BilingualRegionEntry("Vultr 多伦多 (YTO)", "Vultr Toronto (YTO)", 43.6532, -79.3832),
            "mex" to BilingualRegionEntry("Vultr 墨西哥城 (MEX)", "Vultr Mexico City (MEX)", 19.4326, -99.1332),
            "sao" to BilingualRegionEntry("Vultr 圣保罗 (SAO)", "Vultr São Paulo (SAO)", -23.5505, -46.6333),
            "scl" to BilingualRegionEntry("Vultr 圣地亚哥 (SCL)", "Vultr Santiago (SCL)", -33.4489, -70.6693),
            "ams" to BilingualRegionEntry("Vultr 阿姆斯特丹 (AMS)", "Vultr Amsterdam (AMS)", 52.3676, 4.9041),
            "lhr" to BilingualRegionEntry("Vultr 伦敦 (LHR)", "Vultr London (LHR)", 51.5074, -0.1278),
            "man" to BilingualRegionEntry("Vultr 曼彻斯特 (MAN)", "Vultr Manchester (MAN)", 53.4808, -2.2426),
            "fra" to BilingualRegionEntry("Vultr 法兰克福 (FRA)", "Vultr Frankfurt (FRA)", 50.1109, 8.6821),
            "cdg" to BilingualRegionEntry("Vultr 巴黎 (CDG)", "Vultr Paris (CDG)", 48.8566, 2.3522),
            "waw" to BilingualRegionEntry("Vultr 华沙 (WAW)", "Vultr Warsaw (WAW)", 52.2297, 21.0122),
            "mad" to BilingualRegionEntry("Vultr 马德里 (MAD)", "Vultr Madrid (MAD)", 40.4168, -3.7038),
            "sto" to BilingualRegionEntry("Vultr 斯德哥尔摩 (STO)", "Vultr Stockholm (STO)", 59.3293, 18.0686),
            "jnb" to BilingualRegionEntry("Vultr 约翰内斯堡 (JNB)", "Vultr Johannesburg (JNB)", -26.2041, 28.0473)
        )

        fun vultrCoordinate(code: String): ResolvedRegionCoord {
            val key = code.trim().lowercase(Locale.ROOT)
            val hit = vultrRegionMap[key]
            return if (hit != null) {
                ResolvedRegionCoord(hit.localizedName, hit.latitude, hit.longitude)
            } else {
                ResolvedRegionCoord("Vultr ${key.uppercase(Locale.ROOT)}", 40.7128, -74.0060)
            }
        }

        private val awsRegionMap: Map<String, BilingualRegionEntry> = mapOf(
            "us-east-1" to BilingualRegionEntry("AWS us-east-1 弗吉尼亚", "AWS us-east-1 N. Virginia", 39.0438, -77.4874),
            "us-east-2" to BilingualRegionEntry("AWS us-east-2 俄亥俄", "AWS us-east-2 Ohio", 39.9612, -82.9988),
            "us-west-1" to BilingualRegionEntry("AWS us-west-1 北加州", "AWS us-west-1 N. California", 37.3382, -121.8863),
            "us-west-2" to BilingualRegionEntry("AWS us-west-2 俄勒冈", "AWS us-west-2 Oregon", 45.8400, -119.7000),
            "ca-central-1" to BilingualRegionEntry("AWS 蒙特利尔", "AWS Montreal", 45.5017, -73.5673),
            "ca-west-1" to BilingualRegionEntry("AWS 卡尔加里", "AWS Calgary", 51.0447, -114.0719),
            "sa-east-1" to BilingualRegionEntry("AWS 圣保罗", "AWS São Paulo", -23.5505, -46.6333),
            "eu-west-1" to BilingualRegionEntry("AWS 爱尔兰", "AWS Ireland", 53.3498, -6.2603),
            "eu-west-2" to BilingualRegionEntry("AWS 伦敦", "AWS London", 51.5074, -0.1278),
            "eu-west-3" to BilingualRegionEntry("AWS 巴黎", "AWS Paris", 48.8566, 2.3522),
            "eu-central-1" to BilingualRegionEntry("AWS 法兰克福", "AWS Frankfurt", 50.1109, 8.6821),
            "eu-central-2" to BilingualRegionEntry("AWS 苏黎世", "AWS Zurich", 47.3769, 8.5417),
            "eu-north-1" to BilingualRegionEntry("AWS 斯德哥尔摩", "AWS Stockholm", 59.3293, 18.0686),
            "eu-south-1" to BilingualRegionEntry("AWS 米兰", "AWS Milan", 45.4642, 9.1900),
            "eu-south-2" to BilingualRegionEntry("AWS 西班牙", "AWS Spain", 41.6488, -0.8891),
            "ap-east-1" to BilingualRegionEntry("AWS 香港", "AWS Hong Kong", 22.3193, 114.1694),
            "ap-northeast-1" to BilingualRegionEntry("AWS 东京", "AWS Tokyo", 35.6895, 139.6917),
            "ap-northeast-2" to BilingualRegionEntry("AWS 首尔", "AWS Seoul", 37.5665, 126.9780),
            "ap-northeast-3" to BilingualRegionEntry("AWS 大阪", "AWS Osaka", 34.6937, 135.5023),
            "ap-southeast-1" to BilingualRegionEntry("AWS 新加坡", "AWS Singapore", 1.2897, 103.8501),
            "ap-southeast-2" to BilingualRegionEntry("AWS 悉尼", "AWS Sydney", -33.8688, 151.2093),
            "ap-southeast-3" to BilingualRegionEntry("AWS 雅加达", "AWS Jakarta", -6.2088, 106.8456),
            "ap-southeast-4" to BilingualRegionEntry("AWS 墨尔本", "AWS Melbourne", -37.8136, 144.9631),
            "ap-south-1" to BilingualRegionEntry("AWS 孟买", "AWS Mumbai", 19.0760, 72.8777),
            "ap-south-2" to BilingualRegionEntry("AWS 海得拉巴", "AWS Hyderabad", 17.3850, 78.4867),
            "me-south-1" to BilingualRegionEntry("AWS 巴林", "AWS Bahrain", 26.0667, 50.5577),
            "me-central-1" to BilingualRegionEntry("AWS 阿联酋", "AWS UAE", 24.4539, 54.3773),
            "il-central-1" to BilingualRegionEntry("AWS 特拉维夫", "AWS Tel Aviv", 32.0853, 34.7818),
            "af-south-1" to BilingualRegionEntry("AWS 开普敦", "AWS Cape Town", -33.9249, 18.4241)
        )

        fun awsCoordinate(region: String): ResolvedRegionCoord {
            val key = region.trim().lowercase(Locale.ROOT)
            val hit = awsRegionMap[key]
            return if (hit != null) {
                ResolvedRegionCoord(hit.localizedName, hit.latitude, hit.longitude)
            } else {
                ResolvedRegionCoord("AWS $key", 39.0438, -77.4874)
            }
        }

        private val aliyunRegionMap: Map<String, BilingualRegionEntry> = mapOf(
            "cn-hongkong" to BilingualRegionEntry("阿里云 中国香港", "Alibaba Cloud Hong Kong", 22.3193, 114.1694),
            "cn-hangzhou" to BilingualRegionEntry("阿里云 华东1 杭州", "Alibaba Cloud Hangzhou", 30.2741, 120.1551),
            "cn-shanghai" to BilingualRegionEntry("阿里云 华东2 上海", "Alibaba Cloud Shanghai", 31.2304, 121.4737),
            "cn-nanjing" to BilingualRegionEntry("阿里云 华东5 南京", "Alibaba Cloud Nanjing", 32.0603, 118.7969),
            "cn-fuzhou" to BilingualRegionEntry("阿里云 华东6 福州", "Alibaba Cloud Fuzhou", 26.0745, 119.2965),
            "cn-qingdao" to BilingualRegionEntry("阿里云 华北1 青岛", "Alibaba Cloud Qingdao", 36.0671, 120.3826),
            "cn-beijing" to BilingualRegionEntry("阿里云 华北2 北京", "Alibaba Cloud Beijing", 39.9042, 116.4074),
            "cn-zhangjiakou" to BilingualRegionEntry("阿里云 华北3 张家口", "Alibaba Cloud Zhangjiakou", 40.8244, 114.8875),
            "cn-huhehaote" to BilingualRegionEntry("阿里云 华北5 呼和浩特", "Alibaba Cloud Hohhot", 40.8426, 111.7492),
            "cn-wulanchabu" to BilingualRegionEntry("阿里云 华北6 乌兰察布", "Alibaba Cloud Ulanqab", 41.0341, 113.1145),
            "cn-shenzhen" to BilingualRegionEntry("阿里云 华南1 深圳", "Alibaba Cloud Shenzhen", 22.5431, 114.0579),
            "cn-heyuan" to BilingualRegionEntry("阿里云 华南2 河源", "Alibaba Cloud Heyuan", 23.7435, 114.7004),
            "cn-guangzhou" to BilingualRegionEntry("阿里云 华南3 广州", "Alibaba Cloud Guangzhou", 23.1291, 113.2644),
            "cn-chengdu" to BilingualRegionEntry("阿里云 西南1 成都", "Alibaba Cloud Chengdu", 30.5728, 104.0668),
            "ap-southeast-1" to BilingualRegionEntry("阿里云 新加坡", "Alibaba Cloud Singapore", 1.3521, 103.8198),
            "ap-southeast-2" to BilingualRegionEntry("阿里云 悉尼", "Alibaba Cloud Sydney", -33.8688, 151.2093),
            "ap-southeast-3" to BilingualRegionEntry("阿里云 吉隆坡", "Alibaba Cloud Kuala Lumpur", 3.1390, 101.6869),
            "ap-southeast-5" to BilingualRegionEntry("阿里云 雅加达", "Alibaba Cloud Jakarta", -6.2088, 106.8456),
            "ap-southeast-6" to BilingualRegionEntry("阿里云 马尼拉", "Alibaba Cloud Manila", 14.5995, 120.9842),
            "ap-southeast-7" to BilingualRegionEntry("阿里云 曼谷", "Alibaba Cloud Bangkok", 13.7563, 100.5018),
            "ap-northeast-1" to BilingualRegionEntry("阿里云 东京", "Alibaba Cloud Tokyo", 35.6762, 139.6503),
            "ap-northeast-2" to BilingualRegionEntry("阿里云 首尔", "Alibaba Cloud Seoul", 37.5665, 126.9780),
            "us-west-1" to BilingualRegionEntry("阿里云 美国硅谷", "Alibaba Cloud Silicon Valley", 37.3382, -121.8863),
            "us-east-1" to BilingualRegionEntry("阿里云 美国弗吉尼亚", "Alibaba Cloud Virginia", 39.0438, -77.4874),
            "eu-central-1" to BilingualRegionEntry("阿里云 德国法兰克福", "Alibaba Cloud Frankfurt", 50.1109, 8.6821),
            "eu-west-1" to BilingualRegionEntry("阿里云 英国伦敦", "Alibaba Cloud London", 51.5074, -0.1278),
            "me-east-1" to BilingualRegionEntry("阿里云 迪拜", "Alibaba Cloud Dubai", 25.2048, 55.2708),
            "me-central-1" to BilingualRegionEntry("阿里云 利雅得", "Alibaba Cloud Riyadh", 24.7136, 46.6753)
        )

        fun aliyunCoordinate(regionId: String): ResolvedRegionCoord {
            val key = regionId.trim().lowercase(Locale.ROOT)
            val hit = aliyunRegionMap[key]
            return if (hit != null) {
                ResolvedRegionCoord(hit.localizedName, hit.latitude, hit.longitude)
            } else {
                val prefix = if (L10n.isEnglish) "Alibaba Cloud" else "阿里云"
                ResolvedRegionCoord("$prefix $key", 30.2741, 120.1551)
            }
        }

        private val azureRegionMap: Map<String, BilingualRegionEntry> = mapOf(
            "chinaeast" to BilingualRegionEntry("Azure 中国东部 上海", "Azure China East Shanghai", 31.2304, 121.4737),
            "chinaeast2" to BilingualRegionEntry("Azure 中国东部 2 上海", "Azure China East 2 Shanghai", 31.2304, 121.4737),
            "chinaeast3" to BilingualRegionEntry("Azure 中国东部 3 南通", "Azure China East 3 Nantong", 31.9802, 120.8943),
            "chinanorth" to BilingualRegionEntry("Azure 中国北部 北京", "Azure China North Beijing", 39.9042, 116.4074),
            "chinanorth2" to BilingualRegionEntry("Azure 中国北部 2 北京", "Azure China North 2 Beijing", 39.9042, 116.4074),
            "chinanorth3" to BilingualRegionEntry("Azure 中国北部 3 河北", "Azure China North 3 Hebei", 40.8244, 114.8875),
            "eastus" to BilingualRegionEntry("Azure East US 弗吉尼亚", "Azure East US Virginia", 37.3719, -79.8164),
            "eastus2" to BilingualRegionEntry("Azure East US 2 弗吉尼亚", "Azure East US 2 Virginia", 36.6681, -78.3889),
            "westus" to BilingualRegionEntry("Azure West US 加州", "Azure West US California", 37.7830, -122.4170),
            "westus2" to BilingualRegionEntry("Azure West US 2 华盛顿", "Azure West US 2 Washington", 47.2330, -119.8520),
            "westus3" to BilingualRegionEntry("Azure West US 3 凤凰城", "Azure West US 3 Phoenix", 33.4484, -112.0740),
            "centralus" to BilingualRegionEntry("Azure Central US 爱荷华", "Azure Central US Iowa", 41.5908, -93.6208),
            "northcentralus" to BilingualRegionEntry("Azure North Central US 伊利诺伊", "Azure North Central US Illinois", 41.8819, -87.6278),
            "southcentralus" to BilingualRegionEntry("Azure South Central US 德克萨斯", "Azure South Central US Texas", 29.4167, -98.5000),
            "westcentralus" to BilingualRegionEntry("Azure West Central US 怀俄明", "Azure West Central US Wyoming", 40.8900, -110.2340),
            "canadacentral" to BilingualRegionEntry("Azure 多伦多", "Azure Canada Central", 43.6532, -79.3832),
            "canadaeast" to BilingualRegionEntry("Azure 魁北克", "Azure Canada East", 46.8170, -71.2170),
            "brazilsouth" to BilingualRegionEntry("Azure 圣保罗", "Azure Brazil South", -23.5500, -46.6330),
            "mexicocentral" to BilingualRegionEntry("Azure 墨西哥中部", "Azure Mexico Central", 20.5888, -100.3899),
            "uksouth" to BilingualRegionEntry("Azure 英国南部 伦敦", "Azure UK South London", 51.5074, -0.1278),
            "ukwest" to BilingualRegionEntry("Azure 英国西部 卡迪夫", "Azure UK West Cardiff", 51.4816, -3.1791),
            "westeurope" to BilingualRegionEntry("Azure 西欧 荷兰", "Azure West Europe Netherlands", 52.3667, 4.9000),
            "northeurope" to BilingualRegionEntry("Azure 北欧 爱尔兰", "Azure North Europe Ireland", 53.3478, -6.2597),
            "francecentral" to BilingualRegionEntry("Azure 法国中部 巴黎", "Azure France Central Paris", 48.8566, 2.3522),
            "germanywestcentral" to BilingualRegionEntry("Azure 德国法兰克福", "Azure Germany West Central", 50.1109, 8.6821),
            "switzerlandnorth" to BilingualRegionEntry("Azure 瑞士苏黎世", "Azure Switzerland North", 47.3769, 8.5417),
            "swedencentral" to BilingualRegionEntry("Azure 瑞典中部", "Azure Sweden Central", 60.6749, 17.1413),
            "norwayeast" to BilingualRegionEntry("Azure 挪威奥斯陆", "Azure Norway East", 59.9139, 10.7522),
            "polandcentral" to BilingualRegionEntry("Azure 波兰华沙", "Azure Poland Central", 52.2297, 21.0122),
            "italynorth" to BilingualRegionEntry("Azure 意大利米兰", "Azure Italy North", 45.4642, 9.1900),
            "spaincentral" to BilingualRegionEntry("Azure 西班牙马德里", "Azure Spain Central", 40.4168, -3.7038),
            "eastasia" to BilingualRegionEntry("Azure 东亚 中国香港", "Azure East Asia Hong Kong", 22.2670, 114.1880),
            "southeastasia" to BilingualRegionEntry("Azure 东南亚 新加坡", "Azure Southeast Asia Singapore", 1.2830, 103.8330),
            "japaneast" to BilingualRegionEntry("Azure 日本东部 东京", "Azure Japan East Tokyo", 35.6800, 139.7700),
            "japanwest" to BilingualRegionEntry("Azure 日本西部 大阪", "Azure Japan West Osaka", 34.6939, 135.5022),
            "koreacentral" to BilingualRegionEntry("Azure 韩国首尔", "Azure Korea Central Seoul", 37.5665, 126.9780),
            "koreasouth" to BilingualRegionEntry("Azure 韩国釜山", "Azure Korea South Busan", 35.1796, 129.0756),
            "australiaeast" to BilingualRegionEntry("Azure 澳大利亚悉尼", "Azure Australia East Sydney", -33.8600, 151.2094),
            "australiasoutheast" to BilingualRegionEntry("Azure 澳大利亚墨尔本", "Azure Australia Southeast Melbourne", -37.8136, 144.9631),
            "centralindia" to BilingualRegionEntry("Azure 印度浦那", "Azure Central India Pune", 18.5204, 73.8567),
            "southindia" to BilingualRegionEntry("Azure 印度金奈", "Azure South India Chennai", 13.0827, 80.2707),
            "westindia" to BilingualRegionEntry("Azure 印度孟买", "Azure West India Mumbai", 19.0760, 72.8777),
            "indonesiacentral" to BilingualRegionEntry("Azure 印尼雅加达", "Azure Indonesia Central", -6.2088, 106.8456),
            "malaysiawest" to BilingualRegionEntry("Azure 马来西亚吉隆坡", "Azure Malaysia West", 3.1390, 101.6869),
            "newzealandnorth" to BilingualRegionEntry("Azure 新西兰奥克兰", "Azure New Zealand North", -36.8485, 174.7633),
            "uaenorth" to BilingualRegionEntry("Azure 阿联酋迪拜", "Azure UAE North Dubai", 25.2667, 55.3167),
            "qatarcentral" to BilingualRegionEntry("Azure 卡塔尔多哈", "Azure Qatar Central", 25.2854, 51.5310),
            "israelcentral" to BilingualRegionEntry("Azure 以色列中部", "Azure Israel Central", 32.0853, 34.7818),
            "southafricanorth" to BilingualRegionEntry("Azure 南非约翰内斯堡", "Azure South Africa North", -26.2041, 28.0473)
        )

        fun azureCoordinate(
            location: String,
            environment: AzureCloudEnvironment = AzureCloudEnvironment.GLOBAL
        ): ResolvedRegionCoord {
            val normalized = location.trim().lowercase(Locale.ROOT)
                .replace(" ", "").replace("-", "").replace("_", "")
            val hit = azureRegionMap[normalized]
            if (hit != null) {
                return ResolvedRegionCoord(hit.localizedName, hit.latitude, hit.longitude)
            }
            val fallbackLat = if (environment == AzureCloudEnvironment.CHINA) 31.2304 else 37.3719
            val fallbackLon = if (environment == AzureCloudEnvironment.CHINA) 121.4737 else -79.8164
            val clean = location.trim()
            return ResolvedRegionCoord(
                "Azure ${clean.ifEmpty { environment.shortLabel }}",
                fallbackLat,
                fallbackLon
            )
        }

        private val exactRegionMaps: Pair<Map<String, String>, Map<String, String>> by lazy {
            val zhToEn = mutableMapOf(
                "自定义机房" to "Custom Location",
                "自定义位置" to "Custom Location",
                "IP 定位" to "IP Location"
            )
            val enToZh = mutableMapOf(
                "Custom Location" to "自定义位置",
                "IP Location" to "IP 定位"
            )
            fun register(zh: String, en: String) {
                zhToEn.putIfAbsent(zh, en)
                enToZh.putIfAbsent(en, zh)
            }
            for (preset in allPresets) {
                englishNames[preset.id]?.let { (enDisplay, enCity) ->
                    register(preset.displayName, enDisplay)
                    register(preset.city, enCity)
                }
            }
            for (entry in awsRegionMap.values) register(entry.zh, entry.en)
            for (entry in gcpRegionMap.values) register(entry.zh, entry.en)
            for (entry in azureRegionMap.values) register(entry.zh, entry.en)
            for (entry in aliyunRegionMap.values) register(entry.zh, entry.en)
            for (entry in vultrRegionMap.values) register(entry.zh, entry.en)
            zhToEn to enToZh
        }

        private val geoSegmentMaps: Pair<Map<String, String>, Map<String, String>> by lazy {
            val zhToEn = mutableMapOf<String, String>()
            val enToZh = mutableMapOf<String, String>()

            for (code in Locale.getISOCountries()) {
                val loc = Locale.Builder().setRegion(code).build()
                val zhName = loc.getDisplayCountry(Locale.SIMPLIFIED_CHINESE)
                val enName = loc.getDisplayCountry(Locale.ENGLISH)
                if (zhName.isNotBlank() && enName.isNotBlank()) {
                    zhToEn[zhName] = enName
                    enToZh[enName.lowercase(Locale.ROOT)] = zhName
                }
            }

            val explicitZhToEn = mapOf(
                "美国" to "United States",
                "中国" to "China",
                "中国大陆" to "China",
                "中国香港" to "Hong Kong",
                "香港" to "Hong Kong",
                "中国香港特别行政区" to "Hong Kong",
                "中国澳门" to "Macau",
                "澳门" to "Macau",
                "中国澳门特别行政区" to "Macau",
                "台湾" to "Taiwan",
                "中国台湾" to "Taiwan",
                "日本" to "Japan",
                "新加坡" to "Singapore",
                "韩国" to "South Korea",
                "英国" to "United Kingdom",
                "德国" to "Germany",
                "法国" to "France",
                "荷兰" to "Netherlands",
                "澳大利亚" to "Australia",
                "加拿大" to "Canada",
                "印度" to "India",
                "巴西" to "Brazil",
                "南非" to "South Africa",
                "俄勒冈" to "Oregon",
                "加利福尼亚" to "California",
                "加州" to "California",
                "弗吉尼亚" to "Virginia",
                "爱荷华" to "Iowa",
                "南卡罗来纳" to "South Carolina",
                "纽约" to "New York",
                "旧金山" to "San Francisco",
                "洛杉矶" to "Los Angeles",
                "圣何塞" to "San Jose",
                "西雅图" to "Seattle",
                "亚特兰大" to "Atlanta",
                "达拉斯" to "Dallas",
                "硅谷" to "Silicon Valley",
                "东京" to "Tokyo",
                "大阪" to "Osaka",
                "首尔" to "Seoul",
                "法兰克福" to "Frankfurt",
                "伦敦" to "London",
                "阿姆斯特丹" to "Amsterdam",
                "巴黎" to "Paris",
                "悉尼" to "Sydney",
                "多伦多" to "Toronto",
                "班加罗尔" to "Bangalore",
                "杭州" to "Hangzhou",
                "上海" to "Shanghai",
                "北京" to "Beijing",
                "深圳" to "Shenzhen",
                "广州" to "Guangzhou",
                "成都" to "Chengdu"
            )
            zhToEn.putAll(explicitZhToEn)

            val explicitEnToZh = mapOf(
                "united states" to "美国",
                "usa" to "美国",
                "us" to "美国",
                "china" to "中国",
                "china mainland" to "中国大陆",
                "hong kong" to "中国香港",
                "macau" to "中国澳门",
                "taiwan" to "台湾",
                "japan" to "日本",
                "singapore" to "新加坡",
                "south korea" to "韩国",
                "united kingdom" to "英国",
                "uk" to "英国",
                "germany" to "德国",
                "france" to "法国",
                "netherlands" to "荷兰",
                "australia" to "澳大利亚",
                "canada" to "加拿大",
                "india" to "印度",
                "brazil" to "巴西",
                "south africa" to "南非"
            )
            enToZh.putAll(explicitEnToZh)

            zhToEn to enToZh
        }

        fun localizeRegionName(raw: String, english: Boolean = L10n.isEnglish): String {
            val trimmed = raw.trim()
            if (trimmed.isEmpty()) return raw

            val (zhToEnExact, enToZhExact) = exactRegionMaps
            if (english) zhToEnExact[trimmed]?.let { return it }
            else enToZhExact[trimmed]?.let { return it }

            if (trimmed.startsWith("DigitalOcean ")) {
                val suffix = trimmed.removePrefix("DigitalOcean ")
                val parts = suffix.split(" ", limit = 2)
                if (parts.size == 2) {
                    val code = parts[0]
                    val cityPart = parts[1]
                    val hit = doCityByPrefix[code.take(3).lowercase(Locale.ROOT)]
                    if (hit != null) {
                        if (english && cityPart == hit.zh) return "DigitalOcean $code ${hit.en}"
                        if (!english && cityPart.equals(hit.en, ignoreCase = true)) return "DigitalOcean $code ${hit.zh}"
                    }
                }
            }

            if (english && trimmed.startsWith("阿里云 ")) {
                return "Alibaba Cloud " + trimmed.removePrefix("阿里云 ")
            }
            if (!english && trimmed.startsWith("Alibaba Cloud ")) {
                return "阿里云 " + trimmed.removePrefix("Alibaba Cloud ")
            }

            if (trimmed.contains(",")) {
                val parts = trimmed.split(",").map { it.trim() }
                var changed = false
                val mapped = parts.map { part ->
                    val translated = translateGeoSegment(part, english)
                    if (translated != null) {
                        changed = true
                        translated
                    } else {
                        part
                    }
                }
                if (changed) return mapped.joinToString(", ")
            }

            if (trimmed.contains("·")) {
                val parts = trimmed.split("·").map { it.trim() }
                var changed = false
                val mapped = parts.map { part ->
                    val translated = translateGeoSegment(part, english)
                    if (translated != null) {
                        changed = true
                        translated
                    } else {
                        part
                    }
                }
                if (changed) return mapped.joinToString(" · ")
            }

            translateGeoSegment(trimmed, english)?.let { return it }
            return trimmed
        }

        private fun translateGeoSegment(segment: String, english: Boolean): String? {
            if (segment.isEmpty()) return null
            val (zhToEn, enToZh) = geoSegmentMaps
            return if (english) zhToEn[segment] else enToZh[segment.lowercase(Locale.ROOT)]
        }
    }
}
