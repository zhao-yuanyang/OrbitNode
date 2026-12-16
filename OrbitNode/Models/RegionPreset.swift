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
        "gcp-us-west1": ("GCP us-west1 Oregon", "The Dalles, Oregon"),
        "gcp-us-central1": ("GCP us-central1 Iowa", "Council Bluffs, Iowa"),
        "gcp-us-east1": ("GCP us-east1 South Carolina", "Moncks Corner, SC"),
        "gcp-asia-east1": ("GCP asia-east1 Taiwan", "Changhua, Taiwan"),
        "gcp-asia-northeast1": ("GCP asia-northeast1 Tokyo", "Tokyo, Japan"),
        "gcp-asia-southeast1": ("GCP asia-southeast1 Singapore", "Singapore"),
        "gcp-europe-west3": ("GCP europe-west3 Frankfurt", "Frankfurt, Germany"),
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
        "aws-us-east-1": ("AWS us-east-1 N. Virginia", "Virginia, USA"),
        "aws-us-west-2": ("AWS us-west-2 Oregon", "Oregon, USA"),
        "aws-ap-northeast-1": ("AWS ap-northeast-1 Tokyo", "Tokyo, Japan"),
        "aws-ap-southeast-1": ("AWS ap-southeast-1 Singapore", "Singapore"),
        "aws-eu-central-1": ("AWS eu-central-1 Frankfurt", "Frankfurt, Germany"),
        "aws-eu-west-2": ("AWS eu-west-2 London", "London, UK"),
        "aliyun-hk": ("Alibaba Cloud Hong Kong", "Hong Kong"),
        "aliyun-sg": ("Alibaba Cloud Singapore", "Singapore"),
        "aliyun-hz": ("Alibaba Cloud Hangzhou", "Hangzhou, China"),
        "aliyun-sh": ("Alibaba Cloud Shanghai", "Shanghai, China"),
        "aliyun-bj": ("Alibaba Cloud Beijing", "Beijing, China"),
        "aliyun-sz": ("Alibaba Cloud Shenzhen", "Shenzhen, China"),
        "aliyun-sv": ("Alibaba Cloud Silicon Valley", "San Jose, USA"),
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
        // GCP 常见机房
        RegionPreset(id: "gcp-us-west1", displayName: "GCP us-west1 俄勒冈", city: "俄勒冈 · The Dalles", continent: "北美洲", providerHint: .gcp, latitude: 45.5946, longitude: -121.1787),
        RegionPreset(id: "gcp-us-central1", displayName: "GCP us-central1 爱荷华", city: "爱荷华 · Council Bluffs", continent: "北美洲", providerHint: .gcp, latitude: 41.2619, longitude: -95.8608),
        RegionPreset(id: "gcp-us-east1", displayName: "GCP us-east1 南卡罗来纳", city: "南卡罗来纳 · Moncks Corner", continent: "北美洲", providerHint: .gcp, latitude: 33.1960, longitude: -80.0131),
        RegionPreset(id: "gcp-asia-east1", displayName: "GCP asia-east1 台湾彰化", city: "台湾彰化", continent: "亚洲", providerHint: .gcp, latitude: 24.0518, longitude: 120.5161),
        RegionPreset(id: "gcp-asia-northeast1", displayName: "GCP asia-northeast1 东京", city: "日本东京", continent: "亚洲", providerHint: .gcp, latitude: 35.6762, longitude: 139.6503),
        RegionPreset(id: "gcp-asia-southeast1", displayName: "GCP asia-southeast1 新加坡", city: "新加坡", continent: "亚洲", providerHint: .gcp, latitude: 1.3521, longitude: 103.8198),
        RegionPreset(id: "gcp-europe-west3", displayName: "GCP europe-west3 法兰克福", city: "德国法兰克福", continent: "欧洲", providerHint: .gcp, latitude: 50.1109, longitude: 8.6821),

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

        // AWS 常见机房
        RegionPreset(id: "aws-us-east-1", displayName: "AWS us-east-1 弗吉尼亚", city: "美国弗吉尼亚", continent: "北美洲", providerHint: .aws, latitude: 39.0438, longitude: -77.4874),
        RegionPreset(id: "aws-us-west-2", displayName: "AWS us-west-2 俄勒冈", city: "美国俄勒冈", continent: "北美洲", providerHint: .aws, latitude: 45.8400, longitude: -119.7000),
        RegionPreset(id: "aws-ap-northeast-1", displayName: "AWS ap-northeast-1 东京", city: "日本东京", continent: "亚洲", providerHint: .aws, latitude: 35.6895, longitude: 139.6917),
        RegionPreset(id: "aws-ap-southeast-1", displayName: "AWS ap-southeast-1 新加坡", city: "新加坡", continent: "亚洲", providerHint: .aws, latitude: 1.2897, longitude: 103.8501),
        RegionPreset(id: "aws-eu-central-1", displayName: "AWS eu-central-1 法兰克福", city: "德国法兰克福", continent: "欧洲", providerHint: .aws, latitude: 50.1109, longitude: 8.6821),
        RegionPreset(id: "aws-eu-west-2", displayName: "AWS eu-west-2 伦敦", city: "英国伦敦", continent: "欧洲", providerHint: .aws, latitude: 51.5074, longitude: -0.1278),

        // 阿里云常见机房
        RegionPreset(id: "aliyun-hk", displayName: "阿里云 中国香港", city: "中国香港", continent: "亚洲", providerHint: .aliyun, latitude: 22.3193, longitude: 114.1694),
        RegionPreset(id: "aliyun-sg", displayName: "阿里云 新加坡", city: "新加坡", continent: "亚洲", providerHint: .aliyun, latitude: 1.3521, longitude: 103.8198),
        RegionPreset(id: "aliyun-hz", displayName: "阿里云 华东1 杭州", city: "中国杭州", continent: "亚洲", providerHint: .aliyun, latitude: 30.2741, longitude: 120.1551),
        RegionPreset(id: "aliyun-sh", displayName: "阿里云 华东2 上海", city: "中国上海", continent: "亚洲", providerHint: .aliyun, latitude: 31.2304, longitude: 121.4737),
        RegionPreset(id: "aliyun-bj", displayName: "阿里云 华北2 北京", city: "中国北京", continent: "亚洲", providerHint: .aliyun, latitude: 39.9042, longitude: 116.4074),
        RegionPreset(id: "aliyun-sz", displayName: "阿里云 华南1 深圳", city: "中国深圳", continent: "亚洲", providerHint: .aliyun, latitude: 22.5431, longitude: 114.0579),
        RegionPreset(id: "aliyun-sv", displayName: "阿里云 美国硅谷", city: "美国圣何塞", continent: "北美洲", providerHint: .aliyun, latitude: 37.3382, longitude: -121.8863),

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

    /// 根据 DigitalOcean 区域 slug（如 nyc1/nyc3/sfo2/sfo3/sgp1/fra1/lon1/ams3/tor1/blr1/syd1/atl1）匹配精准坐标
    static func digitalOceanCoordinate(for slug: String, fallbackName: String? = nil) -> (regionName: String, latitude: Double, longitude: Double) {
        let code = slug.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let prefix = String(code.prefix(3))
        let upper = code.uppercased()

        switch prefix {
        case "nyc":
            return ("DigitalOcean \(upper) 纽约", 40.7128, -74.0060)
        case "sfo":
            return ("DigitalOcean \(upper) 旧金山", 37.7749, -122.4194)
        case "tor":
            return ("DigitalOcean \(upper) 多伦多", 43.6532, -79.3832)
        case "sgp":
            return ("DigitalOcean \(upper) 新加坡", 1.3521, 103.8198)
        case "blr":
            return ("DigitalOcean \(upper) 班加罗尔", 12.9716, 77.5946)
        case "lon":
            return ("DigitalOcean \(upper) 伦敦", 51.5074, -0.1278)
        case "fra":
            return ("DigitalOcean \(upper) 法兰克福", 50.1109, 8.6821)
        case "ams":
            return ("DigitalOcean \(upper) 阿姆斯特丹", 52.3676, 4.9041)
        case "syd":
            return ("DigitalOcean \(upper) 悉尼", -33.8688, 151.2093)
        case "atl":
            return ("DigitalOcean \(upper) 亚特兰大", 33.7490, -84.3880)
        default:
            let label = fallbackName?.isEmpty == false ? "DigitalOcean \(fallbackName!)" : "DigitalOcean \(upper)"
            return (label, 37.7749, -122.4194)
        }
    }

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

        let map: [String: (String, Double, Double)] = [
            "us-west1": ("GCP us-west1 俄勒冈", 45.5946, -121.1787),
            "us-west2": ("GCP us-west2 洛杉矶", 34.0522, -118.2437),
            "us-west3": ("GCP us-west3 盐湖城", 40.7608, -111.8910),
            "us-west4": ("GCP us-west4 拉斯维加斯", 36.1699, -115.1398),
            "us-central1": ("GCP us-central1 爱荷华", 41.2619, -95.8608),
            "us-east1": ("GCP us-east1 南卡罗来纳", 33.1960, -80.0131),
            "us-east4": ("GCP us-east4 北弗吉尼亚", 39.0438, -77.4874),
            "us-east5": ("GCP us-east5 哥伦布", 39.9612, -82.9988),
            "us-south1": ("GCP us-south1 达拉斯", 32.7767, -96.7970),
            "northamerica-northeast1": ("GCP 蒙特利尔", 45.5017, -73.5673),
            "northamerica-northeast2": ("GCP 多伦多", 43.6532, -79.3832),
            "southamerica-east1": ("GCP 圣保罗", -23.5505, -46.6333),
            "southamerica-west1": ("GCP 圣地亚哥", -33.4489, -70.6693),
            "europe-west1": ("GCP 比利时", 50.4542, 3.8184),
            "europe-west2": ("GCP 伦敦", 51.5074, -0.1278),
            "europe-west3": ("GCP 法兰克福", 50.1109, 8.6821),
            "europe-west4": ("GCP 荷兰", 53.4400, 6.8350),
            "europe-west6": ("GCP 苏黎世", 47.3769, 8.5417),
            "europe-west8": ("GCP 米兰", 45.4642, 9.1900),
            "europe-west9": ("GCP 巴黎", 48.8566, 2.3522),
            "europe-west10": ("GCP 柏林", 52.5200, 13.4050),
            "europe-west12": ("GCP 都灵", 45.0703, 7.6869),
            "europe-north1": ("GCP 芬兰", 60.5693, 27.1878),
            "europe-central2": ("GCP 华沙", 52.2297, 21.0122),
            "europe-southwest1": ("GCP 马德里", 40.4168, -3.7038),
            "asia-east1": ("GCP asia-east1 台湾彰化", 24.0518, 120.5161),
            "asia-east2": ("GCP asia-east2 香港", 22.3193, 114.1694),
            "asia-northeast1": ("GCP asia-northeast1 东京", 35.6762, 139.6503),
            "asia-northeast2": ("GCP asia-northeast2 大阪", 34.6937, 135.5023),
            "asia-northeast3": ("GCP asia-northeast3 首尔", 37.5665, 126.9780),
            "asia-southeast1": ("GCP asia-southeast1 新加坡", 1.3521, 103.8198),
            "asia-southeast2": ("GCP asia-southeast2 雅加达", -6.2088, 106.8456),
            "asia-south1": ("GCP asia-south1 孟买", 19.0760, 72.8777),
            "asia-south2": ("GCP asia-south2 德里", 28.6139, 77.2090),
            "australia-southeast1": ("GCP 悉尼", -33.8688, 151.2093),
            "australia-southeast2": ("GCP 墨尔本", -37.8136, 144.9631),
            "me-west1": ("GCP 特拉维夫", 32.0853, 34.7818),
            "me-central1": ("GCP 多哈", 25.2854, 51.5310),
            "me-central2": ("GCP 达曼", 26.4207, 50.0888),
            "africa-south1": ("GCP 约翰内斯堡", -26.2041, 28.0473)
        ]

        if let hit = map[region] {
            return hit
        }
        return ("GCP \(region)", 37.4220, -122.0841)
    }

    /// 根据 Vultr 机房代码（IATA，如 nrt/sgp/lax/fra）匹配精确坐标
    static func vultrCoordinate(for code: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let key = code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let map: [String: (String, Double, Double)] = [
            "nrt": ("Vultr 东京 (NRT)", 35.6762, 139.6503),
            "itm": ("Vultr 大阪 (ITM)", 34.6937, 135.5023),
            "sgp": ("Vultr 新加坡 (SGP)", 1.3521, 103.8198),
            "icn": ("Vultr 首尔 (ICN)", 37.5665, 126.9780),
            "bom": ("Vultr 孟买 (BOM)", 19.0760, 72.8777),
            "del": ("Vultr 德里 (DEL)", 28.6139, 77.2090),
            "blr": ("Vultr 班加罗尔 (BLR)", 12.9716, 77.5946),
            "tlv": ("Vultr 特拉维夫 (TLV)", 32.0853, 34.7818),
            "syd": ("Vultr 悉尼 (SYD)", -33.8688, 151.2093),
            "mel": ("Vultr 墨尔本 (MEL)", -37.8136, 144.9631),
            "ewr": ("Vultr 纽约/新泽西 (EWR)", 40.7128, -74.0060),
            "ord": ("Vultr 芝加哥 (ORD)", 41.8781, -87.6298),
            "dfw": ("Vultr 达拉斯 (DFW)", 32.7767, -96.7970),
            "sea": ("Vultr 西雅图 (SEA)", 47.6062, -122.3321),
            "lax": ("Vultr 洛杉矶 (LAX)", 34.0522, -118.2437),
            "sjc": ("Vultr 硅谷 (SJC)", 37.3382, -121.8863),
            "atl": ("Vultr 亚特兰大 (ATL)", 33.7490, -84.3880),
            "mia": ("Vultr 迈阿密 (MIA)", 25.7617, -80.1918),
            "hnl": ("Vultr 檀香山 (HNL)", 21.3069, -157.8583),
            "yto": ("Vultr 多伦多 (YTO)", 43.6532, -79.3832),
            "mex": ("Vultr 墨西哥城 (MEX)", 19.4326, -99.1332),
            "sao": ("Vultr 圣保罗 (SAO)", -23.5505, -46.6333),
            "scl": ("Vultr 圣地亚哥 (SCL)", -33.4489, -70.6693),
            "ams": ("Vultr 阿姆斯特丹 (AMS)", 52.3676, 4.9041),
            "lhr": ("Vultr 伦敦 (LHR)", 51.5074, -0.1278),
            "man": ("Vultr 曼彻斯特 (MAN)", 53.4808, -2.2426),
            "fra": ("Vultr 法兰克福 (FRA)", 50.1109, 8.6821),
            "cdg": ("Vultr 巴黎 (CDG)", 48.8566, 2.3522),
            "waw": ("Vultr 华沙 (WAW)", 52.2297, 21.0122),
            "mad": ("Vultr 马德里 (MAD)", 40.4168, -3.7038),
            "sto": ("Vultr 斯德哥尔摩 (STO)", 59.3293, 18.0686),
            "jnb": ("Vultr 约翰内斯堡 (JNB)", -26.2041, 28.0473)
        ]

        if let hit = map[key] {
            return hit
        }
        return ("Vultr \(key.uppercased())", 40.7128, -74.0060)
    }

    /// 根据 AWS region（如 us-east-1 / ap-northeast-1）匹配精确坐标
    static func awsCoordinate(for region: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let key = region.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let map: [String: (String, Double, Double)] = [
            "us-east-1": ("AWS us-east-1 弗吉尼亚", 39.0438, -77.4874),
            "us-east-2": ("AWS us-east-2 俄亥俄", 39.9612, -82.9988),
            "us-west-1": ("AWS us-west-1 北加州", 37.3382, -121.8863),
            "us-west-2": ("AWS us-west-2 俄勒冈", 45.8400, -119.7000),
            "ca-central-1": ("AWS 蒙特利尔", 45.5017, -73.5673),
            "ca-west-1": ("AWS 卡尔加里", 51.0447, -114.0719),
            "sa-east-1": ("AWS 圣保罗", -23.5505, -46.6333),
            "eu-west-1": ("AWS 爱尔兰", 53.3498, -6.2603),
            "eu-west-2": ("AWS 伦敦", 51.5074, -0.1278),
            "eu-west-3": ("AWS 巴黎", 48.8566, 2.3522),
            "eu-central-1": ("AWS 法兰克福", 50.1109, 8.6821),
            "eu-central-2": ("AWS 苏黎世", 47.3769, 8.5417),
            "eu-north-1": ("AWS 斯德哥尔摩", 59.3293, 18.0686),
            "eu-south-1": ("AWS 米兰", 45.4642, 9.1900),
            "eu-south-2": ("AWS 西班牙", 41.6488, -0.8891),
            "ap-east-1": ("AWS 香港", 22.3193, 114.1694),
            "ap-northeast-1": ("AWS 东京", 35.6895, 139.6917),
            "ap-northeast-2": ("AWS 首尔", 37.5665, 126.9780),
            "ap-northeast-3": ("AWS 大阪", 34.6937, 135.5023),
            "ap-southeast-1": ("AWS 新加坡", 1.2897, 103.8501),
            "ap-southeast-2": ("AWS 悉尼", -33.8688, 151.2093),
            "ap-southeast-3": ("AWS 雅加达", -6.2088, 106.8456),
            "ap-southeast-4": ("AWS 墨尔本", -37.8136, 144.9631),
            "ap-south-1": ("AWS 孟买", 19.0760, 72.8777),
            "ap-south-2": ("AWS 海得拉巴", 17.3850, 78.4867),
            "me-south-1": ("AWS 巴林", 26.0667, 50.5577),
            "me-central-1": ("AWS 阿联酋", 24.4539, 54.3773),
            "il-central-1": ("AWS 特拉维夫", 32.0853, 34.7818),
            "af-south-1": ("AWS 开普敦", -33.9249, 18.4241)
        ]

        if let hit = map[key] {
            return hit
        }
        return ("AWS \(key)", 39.0438, -77.4874)
    }

    /// 根据阿里云 regionId（如 cn-hongkong / ap-southeast-1 / cn-hangzhou）匹配精确坐标
    static func aliyunCoordinate(for regionId: String) -> (regionName: String, latitude: Double, longitude: Double) {
        let key = regionId.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let map: [String: (String, Double, Double)] = [
            "cn-hongkong": ("阿里云 中国香港", 22.3193, 114.1694),
            "cn-hangzhou": ("阿里云 华东1 杭州", 30.2741, 120.1551),
            "cn-shanghai": ("阿里云 华东2 上海", 31.2304, 121.4737),
            "cn-nanjing": ("阿里云 华东5 南京", 32.0603, 118.7969),
            "cn-fuzhou": ("阿里云 华东6 福州", 26.0745, 119.2965),
            "cn-qingdao": ("阿里云 华北1 青岛", 36.0671, 120.3826),
            "cn-beijing": ("阿里云 华北2 北京", 39.9042, 116.4074),
            "cn-zhangjiakou": ("阿里云 华北3 张家口", 40.8244, 114.8875),
            "cn-huhehaote": ("阿里云 华北5 呼和浩特", 40.8426, 111.7492),
            "cn-wulanchabu": ("阿里云 华北6 乌兰察布", 41.0341, 113.1145),
            "cn-shenzhen": ("阿里云 华南1 深圳", 22.5431, 114.0579),
            "cn-heyuan": ("阿里云 华南2 河源", 23.7435, 114.7004),
            "cn-guangzhou": ("阿里云 华南3 广州", 23.1291, 113.2644),
            "cn-chengdu": ("阿里云 西南1 成都", 30.5728, 104.0668),
            "ap-southeast-1": ("阿里云 新加坡", 1.3521, 103.8198),
            "ap-southeast-2": ("阿里云 悉尼", -33.8688, 151.2093),
            "ap-southeast-3": ("阿里云 吉隆坡", 3.1390, 101.6869),
            "ap-southeast-5": ("阿里云 雅加达", -6.2088, 106.8456),
            "ap-southeast-6": ("阿里云 马尼拉", 14.5995, 120.9842),
            "ap-southeast-7": ("阿里云 曼谷", 13.7563, 100.5018),
            "ap-northeast-1": ("阿里云 东京", 35.6762, 139.6503),
            "ap-northeast-2": ("阿里云 首尔", 37.5665, 126.9780),
            "us-west-1": ("阿里云 美国硅谷", 37.3382, -121.8863),
            "us-east-1": ("阿里云 美国弗吉尼亚", 39.0438, -77.4874),
            "eu-central-1": ("阿里云 德国法兰克福", 50.1109, 8.6821),
            "eu-west-1": ("阿里云 英国伦敦", 51.5074, -0.1278),
            "me-east-1": ("阿里云 迪拜", 25.2048, 55.2708),
            "me-central-1": ("阿里云 利雅得", 24.7136, 46.6753)
        ]

        if let hit = map[key] {
            return hit
        }
        return ("阿里云 \(key)", 30.2741, 120.1551)
    }
}
