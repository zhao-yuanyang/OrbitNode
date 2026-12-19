# OrbitNode — iOS & Android 3D 虚拟服务器地球仪与云账单面板

[English](README.md) | **简体中文**

一款原生 **iOS（SwiftUI + MapKit，iOS 17.0+）** 与 **Android（Kotlin + Jetpack Compose + OpenGL ES 3.0，Android 8.0+）** 双端应用，在可交互的 3D 卫星地球上直观展示你租用的全球 VPS / 云主机分布、用户当前地理位置、实时 TCP 连通性与延迟、硬件配置、账单续费提醒，并原生支持 **AWS / GCP / Microsoft Azure（国际版 & 中国版世纪互联）/ 阿里云 / DigitalOcean / Vultr** 账单查询与服务器一键同步。

- **轻量原生架构 & 零地图密钥**：iOS 端仅使用 Apple 原生框架（`SwiftUI`、`MapKit`、`CoreLocation`、`Network`、`CryptoKit`、`Security`、`Foundation`、`UIKit`），零第三方依赖；Android 端采用纯 Kotlin + Jetpack Compose 与自研 OpenGL ES 3.0 3D 卫星地球（免密钥 `Esri World Imagery` 瓦片 + 离线暗黑程序化地球回退），无需申请任何 Google Maps / Mapbox 密钥。
- **免费自签名与直接安装**：iOS 端不依赖 Push Notifications、CloudKit、App Groups 等付费 Capability（免费 Apple ID 即可自签名）；Android 端可通过 Android Studio 或 Gradle 直接编译安装 APK。
- **中英双语界面（`zh-Hans` & `en`）**：默认自动跟随设备系统语言，也支持在「设置」中一键即时切换「跟随系统 / 简体中文 / English」。
- **纯本地隐私存储**：服务器列表保存在本地 JSON 文件；云厂商 API Token / 私钥加密存储在 iOS **Keychain** / **Android Keystore** 中，导出 JSON 备份绝不包含任何密钥。

---

## 核心功能

- **3D 卫星地球**启动时，薄荷绿光点描出圆环，完整的 OrbitNode 标志随即缩小并移至左上角。测速、定位、刷新账单或同步服务器时，圆环和光点绕着字母 N 一起旋转。开启「减弱动态效果」后，开屏标志在原位淡出，加载时圆环变为薄荷绿色。支持自由旋转、缩放、双击聚焦及一键复位全球视角。选中节点时，状态圆点的圆心始终对准实际经纬度。
- **地球仪上的「我的位置」（iPhone GPS / 本机公网 IP）**：支持通过 **iPhone 系统定位（CoreLocation 使用期间定位 + 反向地理编码）** 或 **本机公网 IP（免定位权限）** 在 3D 地球仪上标记你当前所在位置；点击位置光点可查看坐标、当前出口 IP / 运营商或 GPS 精度，以及与最近服务器节点的大圆距离。
- **按公网 IP 或域名定位**时，应用依次通过 HTTPS 查询 `ipinfo.io` → `api.ipapi.is` → `ipwho.is` → `get.geojs.io`，采用首个有效坐标，无需 API 密钥。单机更新、批量校准和云同步都按此顺序查询，并根据返回结果显示城市、州省和国家。也可从 50 个以上的云机房预设中选择位置，或手动微调坐标。
- **地球与服务器抽屉**。点左上角 OrbitNode 标志（或「全部测速」）可并发检测所有节点；右上角横排按钮打开云账单和设置，右侧竖排按钮用于定位自己和聚焦全部可见服务器。底部默认预览节点地址、延迟与费用，向下拖动把手可查看更多地图，向上展开可按厂商筛选。点「+」添加服务器时，顶部可直接进入「云厂商凭据管理」自动同步主机，下方用于手动添加单台服务器并保留已填草稿。
- **云账单与服务器一键同步**。看板按币种分别展示云端账单和本地预估月费。展开未接入的厂商即可打开对应的凭据页或接入指南。
  - **AWS**：原生 `CryptoKit` SigV4 签名，支持多区域免费同步 **EC2 + Lightsail**，以及独立手动按需查询 **Cost Explorer**（避免全局刷新触发约 `$0.01/次` 的 API 费用）。
  - **GCP**：Compute Engine 全局聚合接口一键同步（支持多项目 ID，免费，无需先开 BigQuery）；BigQuery Billing Export 实时查询本月原价、免费额度/赠金抵扣、净应付及服务/区域明细。
  - **Microsoft Azure（国际版 & 中国版世纪互联 21Vianet）**：原生 Entra ID 服务主体 OAuth2，同时独立支持 **Azure 国际版**（`management.azure.com`）与 **Azure 中国版世纪互联**（`management.chinacloudapi.cn`），免费拉取 **Cost Management** 本月服务消费明细，并一键同步 **ARM 虚拟机 + 网卡 + 公网 IP**。
  - **阿里云**：原生 `CryptoKit` ACS3-HMAC-SHA256 签名，支持免费拉取 **BSSOpenApi** 月账单与余额，以及多地域同步 **ECS + 轻量应用服务器（SWAS）**（自动带出实例到期时间以触发 `≤ 7` 天续费提醒）。
  - **DigitalOcean**：实时本月消耗、账户余额、账单流水 + 全量 Droplet 一键同步。
  - **Vultr**：本月待出账、账户余额、流水 + 实例与套餐月费一键同步。
- **服务器详情面板（Bottom Sheet）**：半屏/全屏拖拽（`.medium` / `.large`），含概览与延迟、公网 IP 一键复制（含 Toast 与触觉反馈）、按 IP 更新地理位置、CPU/内存/磁盘/月流量、账单与续费（距到期 `≤ 7` 天高亮提醒）、多行备注，以及单机测速、编辑、删除。
- **轻量级 TCP 探测**：使用 `Network.framework`（`NWConnection`）直连 `IP:Port` 发起 TCP 握手测速（3 秒超时），无需在服务器安装 Agent。
- **JSON 导入导出 & 示例数据**：首次启动内置 4 台跨洲示例服务器（支持一键清空与重新载入）；在「数据与设置 → JSON 导入与导出」中可以预览、复制或分享 JSON，复制 AI 模板，也可以批量导入 Markdown 代码块中的 JSON。

---

## 版本管理与代号体系

OrbitNode 采用 **语义化版本号（SemVer `MAJOR.MINOR.PATCH`）** + **轨道与航天高度系代号（Orbital Altitude Codenames）**，以「从入轨升空迈向深空」隐喻每个版本的演进：

| 版本号 | 代号 | 含义 | 状态 |
| :--- | :--- | :--- | :--- |
| **`v1.0.x`** | **`Kármán`**（卡门线） | 海拔 100 km 大气层与太空分界线，初代正式入轨 | 已发布 (`v1.0.1`) |
| **`v1.1.x`** | **`Perigee`**（近地点） | 轨道最贴近地球的精细打磨、效率提升与 Android 双端对齐 | **当前版本 (`v1.1.2`)** |
| **`v1.2.x`** | **`Apogee`**（远地点） | 轨道远端视野拓展与监控/分析增强 | 规划中 |
| **`v1.3.x`** | **`Helios`**（太阳同步轨道） | 全天候光照同步与自动化能力演进 | 规划中 |
| **`v2.0.x`** | **`Lagrange`**（拉格朗日点） | 跨代架构与多维空间体验升级 | 远景规划 |

- **Git Tag 规范**：统一使用纯语义化标签（如 `v1.0.0`），代号写入 Annotated Tag 注释、Release 标题（`OrbitNode v1.0.0 "Kármán"`）及 [CHANGELOG.md](CHANGELOG.md)。
- **Xcode 版本同步**：`MARKETING_VERSION` 对应 `MAJOR.MINOR.PATCH`，每次构建递增 `CURRENT_PROJECT_VERSION`。

---

## 项目目录结构

```text
OrbitNode/
├── README.md                       # 英文文档（主 README）
├── README_zh.md                    # 简体中文文档
├── CHANGELOG.md                    # 版本变更记录（Keep a Changelog）
├── AGENT.md                        # 面向 AI 编码代理的架构规范、约束与避坑指南
├── OrbitNode.xcodeproj             # Xcode 工程文件（开箱即编译）
├── OrbitNode/
│   ├── OrbitNodeApp.swift          # 应用入口（默认深色模式 + 双语环境注入）
│   ├── Models/                     # 数据模型、账单模型与全球机房坐标库
│   ├── Services/                   # TCP 探测、IP 定位、用户定位、本地化、Keychain 与 6 家云 API 客户端
│   ├── ViewModels/                 # MVVM 状态管理
│   ├── Views/                      # 3D 地球、抽屉、详情、表单、设置、账单与指南界面
│   └── Resources/
│       ├── Assets.xcassets         # OrbitNode-Minimal 1024×1024 AppIcon 与主题色
│       ├── zh-Hans.lproj/Localizable.strings
│       └── en.lproj/Localizable.strings
├── OrbitNodeTests/                 # 34 项 iOS 单元测试，覆盖启动与加载动画、用户位置、Azure 国际/中国版、抽屉、相机、双语、IP 定位、云 API 与存储
└── android/                        # 原生 Android 客户端（Kotlin + Jetpack Compose + OpenGL ES 3.0，API 26+）
    ├── app/src/main/kotlin/com/orbitnode/app/
    │   ├── globe/                  # 自研 OpenGL ES 3.0 3D 卫星地球、相机飞行与瓦片缓存
    │   ├── models/                 # Kotlinx Serialization 数据模型、账单模型与全球机房坐标库
    │   ├── services/               # TCP 探测、IP 定位、用户定位、本地化、Android Keystore 与 6 家云 API 客户端
    │   ├── viewmodels/             # 基于 Coroutines 的地球、表单与云账单 ViewModel
    │   └── ui/                     # Compose Material 3 页面、开屏动画、三档抽屉与状态栏组件
    └── app/src/test/               # 16 组 Android JUnit 单元测试，与 iOS 核心/地球/云 API/双语测试对齐
```

---

## 在 Xcode 中自签名安装到 iPhone 真机

### 环境要求
- macOS + **Xcode 15.0+**
- iPhone（系统版本 **iOS 17.0+**）及支持数据传输的数据线
- 个人 Apple ID（**免费 Apple ID 即可**，无需付费开发者计划）

### 安装步骤
1. **打开工程**：双击根目录下的 `OrbitNode.xcodeproj`。
2. **登录 Apple ID**：在 `Xcode -> Settings... -> Accounts` 添加你的 Apple ID。
3. **修改 Bundle Identifier（必须）**：
   - 点击左侧蓝标项目 `OrbitNode` → `TARGETS -> OrbitNode` → **`Signing & Capabilities`**。
   - 勾选 **`Automatically manage signing`**。
   - 将 `Bundle Identifier` 修改为全球唯一标识，例如 `com.<你的名字>.OrbitNode`。
4. **选择 Team**：在 **`Team`** 下拉框选择你的个人团队（`Personal Team`）。
5. **连接 iPhone 并开启开发者模式**：
   - 用支持数据传输的数据线连接 Mac，在 iPhone 上点「信任此电脑」。
   - 在 Xcode 顶部菜单打开 `Window -> Devices and Simulators` 确认识别到 iPhone（iOS 默认隐藏「开发者模式」，必须由 Xcode 触发连接后才会出现）。
   - 彻底关闭后台「设置」App 后重新打开 **`设置 -> 隐私与安全性 -> 开发者模式 -> 开启`** 并按提示重启。
6. **编译安装与信任证书**：
   - 在 Xcode 顶部设备栏选中你的 iPhone，按 **`⌘ + R`** 安装。
   - 首次打开若提示未受信任的开发者，在 iPhone **`设置 -> 通用 -> VPN 与设备管理`** 中点击你的 Apple ID 并选择 **`信任`**。

> 免费 Apple ID 自签名有效期为 **7 天**，到期后重新连接 Mac 在 Xcode 中按 `⌘ + R` 覆盖安装即可续期，**本地服务器数据与 Keychain 凭据不会丢失**。

---

## 编译与运行 Android 客户端

### 环境要求
- **Android Studio**（或 JDK 17+ 与 Android SDK Platform 37）
- 运行 **Android 8.0+（API 26+）** 且支持 OpenGL ES 3.0 的设备或模拟器

### 构建步骤
1. 使用 **Android Studio** 打开 `android/` 目录，或在终端执行：
   ```bash
   cd android
   ./gradlew testDebugUnitTest      # 运行全部 16 组 JUnit 单元测试
   ./gradlew assembleDebug          # 构建 Debug APK（或 assembleRelease 构建正式包）
   ```
2. 直接在 Android Studio 运行或安装生成的 APK 到手机，无需配置 Google Maps / Mapbox 密钥或 GMS 服务。

---

## 内置云厂商 API 接入指南

> App 内置了中英文可视化指南（入口：**顶栏账单图标 -> API 指南** 或 **数据与设置 → API 接入指南**）。请始终坚持**最小只读权限**原则；密钥仅存于本机 Keychain。

### 1. GCP（Compute Engine 一键同步 + BigQuery 实时净账单）
- **认证方式**：Service Account JSON（App 本地 `Security.framework` 签发 RS256 JWT -> Google OAuth2）
- **控制台步骤**：
  1. 在 **`IAM & Admin -> Service Accounts`** 创建只读服务账号，并生成下载 **JSON 密钥**。
  2. **一键同步 VM（免费，无需开通 BigQuery）**：在 IAM 授予 **`Compute Viewer`（`roles/compute.viewer`）**，确认目标项目已启用 Compute Engine API。支持在凭据页用逗号分隔填写多个 Project ID 一次性拉全全球可用区实例。
  3. **实时净账单（可选，每月 1 TB 免费查询额度）**：
     - 先在 **BigQuery Studio** 中点击项目右侧 `⋮ -> Create dataset` 创建数据集（如 `billing_export`）。
     - 在 **`Billing -> Billing export -> BigQuery export`** 开启 **Standard usage cost** 导出到该数据集，等待几小时首次同步生成账单表。
     - 在 BigQuery 左侧展开数据集点开 `gcp_billing_export_v1_...` → **`DETAILS`** → 复制第一行 **`Table ID`**（格式：`project.dataset.gcp_billing_export_v1_XXXXXX_XXXXXX_XXXXXX`，若包含冒号 `:` 请改为英文点号 `.`）。
     - 在 IAM 授予项目级 **`BigQuery Job User`**，并在该数据集的 `Share -> Manage permissions` 授予 **`BigQuery Data Viewer`**。

### 2. DigitalOcean（实时账单 + Droplet 一键同步）
- **认证方式**：Personal Access Token（`Bearer Token`，免费调用）
- **控制台步骤**：进入 **`API -> Tokens -> Generate New Token`**，选择 **Custom Scopes**，仅勾选 **`billing:read`** 与 **`droplet:read`**，复制 `dop_v1_...` Token 粘贴到 OrbitNode 凭据页保存即可。

### 3. Vultr（待出账账单 + 实例与套餐月费同步）
- **认证方式**：Account API Key（`Bearer Token`，免费调用）
- **控制台步骤**：进入 **`Account -> API`** 开启 API 并复制 Key，在同页 **Access Control** 放行当前网络 IP，粘贴到 OrbitNode 凭据页即可查看账单与同步全部实例及套餐月费。

### 4. AWS（SigV4 签名 · EC2/Lightsail 同步 + Cost Explorer 账单）
- **认证方式**：IAM AccessKey + 原生 `CryptoKit` **AWS Signature Version 4**
- **控制台步骤**：在 IAM 创建独立只读用户，允许 `ec2:DescribeInstances`、`lightsail:GetInstances`（均免费）及 `ce:GetCostAndUsage`。在 OrbitNode 填入 AccessKey 与区域列表（如 `us-east-1,us-west-2,ap-northeast-1`）。Cost Explorer（约 `$0.01/次`）仅在手动点击 AWS 查询按钮时触发。

### 5. 阿里云（ACS3 签名 · BSS 免费账单 + ECS/轻量应用服务器同步）
- **认证方式**：RAM 子账号 AccessKey + 原生 `CryptoKit` **ACS3-HMAC-SHA256**（全部接口免费调用）
- **控制台步骤**：在 **RAM 访问控制 -> 用户** 创建只读子账号，授予 **`AliyunBSSReadOnlyAccess`**、**`AliyunECSReadOnlyAccess`**、**`AliyunSWASReadOnlyAccess`**，填入密钥及地域代码（如 `cn-hongkong,ap-southeast-1,cn-hangzhou`），同步实例时自动带出到期时间以触发 `≤ 7` 天续费提醒。

### 6. Microsoft Azure（国际版 & 中国版世纪互联 · Cost Management 免费账单 + VM 同步）
- **认证方式**：Microsoft Entra ID 服务主体 OAuth2 Client Credentials（国际版 `login.microsoftonline.com`，中国版世纪互联 `login.chinacloudapi.cn`，全部接口免费调用）
- **控制台步骤**：登录 Azure 门户（国际版 `portal.azure.com` / 中国版 `portal.azure.cn`）注册只读应用并生成 Client Secret，在目标订阅的 **访问控制 (IAM)** 中仅授予 **`Reader`** 与 **`Cost Management Reader`** 角色。国际版与中国版凭据在 OrbitNode Keychain 中独立保存，可同时接入。

---

## JSON 导入格式示例

```json
[
  {
    "name": "DO Singapore Edge",
    "provider": "DigitalOcean",
    "regionName": "Singapore",
    "latitude": 1.3521,
    "longitude": 103.8198,
    "ipAddress": "128.199.10.20",
    "port": 22,
    "cpuCores": 2,
    "memoryGB": 2,
    "diskGB": 50,
    "monthlyTrafficGB": 3000,
    "price": 18,
    "currency": "USD",
    "billingCycle": "monthly",
    "renewalDate": "2027-01-15",
    "notes": "API 网关与 Docker 服务"
  }
]
```
