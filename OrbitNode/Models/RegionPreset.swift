import Foundation

struct RegionPreset: Identifiable, Hashable, Sendable {
    let id: String
    let displayName: String
    let city: String
    let continent: String
    let providerHint: CloudProvider?
    let latitude: Double
    let longitude: Double

    var localizedDisplayName: String {
        guard L10n.isEnglish else { return displayName }
        return Self.englishNames[id]?.displayName ?? displayName
    }

    var localizedCity: String {
        guard L10n.isEnglish else { return city }
        return Self.englishNames[id]?.city ?? city
    }

    var localizedContinent: String {
        switch continent {
        case "亚洲": return L10n.tr("continent.asia")
        case "北美洲": return L10n.tr("continent.north_america")
        case "欧洲": return L10n.tr("continent.europe")
        case "大洋洲": return L10n.tr("continent.oceania")
        case "南美洲": return L10n.tr("continent.south_america")
        case "非洲": return L10n.tr("continent.africa")
        default: return continent
        }
    }

    private static let englishNames: [String: (displayName: String, city: String)] = [
        "aws-us-east-1": ("AWS us-east-1 N. Virginia", "Virginia, USA"),
        "aws-us-west-2": ("AWS us-west-2 Oregon", "Oregon, USA"),
        "aws-ap-northeast-1": ("AWS ap-northeast-1 Tokyo", "Tokyo, Japan"),
        "aws-ap-southeast-1": ("AWS ap-southeast-1 Singapore", "Singapore"),
        "aws-eu-central-1": ("AWS eu-central-1 Frankfurt", "Frankfurt, Germany"),
        "aws-eu-west-2": ("AWS eu-west-2 London", "London, UK"),
        "gcp-us-west1": ("GCP us-west1 Oregon", "The Dalles, Oregon"),
        "gcp-us-central1": ("GCP us-central1 Iowa", "Council Bluffs, Iowa"),
        "gcp-us-east1": ("GCP us-east1 South Carolina", "Moncks Corner, SC"),
        "gcp-asia-east1": ("GCP asia-east1 Taiwan", "Changhua, Taiwan"),
        "gcp-asia-northeast1": ("GCP asia-northeast1 Tokyo", "Tokyo, Japan"),
        "gcp-asia-southeast1": ("GCP asia-southeast1 Singapore", "Singapore"),
        "gcp-europe-west3": ("GCP europe-west3 Frankfurt", "Frankfurt, Germany"),
        "azure-eastus": ("Azure East US Virginia", "Virginia, USA"),
        "azure-westus2": ("Azure West US 2 Washington", "Washington, USA"),
        "azure-eastasia": ("Azure East Asia Hong Kong", "Hong Kong"),
        "azure-southeastasia": ("Azure Southeast Asia Singapore", "Singapore"),
        "azure-japaneast": ("Azure Japan East Tokyo", "Tokyo, Japan"),
        "azure-westeurope": ("Azure West Europe Netherlands", "Amsterdam, Netherlands"),
        "azure-chinaeast2": ("Azure China East 2 Shanghai (21Vianet)", "Shanghai, China"),
        "azure-chinanorth3": ("Azure China North 3 Hebei (21Vianet)", "Hebei, China"),
        "aliyun-hk": ("Alibaba Cloud Hong Kong", "Hong Kong"),
        "aliyun-sg": ("Alibaba Cloud Singapore", "Singapore"),
        "aliyun-hz": ("Alibaba Cloud Hangzhou", "Hangzhou, China"),
        "aliyun-sh": ("Alibaba Cloud Shanghai", "Shanghai, China"),
        "aliyun-bj": ("Alibaba Cloud Beijing", "Beijing, China"),
        "aliyun-sz": ("Alibaba Cloud Shenzhen", "Shenzhen, China"),
        "aliyun-sv": ("Alibaba Cloud Silicon Valley", "San Jose, USA"),
        "do-nyc3": ("DigitalOcean NYC3 New York", "New York, USA"),
        "do-sfo3": ("DigitalOcean SFO3 San Francisco", "San Francisco, USA"),
        "do-tor1": ("DigitalOcean TOR1 Toronto", "Toronto, Canada"),
        "do-sgp1": ("DigitalOcean SGP1 Singapore", "Singapore"),
        "do-blr1": ("DigitalOcean BLR1 Bangalore", "Bangalore, India"),
        "do-lon1": ("DigitalOcean LON1 London", "London, UK"),
        "do-fra1": ("DigitalOcean FRA1 Frankfurt", "Frankfurt, Germany"),
        "do-ams3": ("DigitalOcean AMS3 Amsterdam", "Amsterdam, Netherlands"),
        "do-syd1": ("DigitalOcean SYD1 Sydney", "Sydney, Australia"),
        "do-atl1": ("DigitalOcean ATL1 Atlanta", "Atlanta, USA"),
        "global-la": ("US West · Los Angeles", "Los Angeles, USA"),
        "global-sj": ("US West · San Jose", "San Jose, USA"),
        "global-sea": ("US West · Seattle", "Seattle, USA"),
        "global-ny": ("US East · New York / NJ", "New York, USA"),
        "global-tokyo": ("Tokyo", "Tokyo, Japan"),
        "global-osaka": ("Osaka", "Osaka, Japan"),
        "global-seoul": ("Seoul", "Seoul, South Korea"),
        "global-hk": ("Hong Kong", "Hong Kong"),
        "global-sg": ("Singapore", "Singapore"),
        "global-fra": ("Frankfurt", "Frankfurt, Germany"),
        "global-lon": ("London", "London, UK"),
        "global-ams": ("Amsterdam", "Amsterdam, Netherlands"),
        "global-syd": ("Sydney", "Sydney, Australia"),
        "global-gru": ("São Paulo", "São Paulo, Brazil"),
        "global-jnb": ("Johannesburg", "Johannesburg, South Africa")
    ]

    static let allPresets: [RegionPreset] = [
        // AWS 常见机房
        RegionPreset(id: "aws-us-east-1", displayName: "AWS us-east-1 弗吉尼亚", city: "美国弗吉尼亚", continent: "北美洲", providerHint: .aws, latitude: 39.0438, longitude: -77.4874),
        RegionPreset(id: "aws-us-west-2", displayName: "AWS us-west-2 俄勒冈", city: "美国俄勒冈", continent: "北美洲", providerHint: .aws, latitude: 45.8400, longitude: -119.7000),
        RegionPreset(id: "aws-ap-northeast-1", displayName: "AWS ap-northeast-1 东京", city: "日本东京", continent: "亚洲", providerHint: .aws, latitude: 35.6895, longitude: 139.6917),
        RegionPreset(id: "aws-ap-southeast-1", displayName: "AWS ap-southeast-1 新加坡", city: "新加坡", continent: "亚洲", providerHint: .aws, latitude: 1.2897, longitude: 103.8501),
        RegionPreset(id: "aws-eu-central-1", displayName: "AWS eu-central-1 法兰克福", city: "德国法兰克福", continent: "欧洲", providerHint: .aws, latitude: 50.1109, longitude: 8.6821),
        RegionPreset(id: "aws-eu-west-2", displayName: "AWS eu-west-2 伦敦", city: "英国伦敦", continent: "欧洲", providerHint: .aws, latitude: 51.5074, longitude: -0.1278),

        // GCP 常见机房
        RegionPreset(id: "gcp-us-west1", displayName: "GCP us-west1 俄勒冈", city: "俄勒冈 · The Dalles", continent: "北美洲", providerHint: .gcp, latitude: 45.5946, longitude: -121.1787),
        RegionPreset(id: "gcp-us-central1", displayName: "GCP us-central1 爱荷华", city: "爱荷华 · Council Bluffs", continent: "北美洲", providerHint: .gcp, latitude: 41.2619, longitude: -95.8608),
        RegionPreset(id: "gcp-us-east1", displayName: "GCP us-east1 南卡罗来纳", city: "南卡罗来纳 · Moncks Corner", continent: "北美洲", providerHint: .gcp, latitude: 33.1960, longitude: -80.0131),
        RegionPreset(id: "gcp-asia-east1", displayName: "GCP asia-east1 台湾彰化", city: "台湾彰化", continent: "亚洲", providerHint: .gcp, latitude: 24.0518, longitude: 120.5161),
        RegionPreset(id: "gcp-asia-northeast1", displayName: "GCP asia-northeast1 东京", city: "日本东京", continent: "亚洲", providerHint: .gcp, latitude: 35.6762, longitude: 139.6503),
        RegionPreset(id: "gcp-asia-southeast1", displayName: "GCP asia-southeast1 新加坡", city: "新加坡", continent: "亚洲", providerHint: .gcp, latitude: 1.3521, longitude: 103.8198),
        RegionPreset(id: "gcp-europe-west3", displayName: "GCP europe-west3 法兰克福", city: "德国法兰克福", continent: "欧洲", providerHint: .gcp, latitude: 50.1109, longitude: 8.6821),

        // Microsoft Azure（国际版 & 中国版世纪互联）常见机房
        RegionPreset(id: "azure-eastus", displayName: "Azure East US 弗吉尼亚", city: "美国弗吉尼亚", continent: "北美洲", providerHint: .azure, latitude: 37.3719, longitude: -79.8164),
        RegionPreset(id: "azure-westus2", displayName: "Azure West US 2 华盛顿", city: "美国华盛顿州", continent: "北美洲", providerHint: .azure, latitude: 47.2330, longitude: -119.8520),
        RegionPreset(id: "azure-eastasia", displayName: "Azure East Asia 中国香港", city: "中国香港", continent: "亚洲", providerHint: .azure, latitude: 22.2670, longitude: 114.1880),
        RegionPreset(id: "azure-southeastasia", displayName: "Azure Southeast Asia 新加坡", city: "新加坡", continent: "亚洲", providerHint: .azure, latitude: 1.2830, longitude: 103.8330),
        RegionPreset(id: "azure-japaneast", displayName: "Azure Japan East 东京", city: "日本东京", continent: "亚洲", providerHint: .azure, latitude: 35.6800, longitude: 139.7700),
        RegionPreset(id: "azure-westeurope", displayName: "Azure West Europe 荷兰", city: "荷兰阿姆斯特丹", continent: "欧洲", providerHint: .azure, latitude: 52.3667, longitude: 4.9000),
        RegionPreset(id: "azure-chinaeast2", displayName: "Azure 中国东部 2 上海（世纪互联）", city: "中国上海", continent: "亚洲", providerHint: .azure, latitude: 31.2304, longitude: 121.4737),
        RegionPreset(id: "azure-chinanorth3", displayName: "Azure 中国北部 3 河北（世纪互联）", city: "中国河北", continent: "亚洲", providerHint: .azure, latitude: 40.8244, longitude: 114.8875),

        // 阿里云常见机房
        RegionPreset(id: "aliyun-hk", displayName: "阿里云 中国香港", city: "中国香港", continent: "亚洲", providerHint: .aliyun, latitude: 22.3193, longitude: 114.1694),
        RegionPreset(id: "aliyun-sg", displayName: "阿里云 新加坡", city: "新加坡", continent: "亚洲", providerHint: .aliyun, latitude: 1.3521, longitude: 103.8198),
        RegionPreset(id: "aliyun-hz", displayName: "阿里云 华东1 杭州", city: "中国杭州", continent: "亚洲", providerHint: .aliyun, latitude: 30.2741, longitude: 120.1551),
        RegionPreset(id: "aliyun-sh", displayName: "阿里云 华东2 上海", city: "中国上海", continent: "亚洲", providerHint: .aliyun, latitude: 31.2304, longitude: 121.4737),
        RegionPreset(id: "aliyun-bj", displayName: "阿里云 华北2 北京", city: "中国北京", continent: "亚洲", providerHint: .aliyun, latitude: 39.9042, longitude: 116.4074),
        RegionPreset(id: "aliyun-sz", displayName: "阿里云 华南1 深圳", city: "中国深圳", continent: "亚洲", providerHint: .aliyun, latitude: 22.5431, longitude: 114.0579),
        RegionPreset(id: "aliyun-sv", displayName: "阿里云 美国硅谷", city: "美国圣何塞", continent: "北美洲", providerHint: .aliyun, latitude: 37.3382, longitude: -121.8863),

        // DigitalOcean 常用机房
        RegionPreset(id: "do-nyc3", displayName: "DigitalOcean NYC3 纽约", city: "美国纽约", continent: "北美洲", providerHint: .digitalOcean, latitude: 40.7128, longitude: -74.0060),
        RegionPreset(id: "do-sfo3", displayName: "DigitalOcean SFO3 旧金山", city: "美国旧金山", continent: "北美洲", providerHint: .digitalOcean, latitude: 37.7749, longitude: -122.4194),
        RegionPreset(id: "do-tor1", displayName: "DigitalOcean TOR1 多伦多", city: "加拿大多伦多", continent: "北美洲", providerHint: .digitalOcean, latitude: 43.6532, longitude: -79.3832),
        RegionPreset(id: "do-sgp1", displayName: "DigitalOcean SGP1 新加坡", city: "新加坡", continent: "亚洲", providerHint: .digitalOcean, latitude: 1.3521, longitude: 103.8198),
        RegionPreset(id: "do-blr1", displayName: "DigitalOcean BLR1 班加罗尔", city: "印度班加罗尔", continent: "亚洲", providerHint: .digitalOcean, latitude: 12.9716, longitude: 77.5946),
        RegionPreset(id: "do-lon1", displayName: "DigitalOcean LON1 伦敦", city: "英国伦敦", continent: "欧洲", providerHint: .digitalOcean, latitude: 51.5074, longitude: -0.1278),
        RegionPreset(id: "do-fra1", displayName: "DigitalOcean FRA1 法兰克福", city: "德国法兰克福", continent: "欧洲", providerHint: .digitalOcean, latitude: 50.1109, longitude: 8.6821),
        RegionPreset(id: "do-ams3", displayName: "DigitalOcean AMS3 阿姆斯特丹", city: "荷兰阿姆斯特丹", continent: "欧洲", providerHint: .digitalOcean, latitude: 52.3676, longitude: 4.9041),
        RegionPreset(id: "do-syd1", displayName: "DigitalOcean SYD1 悉尼", city: "澳大利亚悉尼", continent: "大洋洲", providerHint: .digitalOcean, latitude: -33.8688, longitude: 151.2093),
        RegionPreset(id: "do-atl1", displayName: "DigitalOcean ATL1 亚特兰大", city: "美国亚特兰大", continent: "北美洲", providerHint: .digitalOcean, latitude: 33.7490, longitude: -84.3880),

        // 全球热门通用机房（Vultr / 搬瓦工 / Oracle 等）
        RegionPreset(id: "global-la", displayName: "美西洛杉矶", city: "美国洛杉矶", continent: "北美洲", providerHint: .vultr, latitude: 34.0522, longitude: -118.2437),
        RegionPreset(id: "global-sj", displayName: "美西圣何塞", city: "美国圣何塞", continent: "北美洲", providerHint: nil, latitude: 37.3382, longitude: -121.8863),
        RegionPreset(id: "global-sea", displayName: "美西西雅图", city: "美国西雅图", continent: "北美洲", providerHint: nil, latitude: 47.6062, longitude: -122.3321),
        RegionPreset(id: "global-ny", displayName: "美东纽约/新泽西", city: "美国纽约", continent: "北美洲", providerHint: .vultr, latitude: 40.7128, longitude: -74.0060),
        RegionPreset(id: "global-tokyo", displayName: "东京", city: "日本东京", continent: "亚洲", providerHint: .vultr, latitude: 35.6762, longitude: 139.6503),
        RegionPreset(id: "global-osaka", displayName: "大阪", city: "日本大阪", continent: "亚洲", providerHint: nil, latitude: 34.6937, longitude: 135.5023),
        RegionPreset(id: "global-seoul", displayName: "首尔", city: "韩国首尔", continent: "亚洲", providerHint: nil, latitude: 37.5665, longitude: 126.9780),
        RegionPreset(id: "global-hk", displayName: "香港", city: "中国香港", continent: "亚洲", providerHint: nil, latitude: 22.3193, longitude: 114.1694),
        RegionPreset(id: "global-sg", displayName: "新加坡", city: "新加坡", continent: "亚洲", providerHint: nil, latitude: 1.3521, longitude: 103.8198),
        RegionPreset(id: "global-fra", displayName: "法兰克福", city: "德国法兰克福", continent: "欧洲", providerHint: nil, latitude: 50.1109, longitude: 8.6821),
        RegionPreset(id: "global-lon", displayName: "伦敦", city: "英国伦敦", continent: "欧洲", providerHint: nil, latitude: 51.5074, longitude: -0.1278),
        RegionPreset(id: "global-ams", displayName: "阿姆斯特丹", city: "荷兰阿姆斯特丹", continent: "欧洲", providerHint: nil, latitude: 52.3676, longitude: 4.9041),
        RegionPreset(id: "global-syd", displayName: "悉尼", city: "澳大利亚悉尼", continent: "大洋洲", providerHint: .vultr, latitude: -33.8688, longitude: 151.2093),
        RegionPreset(id: "global-gru", displayName: "圣保罗", city: "巴西圣保罗", continent: "南美洲", providerHint: nil, latitude: -23.5505, longitude: -46.6333),
        RegionPreset(id: "global-jnb", displayName: "约翰内斯堡", city: "南非约翰内斯堡", continent: "非洲", providerHint: nil, latitude: -26.2041, longitude: 28.0473)
    ]

    // MARK: - 各云厂商机房双语映射表

    private struct BilingualRegionEntry: Sendable {
        let zh: String
        let en: String
        let latitude: Double
        let longitude: Double

        var localizedName: String {
            L10n.isEnglish ? en : zh
        }
    }

    private static let doCityByPrefix: [String: (zh: String, en: String, lat: Double, lon: Double)] = [
        "nyc": ("纽约", "New York", 40.7128, -74.0060),
        "sfo": ("旧金山", "San Francisco", 37.7749, -122.4194),
        "tor": ("多伦多", "Toronto", 43.6532, -79.3832),
        "sgp": ("新加坡", "Singapore", 1.3521, 103.8198),
        "blr": ("班加罗尔", "Bangalore", 12.9716, 77.5946),
        "lon": ("伦敦", "London", 51.5074, -0.1278),
        "fra": ("法兰克福", "Frankfurt", 50.1109, 8.6821),
        "ams": ("阿姆斯特丹", "Amsterdam", 52.3676, 4.9041),
        "syd": ("悉尼", "Sydney", -33.8688, 151.2093),
        "atl": ("亚特兰大", "Atlanta", 33.7490, -84.3880)
    ]

    /// 根据 DigitalOcean 区域 slug（如 nyc1/nyc3/sfo2/sfo3/sgp1/fra1/lon1/ams3/tor1/blr1/syd1/atl1）匹配精准坐标
    static func digitalOceanCoordinate(for slug: String, fallbackName: String? = nil) -> (regionName: String, latitude: Double, longitude: Double) {
        let code = slug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let prefix = String(code.prefix(3))
        let upper = code.uppercased()

        if let hit = doCityByPrefix[prefix] {
            let city = L10n.isEnglish ? hit.en : hit.zh
            return ("DigitalOcean \(upper) \(city)", hit.lat, hit.lon)
        }
        let label = fallbackName?.isEmpty == false ? "DigitalOcean \(fallbackName!)" : "DigitalOcean \(upper)"
        return (label, 37.7749, -122.4194)
    }

    private static let gcpRegionMap: [String: BilingualRegionEntry] = [
        "us-west1": .init(zh: "GCP us-west1 俄勒冈", en: "GCP us-west1 Oregon", latitude: 45.5946, longitude: -121.1787),
        "us-west2": .init(zh: "GCP us-west2 洛杉矶", en: "GCP us-west2 Los Angeles", latitude: 34.0522, longitude: -118.2437),
        "us-west3": .init(zh: "GCP us-west3 盐湖城", en: "GCP us-west3 Salt Lake City", latitude: 40.7608, longitude: -111.8910),
        "us-west4": .init(zh: "GCP us-west4 拉斯维加斯", en: "GCP us-west4 Las Vegas", latitude: 36.1699, longitude: -115.1398),
        "us-central1": .init(zh: "GCP us-central1 爱荷华", en: "GCP us-central1 Iowa", latitude: 41.2619, longitude: -95.8608),
        "us-east1": .init(zh: "GCP us-east1 南卡罗来纳", en: "GCP us-east1 South Carolina", latitude: 33.1960, longitude: -80.0131),
        "us-east4": .init(zh: "GCP us-east4 北弗吉尼亚", en: "GCP us-east4 N. Virginia", latitude: 39.0438, longitude: -77.4874),
        "us-east5": .init(zh: "GCP us-east5 哥伦布", en: "GCP us-east5 Columbus", latitude: 39.9612, longitude: -82.9988),
        "us-south1": .init(zh: "GCP us-south1 达拉斯", en: "GCP us-south1 Dallas", latitude: 32.7767, longitude: -96.7970),
        "northamerica-northeast1": .init(zh: "GCP 蒙特利尔", en: "GCP Montreal", latitude: 45.5017, longitude: -73.5673),
        "northamerica-northeast2": .init(zh: "GCP 多伦多", en: "GCP Toronto", latitude: 43.6532, longitude: -79.3832),
        "southamerica-east1": .init(zh: "GCP 圣保罗", en: "GCP São Paulo", latitude: -23.5505, longitude: -46.6333),
        "southamerica-west1": .init(zh: "GCP 圣地亚哥", en: "GCP Santiago", latitude: -33.4489, longitude: -70.6693),
        "europe-west1": .init(zh: "GCP 比利时", en: "GCP Belgium", latitude: 50.4542, longitude: 3.8184),
        "europe-west2": .init(zh: "GCP 伦敦", en: "GCP London", latitude: 51.5074, longitude: -0.1278),
        "europe-west3": .init(zh: "GCP 法兰克福", en: "GCP Frankfurt", latitude: 50.1109, longitude: 8.6821),
        "europe-west4": .init(zh: "GCP 荷兰", en: "GCP Netherlands", latitude: 53.4400, longitude: 6.8350),
        "europe-west6": .init(zh: "GCP 苏黎世", en: "GCP Zurich", latitude: 47.3769, longitude: 8.5417),
        "europe-west8": .init(zh: "GCP 米兰", en: "GCP Milan", latitude: 45.4642, longitude: 9.1900),
        "europe-west9": .init(zh: "GCP 巴黎", en: "GCP Paris", latitude: 48.8566, longitude: 2.3522),
        "europe-west10": .init(zh: "GCP 柏林", en: "GCP Berlin", latitude: 52.5200, longitude: 13.4050),
        "europe-west12": .init(zh: "GCP 都灵", en: "GCP Turin", latitude: 45.0703, longitude: 7.6869),
        "europe-north1": .init(zh: "GCP 芬兰", en: "GCP Finland", latitude: 60.5693, longitude: 27.1878),
        "europe-central2": .init(zh: "GCP 华沙", en: "GCP Warsaw", latitude: 52.2297, longitude: 21.0122),
        "europe-southwest1": .init(zh: "GCP 马德里", en: "GCP Madrid", latitude: 40.4168, longitude: -3.7038),
        "asia-east1": .init(zh: "GCP asia-east1 台湾彰化", en: "GCP asia-east1 Taiwan", latitude: 24.0518, longitude: 120.5161),
        "asia-east2": .init(zh: "GCP asia-east2 香港", en: "GCP asia-east2 Hong Kong", latitude: 22.3193, longitude: 114.1694),
        "asia-northeast1": .init(zh: "GCP asia-northeast1 东京", en: "GCP asia-northeast1 Tokyo", latitude: 35.6762, longitude: 139.6503),
        "asia-northeast2": .init(zh: "GCP asia-northeast2 大阪", en: "GCP asia-northeast2 Osaka", latitude: 34.6937, longitude: 135.5023),
        "asia-northeast3": .init(zh: "GCP asia-northeast3 首尔", en: "GCP asia-northeast3 Seoul", latitude: 37.5665, longitude: 126.9780),
        "asia-southeast1": .init(zh: "GCP asia-southeast1 新加坡", en: "GCP asia-southeast1 Singapore", latitude: 1.3521, longitude: 103.8198),
        "asia-southeast2": .init(zh: "GCP asia-southeast2 雅加达", en: "GCP asia-southeast2 Jakarta", latitude: -6.2088, longitude: 106.8456),
        "asia-south1": .init(zh: "GCP asia-south1 孟买", en: "GCP asia-south1 Mumbai", latitude: 19.0760, longitude: 72.8777),
        "asia-south2": .init(zh: "GCP asia-south2 德里", en: "GCP asia-south2 Delhi", latitude: 28.6139, longitude: 77.2090),
        "australia-southeast1": .init(zh: "GCP 悉尼", en: "GCP Sydney", latitude: -33.8688, longitude: 151.2093),
        "australia-southeast2": .init(zh: "GCP 墨尔本", en: "GCP Melbourne", latitude: -37.8136, longitude: 144.9631),
        "me-west1": .init(zh: "GCP 特拉维夫", en: "GCP Tel Aviv", latitude: 32.0853, longitude: 34.7818),
        "me-central1": .init(zh: "GCP 多哈", en: "GCP Doha", latitude: 25.2854, longitude: 51.5310),
        "me-central2": .init(zh: "GCP 达曼", en: "GCP Dammam", latitude: 26.4207, longitude: 50.0888),
        "africa-south1": .init(zh: "GCP 约翰内斯堡", en: "GCP Johannesburg", latitude: -26.2041, longitude: 28.0473)
    ]

    /// 根据 GCP zone（如 us-west1-b）或 region（如 asia-northeast1）匹配精确坐标
    static func gcpCoordinate(for zoneOrRegion: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let raw = zoneOrRegion.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let parts = raw.split(separator: "-")
        let region: String
        if parts.count >= 3, parts.last?.count == 1 {
            region = parts.dropLast().joined(separator: "-")
        } else {
            region = raw
        }

        if let hit = gcpRegionMap[region] {
            return (hit.localizedName, hit.latitude, hit.longitude)
        }
        return ("GCP \(region)", 37.4220, -122.0841)
    }

    private static let vultrRegionMap: [String: BilingualRegionEntry] = [
        "nrt": .init(zh: "Vultr 东京 (NRT)", en: "Vultr Tokyo (NRT)", latitude: 35.6762, longitude: 139.6503),
        "itm": .init(zh: "Vultr 大阪 (ITM)", en: "Vultr Osaka (ITM)", latitude: 34.6937, longitude: 135.5023),
        "sgp": .init(zh: "Vultr 新加坡 (SGP)", en: "Vultr Singapore (SGP)", latitude: 1.3521, longitude: 103.8198),
        "icn": .init(zh: "Vultr 首尔 (ICN)", en: "Vultr Seoul (ICN)", latitude: 37.5665, longitude: 126.9780),
        "bom": .init(zh: "Vultr 孟买 (BOM)", en: "Vultr Mumbai (BOM)", latitude: 19.0760, longitude: 72.8777),
        "del": .init(zh: "Vultr 德里 (DEL)", en: "Vultr Delhi (DEL)", latitude: 28.6139, longitude: 77.2090),
        "blr": .init(zh: "Vultr 班加罗尔 (BLR)", en: "Vultr Bangalore (BLR)", latitude: 12.9716, longitude: 77.5946),
        "tlv": .init(zh: "Vultr 特拉维夫 (TLV)", en: "Vultr Tel Aviv (TLV)", latitude: 32.0853, longitude: 34.7818),
        "syd": .init(zh: "Vultr 悉尼 (SYD)", en: "Vultr Sydney (SYD)", latitude: -33.8688, longitude: 151.2093),
        "mel": .init(zh: "Vultr 墨尔本 (MEL)", en: "Vultr Melbourne (MEL)", latitude: -37.8136, longitude: 144.9631),
        "ewr": .init(zh: "Vultr 纽约/新泽西 (EWR)", en: "Vultr New York / NJ (EWR)", latitude: 40.7128, longitude: -74.0060),
        "ord": .init(zh: "Vultr 芝加哥 (ORD)", en: "Vultr Chicago (ORD)", latitude: 41.8781, longitude: -87.6298),
        "dfw": .init(zh: "Vultr 达拉斯 (DFW)", en: "Vultr Dallas (DFW)", latitude: 32.7767, longitude: -96.7970),
        "sea": .init(zh: "Vultr 西雅图 (SEA)", en: "Vultr Seattle (SEA)", latitude: 47.6062, longitude: -122.3321),
        "lax": .init(zh: "Vultr 洛杉矶 (LAX)", en: "Vultr Los Angeles (LAX)", latitude: 34.0522, longitude: -118.2437),
        "sjc": .init(zh: "Vultr 硅谷 (SJC)", en: "Vultr Silicon Valley (SJC)", latitude: 37.3382, longitude: -121.8863),
        "atl": .init(zh: "Vultr 亚特兰大 (ATL)", en: "Vultr Atlanta (ATL)", latitude: 33.7490, longitude: -84.3880),
        "mia": .init(zh: "Vultr 迈阿密 (MIA)", en: "Vultr Miami (MIA)", latitude: 25.7617, longitude: -80.1918),
        "hnl": .init(zh: "Vultr 檀香山 (HNL)", en: "Vultr Honolulu (HNL)", latitude: 21.3069, longitude: -157.8583),
        "yto": .init(zh: "Vultr 多伦多 (YTO)", en: "Vultr Toronto (YTO)", latitude: 43.6532, longitude: -79.3832),
        "mex": .init(zh: "Vultr 墨西哥城 (MEX)", en: "Vultr Mexico City (MEX)", latitude: 19.4326, longitude: -99.1332),
        "sao": .init(zh: "Vultr 圣保罗 (SAO)", en: "Vultr São Paulo (SAO)", latitude: -23.5505, longitude: -46.6333),
        "scl": .init(zh: "Vultr 圣地亚哥 (SCL)", en: "Vultr Santiago (SCL)", latitude: -33.4489, longitude: -70.6693),
        "ams": .init(zh: "Vultr 阿姆斯特丹 (AMS)", en: "Vultr Amsterdam (AMS)", latitude: 52.3676, longitude: 4.9041),
        "lhr": .init(zh: "Vultr 伦敦 (LHR)", en: "Vultr London (LHR)", latitude: 51.5074, longitude: -0.1278),
        "man": .init(zh: "Vultr 曼彻斯特 (MAN)", en: "Vultr Manchester (MAN)", latitude: 53.4808, longitude: -2.2426),
        "fra": .init(zh: "Vultr 法兰克福 (FRA)", en: "Vultr Frankfurt (FRA)", latitude: 50.1109, longitude: 8.6821),
        "cdg": .init(zh: "Vultr 巴黎 (CDG)", en: "Vultr Paris (CDG)", latitude: 48.8566, longitude: 2.3522),
        "waw": .init(zh: "Vultr 华沙 (WAW)", en: "Vultr Warsaw (WAW)", latitude: 52.2297, longitude: 21.0122),
        "mad": .init(zh: "Vultr 马德里 (MAD)", en: "Vultr Madrid (MAD)", latitude: 40.4168, longitude: -3.7038),
        "sto": .init(zh: "Vultr 斯德哥尔摩 (STO)", en: "Vultr Stockholm (STO)", latitude: 59.3293, longitude: 18.0686),
        "jnb": .init(zh: "Vultr 约翰内斯堡 (JNB)", en: "Vultr Johannesburg (JNB)", latitude: -26.2041, longitude: 28.0473)
    ]

    /// 根据 Vultr 机房代码（IATA，如 nrt/sgp/lax/fra）匹配精确坐标
    static func vultrCoordinate(for code: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let key = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let hit = vultrRegionMap[key] {
            return (hit.localizedName, hit.latitude, hit.longitude)
        }
        return ("Vultr \(key.uppercased())", 40.7128, -74.0060)
    }

    private static let awsRegionMap: [String: BilingualRegionEntry] = [
        "us-east-1": .init(zh: "AWS us-east-1 弗吉尼亚", en: "AWS us-east-1 N. Virginia", latitude: 39.0438, longitude: -77.4874),
        "us-east-2": .init(zh: "AWS us-east-2 俄亥俄", en: "AWS us-east-2 Ohio", latitude: 39.9612, longitude: -82.9988),
        "us-west-1": .init(zh: "AWS us-west-1 北加州", en: "AWS us-west-1 N. California", latitude: 37.3382, longitude: -121.8863),
        "us-west-2": .init(zh: "AWS us-west-2 俄勒冈", en: "AWS us-west-2 Oregon", latitude: 45.8400, longitude: -119.7000),
        "ca-central-1": .init(zh: "AWS 蒙特利尔", en: "AWS Montreal", latitude: 45.5017, longitude: -73.5673),
        "ca-west-1": .init(zh: "AWS 卡尔加里", en: "AWS Calgary", latitude: 51.0447, longitude: -114.0719),
        "sa-east-1": .init(zh: "AWS 圣保罗", en: "AWS São Paulo", latitude: -23.5505, longitude: -46.6333),
        "eu-west-1": .init(zh: "AWS 爱尔兰", en: "AWS Ireland", latitude: 53.3498, longitude: -6.2603),
        "eu-west-2": .init(zh: "AWS 伦敦", en: "AWS London", latitude: 51.5074, longitude: -0.1278),
        "eu-west-3": .init(zh: "AWS 巴黎", en: "AWS Paris", latitude: 48.8566, longitude: 2.3522),
        "eu-central-1": .init(zh: "AWS 法兰克福", en: "AWS Frankfurt", latitude: 50.1109, longitude: 8.6821),
        "eu-central-2": .init(zh: "AWS 苏黎世", en: "AWS Zurich", latitude: 47.3769, longitude: 8.5417),
        "eu-north-1": .init(zh: "AWS 斯德哥尔摩", en: "AWS Stockholm", latitude: 59.3293, longitude: 18.0686),
        "eu-south-1": .init(zh: "AWS 米兰", en: "AWS Milan", latitude: 45.4642, longitude: 9.1900),
        "eu-south-2": .init(zh: "AWS 西班牙", en: "AWS Spain", latitude: 41.6488, longitude: -0.8891),
        "ap-east-1": .init(zh: "AWS 香港", en: "AWS Hong Kong", latitude: 22.3193, longitude: 114.1694),
        "ap-northeast-1": .init(zh: "AWS 东京", en: "AWS Tokyo", latitude: 35.6895, longitude: 139.6917),
        "ap-northeast-2": .init(zh: "AWS 首尔", en: "AWS Seoul", latitude: 37.5665, longitude: 126.9780),
        "ap-northeast-3": .init(zh: "AWS 大阪", en: "AWS Osaka", latitude: 34.6937, longitude: 135.5023),
        "ap-southeast-1": .init(zh: "AWS 新加坡", en: "AWS Singapore", latitude: 1.2897, longitude: 103.8501),
        "ap-southeast-2": .init(zh: "AWS 悉尼", en: "AWS Sydney", latitude: -33.8688, longitude: 151.2093),
        "ap-southeast-3": .init(zh: "AWS 雅加达", en: "AWS Jakarta", latitude: -6.2088, longitude: 106.8456),
        "ap-southeast-4": .init(zh: "AWS 墨尔本", en: "AWS Melbourne", latitude: -37.8136, longitude: 144.9631),
        "ap-south-1": .init(zh: "AWS 孟买", en: "AWS Mumbai", latitude: 19.0760, longitude: 72.8777),
        "ap-south-2": .init(zh: "AWS 海得拉巴", en: "AWS Hyderabad", latitude: 17.3850, longitude: 78.4867),
        "me-south-1": .init(zh: "AWS 巴林", en: "AWS Bahrain", latitude: 26.0667, longitude: 50.5577),
        "me-central-1": .init(zh: "AWS 阿联酋", en: "AWS UAE", latitude: 24.4539, longitude: 54.3773),
        "il-central-1": .init(zh: "AWS 特拉维夫", en: "AWS Tel Aviv", latitude: 32.0853, longitude: 34.7818),
        "af-south-1": .init(zh: "AWS 开普敦", en: "AWS Cape Town", latitude: -33.9249, longitude: 18.4241)
    ]

    /// 根据 AWS region（如 us-east-1 / ap-northeast-1）匹配精确坐标
    static func awsCoordinate(for region: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let key = region.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let hit = awsRegionMap[key] {
            return (hit.localizedName, hit.latitude, hit.longitude)
        }
        return ("AWS \(key)", 39.0438, -77.4874)
    }

    private static let aliyunRegionMap: [String: BilingualRegionEntry] = [
        "cn-hongkong": .init(zh: "阿里云 中国香港", en: "Alibaba Cloud Hong Kong", latitude: 22.3193, longitude: 114.1694),
        "cn-hangzhou": .init(zh: "阿里云 华东1 杭州", en: "Alibaba Cloud Hangzhou", latitude: 30.2741, longitude: 120.1551),
        "cn-shanghai": .init(zh: "阿里云 华东2 上海", en: "Alibaba Cloud Shanghai", latitude: 31.2304, longitude: 121.4737),
        "cn-nanjing": .init(zh: "阿里云 华东5 南京", en: "Alibaba Cloud Nanjing", latitude: 32.0603, longitude: 118.7969),
        "cn-fuzhou": .init(zh: "阿里云 华东6 福州", en: "Alibaba Cloud Fuzhou", latitude: 26.0745, longitude: 119.2965),
        "cn-qingdao": .init(zh: "阿里云 华北1 青岛", en: "Alibaba Cloud Qingdao", latitude: 36.0671, longitude: 120.3826),
        "cn-beijing": .init(zh: "阿里云 华北2 北京", en: "Alibaba Cloud Beijing", latitude: 39.9042, longitude: 116.4074),
        "cn-zhangjiakou": .init(zh: "阿里云 华北3 张家口", en: "Alibaba Cloud Zhangjiakou", latitude: 40.8244, longitude: 114.8875),
        "cn-huhehaote": .init(zh: "阿里云 华北5 呼和浩特", en: "Alibaba Cloud Hohhot", latitude: 40.8426, longitude: 111.7492),
        "cn-wulanchabu": .init(zh: "阿里云 华北6 乌兰察布", en: "Alibaba Cloud Ulanqab", latitude: 41.0341, longitude: 113.1145),
        "cn-shenzhen": .init(zh: "阿里云 华南1 深圳", en: "Alibaba Cloud Shenzhen", latitude: 22.5431, longitude: 114.0579),
        "cn-heyuan": .init(zh: "阿里云 华南2 河源", en: "Alibaba Cloud Heyuan", latitude: 23.7435, longitude: 114.7004),
        "cn-guangzhou": .init(zh: "阿里云 华南3 广州", en: "Alibaba Cloud Guangzhou", latitude: 23.1291, longitude: 113.2644),
        "cn-chengdu": .init(zh: "阿里云 西南1 成都", en: "Alibaba Cloud Chengdu", latitude: 30.5728, longitude: 104.0668),
        "ap-southeast-1": .init(zh: "阿里云 新加坡", en: "Alibaba Cloud Singapore", latitude: 1.3521, longitude: 103.8198),
        "ap-southeast-2": .init(zh: "阿里云 悉尼", en: "Alibaba Cloud Sydney", latitude: -33.8688, longitude: 151.2093),
        "ap-southeast-3": .init(zh: "阿里云 吉隆坡", en: "Alibaba Cloud Kuala Lumpur", latitude: 3.1390, longitude: 101.6869),
        "ap-southeast-5": .init(zh: "阿里云 雅加达", en: "Alibaba Cloud Jakarta", latitude: -6.2088, longitude: 106.8456),
        "ap-southeast-6": .init(zh: "阿里云 马尼拉", en: "Alibaba Cloud Manila", latitude: 14.5995, longitude: 120.9842),
        "ap-southeast-7": .init(zh: "阿里云 曼谷", en: "Alibaba Cloud Bangkok", latitude: 13.7563, longitude: 100.5018),
        "ap-northeast-1": .init(zh: "阿里云 东京", en: "Alibaba Cloud Tokyo", latitude: 35.6762, longitude: 139.6503),
        "ap-northeast-2": .init(zh: "阿里云 首尔", en: "Alibaba Cloud Seoul", latitude: 37.5665, longitude: 126.9780),
        "us-west-1": .init(zh: "阿里云 美国硅谷", en: "Alibaba Cloud Silicon Valley", latitude: 37.3382, longitude: -121.8863),
        "us-east-1": .init(zh: "阿里云 美国弗吉尼亚", en: "Alibaba Cloud Virginia", latitude: 39.0438, longitude: -77.4874),
        "eu-central-1": .init(zh: "阿里云 德国法兰克福", en: "Alibaba Cloud Frankfurt", latitude: 50.1109, longitude: 8.6821),
        "eu-west-1": .init(zh: "阿里云 英国伦敦", en: "Alibaba Cloud London", latitude: 51.5074, longitude: -0.1278),
        "me-east-1": .init(zh: "阿里云 迪拜", en: "Alibaba Cloud Dubai", latitude: 25.2048, longitude: 55.2708),
        "me-central-1": .init(zh: "阿里云 利雅得", en: "Alibaba Cloud Riyadh", latitude: 24.7136, longitude: 46.6753)
    ]

    /// 根据阿里云 regionId（如 cn-hongkong / ap-southeast-1 / cn-hangzhou）匹配精确坐标
    static func aliyunCoordinate(for regionId: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let key = regionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let hit = aliyunRegionMap[key] {
            return (hit.localizedName, hit.latitude, hit.longitude)
        }
        let prefix = L10n.isEnglish ? "Alibaba Cloud" : "阿里云"
        return ("\(prefix) \(key)", 30.2741, 120.1551)
    }

    private static let azureRegionMap: [String: BilingualRegionEntry] = [
        // Azure China (世纪互联 21Vianet)
        "chinaeast": .init(zh: "Azure 中国东部 上海", en: "Azure China East Shanghai", latitude: 31.2304, longitude: 121.4737),
        "chinaeast2": .init(zh: "Azure 中国东部 2 上海", en: "Azure China East 2 Shanghai", latitude: 31.2304, longitude: 121.4737),
        "chinaeast3": .init(zh: "Azure 中国东部 3 南通", en: "Azure China East 3 Nantong", latitude: 31.9802, longitude: 120.8943),
        "chinanorth": .init(zh: "Azure 中国北部 北京", en: "Azure China North Beijing", latitude: 39.9042, longitude: 116.4074),
        "chinanorth2": .init(zh: "Azure 中国北部 2 北京", en: "Azure China North 2 Beijing", latitude: 39.9042, longitude: 116.4074),
        "chinanorth3": .init(zh: "Azure 中国北部 3 河北", en: "Azure China North 3 Hebei", latitude: 40.8244, longitude: 114.8875),

        // Azure Global - Americas
        "eastus": .init(zh: "Azure East US 弗吉尼亚", en: "Azure East US Virginia", latitude: 37.3719, longitude: -79.8164),
        "eastus2": .init(zh: "Azure East US 2 弗吉尼亚", en: "Azure East US 2 Virginia", latitude: 36.6681, longitude: -78.3889),
        "westus": .init(zh: "Azure West US 加州", en: "Azure West US California", latitude: 37.7830, longitude: -122.4170),
        "westus2": .init(zh: "Azure West US 2 华盛顿", en: "Azure West US 2 Washington", latitude: 47.2330, longitude: -119.8520),
        "westus3": .init(zh: "Azure West US 3 凤凰城", en: "Azure West US 3 Phoenix", latitude: 33.4484, longitude: -112.0740),
        "centralus": .init(zh: "Azure Central US 爱荷华", en: "Azure Central US Iowa", latitude: 41.5908, longitude: -93.6208),
        "northcentralus": .init(zh: "Azure North Central US 伊利诺伊", en: "Azure North Central US Illinois", latitude: 41.8819, longitude: -87.6278),
        "southcentralus": .init(zh: "Azure South Central US 德克萨斯", en: "Azure South Central US Texas", latitude: 29.4167, longitude: -98.5000),
        "westcentralus": .init(zh: "Azure West Central US 怀俄明", en: "Azure West Central US Wyoming", latitude: 40.8900, longitude: -110.2340),
        "canadacentral": .init(zh: "Azure 多伦多", en: "Azure Canada Central", latitude: 43.6532, longitude: -79.3832),
        "canadaeast": .init(zh: "Azure 魁北克", en: "Azure Canada East", latitude: 46.8170, longitude: -71.2170),
        "brazilsouth": .init(zh: "Azure 圣保罗", en: "Azure Brazil South", latitude: -23.5500, longitude: -46.6330),
        "mexicocentral": .init(zh: "Azure 墨西哥中部", en: "Azure Mexico Central", latitude: 20.5888, longitude: -100.3899),

        // Azure Global - Europe
        "uksouth": .init(zh: "Azure 英国南部 伦敦", en: "Azure UK South London", latitude: 51.5074, longitude: -0.1278),
        "ukwest": .init(zh: "Azure 英国西部 卡迪夫", en: "Azure UK West Cardiff", latitude: 51.4816, longitude: -3.1791),
        "westeurope": .init(zh: "Azure 西欧 荷兰", en: "Azure West Europe Netherlands", latitude: 52.3667, longitude: 4.9000),
        "northeurope": .init(zh: "Azure 北欧 爱尔兰", en: "Azure North Europe Ireland", latitude: 53.3478, longitude: -6.2597),
        "francecentral": .init(zh: "Azure 法国中部 巴黎", en: "Azure France Central Paris", latitude: 48.8566, longitude: 2.3522),
        "germanywestcentral": .init(zh: "Azure 德国法兰克福", en: "Azure Germany West Central", latitude: 50.1109, longitude: 8.6821),
        "switzerlandnorth": .init(zh: "Azure 瑞士苏黎世", en: "Azure Switzerland North", latitude: 47.3769, longitude: 8.5417),
        "swedencentral": .init(zh: "Azure 瑞典中部", en: "Azure Sweden Central", latitude: 60.6749, longitude: 17.1413),
        "norwayeast": .init(zh: "Azure 挪威奥斯陆", en: "Azure Norway East", latitude: 59.9139, longitude: 10.7522),
        "polandcentral": .init(zh: "Azure 波兰华沙", en: "Azure Poland Central", latitude: 52.2297, longitude: 21.0122),
        "italynorth": .init(zh: "Azure 意大利米兰", en: "Azure Italy North", latitude: 45.4642, longitude: 9.1900),
        "spaincentral": .init(zh: "Azure 西班牙马德里", en: "Azure Spain Central", latitude: 40.4168, longitude: -3.7038),

        // Azure Global - Asia Pacific & Middle East & Africa
        "eastasia": .init(zh: "Azure 东亚 中国香港", en: "Azure East Asia Hong Kong", latitude: 22.2670, longitude: 114.1880),
        "southeastasia": .init(zh: "Azure 东南亚 新加坡", en: "Azure Southeast Asia Singapore", latitude: 1.2830, longitude: 103.8330),
        "japaneast": .init(zh: "Azure 日本东部 东京", en: "Azure Japan East Tokyo", latitude: 35.6800, longitude: 139.7700),
        "japanwest": .init(zh: "Azure 日本西部 大阪", en: "Azure Japan West Osaka", latitude: 34.6939, longitude: 135.5022),
        "koreacentral": .init(zh: "Azure 韩国首尔", en: "Azure Korea Central Seoul", latitude: 37.5665, longitude: 126.9780),
        "koreasouth": .init(zh: "Azure 韩国釜山", en: "Azure Korea South Busan", latitude: 35.1796, longitude: 129.0756),
        "australiaeast": .init(zh: "Azure 澳大利亚悉尼", en: "Azure Australia East Sydney", latitude: -33.8600, longitude: 151.2094),
        "australiasoutheast": .init(zh: "Azure 澳大利亚墨尔本", en: "Azure Australia Southeast Melbourne", latitude: -37.8136, longitude: 144.9631),
        "centralindia": .init(zh: "Azure 印度浦那", en: "Azure Central India Pune", latitude: 18.5204, longitude: 73.8567),
        "southindia": .init(zh: "Azure 印度金奈", en: "Azure South India Chennai", latitude: 13.0827, longitude: 80.2707),
        "westindia": .init(zh: "Azure 印度孟买", en: "Azure West India Mumbai", latitude: 19.0760, longitude: 72.8777),
        "indonesiacentral": .init(zh: "Azure 印尼雅加达", en: "Azure Indonesia Central", latitude: -6.2088, longitude: 106.8456),
        "malaysiawest": .init(zh: "Azure 马来西亚吉隆坡", en: "Azure Malaysia West", latitude: 3.1390, longitude: 101.6869),
        "newzealandnorth": .init(zh: "Azure 新西兰奥克兰", en: "Azure New Zealand North", latitude: -36.8485, longitude: 174.7633),
        "uaenorth": .init(zh: "Azure 阿联酋迪拜", en: "Azure UAE North Dubai", latitude: 25.2667, longitude: 55.3167),
        "qatarcentral": .init(zh: "Azure 卡塔尔多哈", en: "Azure Qatar Central", latitude: 25.2854, longitude: 51.5310),
        "israelcentral": .init(zh: "Azure 以色列中部", en: "Azure Israel Central", latitude: 32.0853, longitude: 34.7818),
        "southafricanorth": .init(zh: "Azure 南非约翰内斯堡", en: "Azure South Africa North", latitude: -26.2041, longitude: 28.0473)
    ]

    /// 根据 Azure location（如 eastus / eastasia / chinaeast2 / "China East 2"）匹配精确坐标
    static func azureCoordinate(
        for location: String,
        environment: AzureCloudEnvironment = .global
    ) -> (regionName: String, latitude: Double, longitude: Double) {
        let normalized = location
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: "_", with: "")
        if let hit = azureRegionMap[normalized] {
            return (hit.localizedName, hit.latitude, hit.longitude)
        }
        let fallbackLat = environment == .china ? 31.2304 : 37.3719
        let fallbackLon = environment == .china ? 121.4737 : -79.8164
        let clean = location.trimmingCharacters(in: .whitespacesAndNewlines)
        return ("Azure \(clean.isEmpty ? environment.shortLabel : clean)", fallbackLat, fallbackLon)
    }

    // MARK: - 历史已存位置名称的双语实时本地化（兼容已持久化节点）

    private static let exactRegionMaps: (zhToEn: [String: String], enToZh: [String: String]) = {
        var zhToEn: [String: String] = [
            "自定义机房": "Custom Location",
            "自定义位置": "Custom Location",
            "IP 定位": "IP Location"
        ]
        var enToZh: [String: String] = [
            "Custom Location": "自定义位置",
            "IP Location": "IP 定位"
        ]

        func register(zh: String, en: String) {
            if zhToEn[zh] == nil { zhToEn[zh] = en }
            if enToZh[en] == nil { enToZh[en] = zh }
        }

        for preset in allPresets {
            if let en = englishNames[preset.id] {
                register(zh: preset.displayName, en: en.displayName)
                register(zh: preset.city, en: en.city)
            }
        }
        for entry in awsRegionMap.values { register(zh: entry.zh, en: entry.en) }
        for entry in gcpRegionMap.values { register(zh: entry.zh, en: entry.en) }
        for entry in azureRegionMap.values { register(zh: entry.zh, en: entry.en) }
        for entry in aliyunRegionMap.values { register(zh: entry.zh, en: entry.en) }
        for entry in vultrRegionMap.values { register(zh: entry.zh, en: entry.en) }

        return (zhToEn, enToZh)
    }()

    private static let geoSegmentMaps: (zhToEn: [String: String], enToZh: [String: String]) = {
        let zhLocale = Locale(identifier: "zh-Hans")
        let enLocale = Locale(identifier: "en")

        var zhToEn: [String: String] = [:]
        var enToZh: [String: String] = [:]

        for region in Locale.Region.isoRegions {
            let code = region.identifier
            guard code.count == 2 else { continue }
            if let zhName = zhLocale.localizedString(forRegionCode: code),
               let enName = enLocale.localizedString(forRegionCode: code),
               !zhName.isEmpty, !enName.isEmpty {
                zhToEn[zhName] = enName
                enToZh[enName.lowercased()] = zhName
            }
        }

        // 常见简写与高频地名覆盖，确保简洁自然
        let explicitZhToEn: [String: String] = [
            "美国": "United States",
            "中国": "China",
            "中国大陆": "China",
            "中国香港": "Hong Kong",
            "香港": "Hong Kong",
            "中国香港特别行政区": "Hong Kong",
            "中国澳门": "Macau",
            "澳门": "Macau",
            "中国澳门特别行政区": "Macau",
            "台湾": "Taiwan",
            "中国台湾": "Taiwan",
            "日本": "Japan",
            "新加坡": "Singapore",
            "韩国": "South Korea",
            "英国": "United Kingdom",
            "德国": "Germany",
            "法国": "France",
            "荷兰": "Netherlands",
            "澳大利亚": "Australia",
            "加拿大": "Canada",
            "印度": "India",
            "巴西": "Brazil",
            "南非": "South Africa",
            "俄勒冈": "Oregon",
            "加利福尼亚": "California",
            "加州": "California",
            "弗吉尼亚": "Virginia",
            "爱荷华": "Iowa",
            "南卡罗来纳": "South Carolina",
            "纽约": "New York",
            "旧金山": "San Francisco",
            "洛杉矶": "Los Angeles",
            "圣何塞": "San Jose",
            "西雅图": "Seattle",
            "亚特兰大": "Atlanta",
            "达拉斯": "Dallas",
            "硅谷": "Silicon Valley",
            "东京": "Tokyo",
            "大阪": "Osaka",
            "首尔": "Seoul",
            "法兰克福": "Frankfurt",
            "伦敦": "London",
            "阿姆斯特丹": "Amsterdam",
            "巴黎": "Paris",
            "悉尼": "Sydney",
            "多伦多": "Toronto",
            "班加罗尔": "Bangalore",
            "杭州": "Hangzhou",
            "上海": "Shanghai",
            "北京": "Beijing",
            "深圳": "Shenzhen",
            "广州": "Guangzhou",
            "成都": "Chengdu"
        ]
        for (zh, en) in explicitZhToEn {
            zhToEn[zh] = en
        }

        let explicitEnToZh: [String: String] = [
            "united states": "美国",
            "usa": "美国",
            "us": "美国",
            "china": "中国",
            "china mainland": "中国大陆",
            "hong kong": "中国香港",
            "macau": "中国澳门",
            "taiwan": "台湾",
            "japan": "日本",
            "singapore": "新加坡",
            "south korea": "韩国",
            "united kingdom": "英国",
            "uk": "英国",
            "germany": "德国",
            "france": "法国",
            "netherlands": "荷兰",
            "australia": "澳大利亚",
            "canada": "加拿大",
            "india": "印度",
            "brazil": "巴西",
            "south africa": "南非"
        ]
        for (en, zh) in explicitEnToZh {
            enToZh[en] = zh
        }

        return (zhToEn, enToZh)
    }()

    /// 将已保存的 `regionName` 按当前语言动态本地化显示（不破坏自定义文本与原有持久化数据）
    static func localizeRegionName(_ raw: String, english: Bool = L10n.isEnglish) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return raw }

        // 1. 精确匹配预设与各云机房全称
        if english, let hit = exactRegionMaps.zhToEn[trimmed] {
            return hit
        }
        if !english, let hit = exactRegionMaps.enToZh[trimmed] {
            return hit
        }

        // 2. 动态 DigitalOcean 格式（如 "DigitalOcean NYC1 纽约" <-> "DigitalOcean NYC1 New York"）
        if trimmed.hasPrefix("DigitalOcean ") {
            let suffix = String(trimmed.dropFirst("DigitalOcean ".count))
            let parts = suffix.split(separator: " ", maxSplits: 1).map(String.init)
            if parts.count == 2 {
                let code = parts[0]
                let cityPart = parts[1]
                let prefix = String(code.prefix(3)).lowercased()
                if let hit = doCityByPrefix[prefix] {
                    if english, cityPart == hit.zh {
                        return "DigitalOcean \(code) \(hit.en)"
                    } else if !english, cityPart.caseInsensitiveCompare(hit.en) == .orderedSame {
                        return "DigitalOcean \(code) \(hit.zh)"
                    }
                }
            }
        }

        // 3. 阿里云兜底前缀（如 "阿里云 cn-xxx" <-> "Alibaba Cloud cn-xxx"）
        if english, trimmed.hasPrefix("阿里云 ") {
            return "Alibaba Cloud " + trimmed.dropFirst("阿里云 ".count)
        }
        if !english, trimmed.hasPrefix("Alibaba Cloud ") {
            return "阿里云 " + trimmed.dropFirst("Alibaba Cloud ".count)
        }

        // 4. GeoIP 逗号分隔格式（如 "The Dalles, Oregon, 美国" <-> "The Dalles, Oregon, United States"）
        if trimmed.contains(",") {
            let parts = trimmed.split(separator: ",", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            var changed = false
            let mapped = parts.map { part -> String in
                if let translated = translateGeoSegment(part, english: english) {
                    changed = true
                    return translated
                }
                return part
            }
            if changed {
                return mapped.joined(separator: ", ")
            }
        }

        // 5. 中点分隔格式（如 "美国 · 俄勒冈"）
        if trimmed.contains("·") {
            let parts = trimmed.split(separator: "·", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            var changed = false
            let mapped = parts.map { part -> String in
                if let translated = translateGeoSegment(part, english: english) {
                    changed = true
                    return translated
                }
                return part
            }
            if changed {
                return mapped.joined(separator: " · ")
            }
        }

        // 6. 单段国家/城市词（如单独存储了 "美国" / "United States"）
        if let translated = translateGeoSegment(trimmed, english: english) {
            return translated
        }

        return trimmed
    }

    private static func translateGeoSegment(_ segment: String, english: Bool) -> String? {
        guard !segment.isEmpty else { return nil }
        if english {
            return geoSegmentMaps.zhToEn[segment]
        } else {
            return geoSegmentMaps.enToZh[segment.lowercased()]
        }
    }
}
