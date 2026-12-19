# OrbitNode — iOS & Android 3D Virtual Server Globe & Cloud Billing Panel

**English** | [简体中文](README_zh.md)

**OrbitNode** is a native **iOS (SwiftUI + MapKit, iOS 17.0+)** and **Android (Kotlin + Jetpack Compose + OpenGL ES 3.0, Android 8.0+)** application that visualizes your global VPS and cloud servers on an interactive 3D satellite Earth — complete with live TCP latency probes, public IP & device GPS user location, renewal reminders, and native multi-cloud billing & instance sync for **AWS, GCP, Microsoft Azure (Global & China 21Vianet), Alibaba Cloud, DigitalOcean, and Vultr**.

- **Minimal Native Architecture & Zero Map Keys**: The iOS app uses exclusively Apple native frameworks (`SwiftUI`, `MapKit`, `CoreLocation`, `Network`, `CryptoKit`, `Security`, `Foundation`, `UIKit`) with zero third-party dependencies; the Android app uses pure Kotlin + Jetpack Compose + a custom OpenGL ES 3.0 globe (`Esri World Imagery` zero-key satellite tiles with procedural fallback) and standard JDK/AndroidX crypto — no Mapbox/Google Maps API keys required.
- **Free Self-Signing & Side-Loading Ready**: iOS requires no paid Apple Developer entitlements (free personal Apple ID works); Android builds a standalone APK directly via Android Studio or Gradle.
- **Bilingual UI (`en` & `zh-Hans`)**: Automatically follows your device system language, with an instant in-app switcher (`Follow System` / `简体中文` / `English`).
- **Local-Only Privacy**: Server data is stored locally as JSON on your device; cloud API tokens and private keys are encrypted in iOS **Keychain** / **Android Keystore** and are never exported in JSON backups.

---

## Features

- **Interactive 3D satellite globe** — On launch, a mint dot traces the ring and the logo moves to the top left of the `MapKit` globe. The ring and dot spin together during probes, location lookups, billing refreshes and server sync. With Reduce Motion enabled, the logo fades in place and the ring turns mint while busy. Pan, rotate, pinch to zoom, double-tap to focus, fly to a node or reset the camera with one tap. Status dots stay centered on their coordinates during selection.
- **My Location on the Globe (iPhone GPS & Public IP)**: Mark your current geographic location on the 3D Earth using either **iPhone Location (CoreLocation When-In-Use + reverse geocoding)** or **Local Public IP** (no location permission required). Tap your location beacon to view coordinates, public IP/ISP or GPS accuracy, and great-circle distance to your nearest server node.
- **Public IP geolocation** for IP addresses and hostnames uses the first valid coordinates from `ipinfo.io` → `api.ipapi.is` → `ipwho.is` → `get.geojs.io`. All four use HTTPS and require no API key. Refresh one server or all servers, or locate instances during cloud sync. Labels include the city, state or province, and country when available. You can also choose from 50+ region presets or edit coordinates manually.
- **Globe and server drawer** — Tap the top-left OrbitNode logo (or **Test all**) to probe every server. Billing and settings share a horizontal control in the header, and the vertical controls on the right focus your location or fit the servers on screen. The drawer opens with a preview of server addresses, latency and prices; drag the handle down to see more of the globe or up to filter by provider. Tap **+** to add a server — configure **Cloud Credentials** at the top to auto-sync servers, or enter a single server manually below without losing your draft.
- **Native Multi-Cloud Billing & Server Sync** — The dashboard shows cloud bills separately from local monthly estimates by currency. Expand an unconnected provider to open its credentials or guide.
  - **AWS**: Native `CryptoKit` SigV4 signing for multi-region free **EC2 + Lightsail** sync, plus manual on-demand **Cost Explorer** queries (excluded from global refresh to avoid unintended `~$0.01/request` charges).
  - **GCP**: One-tap global Compute Engine VM sync (multi-project, free, works without BigQuery) + BigQuery billing export net/gross/credits breakdown via native PKCS#8 → PKCS#1 RSA RS256 JWT + OAuth2.
  - **Microsoft Azure (Global & China 21Vianet)**: Native Entra ID OAuth2 Client Credentials for both **Azure Global** (`management.azure.com`) and **Azure China 21Vianet** (`management.chinacloudapi.cn`) independently, with free **Cost Management** monthly spend breakdown and free **ARM VM + NIC + Public IP** sync.
  - **Alibaba Cloud**: Native `CryptoKit` ACS3-HMAC-SHA256 signing for free **BSSOpenApi** monthly bills/balance and multi-region **ECS + SWAS** sync (auto-importing expiry dates for renewal alerts).
  - **DigitalOcean**: Live month-to-date usage, account balance, billing history, and paginated Droplet sync.
  - **Vultr**: Pending charges, balance, billing history, and paginated instance + plan monthly pricing sync.
- **Server Detail Sheet (`.medium` / `.large`)**: Overview & live latency, one-tap copy Public IP (with toast & haptics), one-tap IP location update, CPU/RAM/Disk/monthly traffic specs, billing & `≤ 7`-day renewal alert banner, multi-line notes, and per-node probe/edit/delete controls.
- **Agentless TCP Connectivity Probing**: Uses `Network.framework` (`NWConnection`) for direct `IP:Port` TCP handshake RTT measurement with a 3-second timeout — no server-side agent required.
- **JSON backup and import** — Open **Data & Settings → Import & export JSON** to copy, share, preview or import servers. The importer accepts Markdown code blocks and `YYYY-MM-DD` dates. Manage the four sample servers in Settings.

---

## Versioning & Codenames

OrbitNode follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`) paired with the **Orbital Altitude Codename System**:

| Version | Codename | Meaning | Status |
| :--- | :--- | :--- | :--- |
| **`v1.0.x`** | **`Kármán`** | The Kármán line (100 km) — initial orbital launch | Released (`v1.0.1`) |
| **`v1.1.x`** | **`Perigee`** | Closest orbital point — polish, efficiency & Android parity | **Current (`v1.1.2`)** |
| **`v1.2.x`** | **`Apogee`** | Highest orbital view — expanded insights | Planned |
| **`v1.3.x`** | **`Helios`** | Sun-synchronous orbit — continuous telemetry | Planned |
| **`v2.0.x`** | **`Lagrange`** | Next-generation spatial architecture | Future |

- **Git Tags**: Strictly numeric SemVer tags (`v1.0.0`), with the codename recorded in annotated tag messages, release titles (`OrbitNode v1.0.0 "Kármán"`), and [CHANGELOG.md](CHANGELOG.md).
- **Xcode Sync**: `MARKETING_VERSION` tracks `MAJOR.MINOR.PATCH`, and `CURRENT_PROJECT_VERSION` increments per build.

---

## Project Structure

```text
OrbitNode/
├── README.md                       # English documentation
├── README_zh.md                    # Simplified Chinese documentation
├── CHANGELOG.md                    # Release history (Keep a Changelog)
├── AGENT.md                        # Engineering rules & architecture guide for AI agents
├── OrbitNode.xcodeproj             # Ready-to-build Xcode project
├── OrbitNode/
│   ├── OrbitNodeApp.swift          # App entry point (dark mode + bilingual environment)
│   ├── Models/                     # Codable models, billing DTOs & region coordinate maps
│   ├── Services/                   # TCP probe, GeoIP, User Location, l10n, Keychain & 6 cloud API clients
│   ├── ViewModels/                 # MVVM @MainActor ObservableObjects
│   ├── Views/                      # 3D globe, drawer, detail, editor, billing, credentials & guide
│   └── Resources/
│       ├── Assets.xcassets         # OrbitNode-Minimal 1024x1024 AppIcon & AccentColor
│       ├── en.lproj/Localizable.strings
│       └── zh-Hans.lproj/Localizable.strings
├── OrbitNodeTests/                 # 34 iOS unit tests covering launch, user location, Azure Global/China, drawer, camera, localization, GeoIP, cloud APIs & storage
└── android/                        # Native Android client (Kotlin + Jetpack Compose + OpenGL ES 3.0, API 26+)
    ├── app/src/main/kotlin/com/orbitnode/app/
    │   ├── globe/                  # Custom OpenGL ES 3.0 3D satellite globe, camera flights & tile cache
    │   ├── models/                 # Kotlinx Serialization models, billing DTOs & region coordinate maps
    │   ├── services/               # TCP probe, GeoIP, User Location, l10n, Android Keystore & 6 cloud API clients
    │   ├── viewmodels/             # Coroutine-backed Orbit, ServerForm & CloudBilling ViewModels
    │   └── ui/                     # Compose Material 3 screens, launch reveal, 3-detent drawer & components
    └── app/src/test/               # 16 Android JUnit suites matching iOS core, globe, cloud & l10n coverage
```

---

## Self-Signing on iPhone with Xcode (Free Apple ID)

### Requirements
- macOS with **Xcode 15.0+**
- iPhone running **iOS 17.0+** and a data-capable USB cable
- Any personal Apple ID (**free Apple ID works** — no paid Developer Program required)

### Steps
1. **Open the Project**: Double-click `OrbitNode.xcodeproj`.
2. **Sign in to Xcode**: Go to `Xcode -> Settings... -> Accounts` and add your Apple ID.
3. **Set a Unique Bundle Identifier**:
   - Select the `OrbitNode` project → `TARGETS -> OrbitNode` → **`Signing & Capabilities`**.
   - Check **`Automatically manage signing`**.
   - Change **`Bundle Identifier`** to something globally unique, e.g. `com.<yourname>.OrbitNode`.
4. **Select Your Team**: Pick your `Personal Team` under **`Team`**.
5. **Enable Developer Mode on iPhone**:
   - Connect your iPhone to your Mac, unlock it, and tap **Trust** when prompted.
   - Open `Window -> Devices and Simulators` in Xcode so iOS reveals the hidden Developer Mode toggle.
   - Force-quit and reopen iPhone **`Settings -> Privacy & Security -> Developer Mode -> On`**, then restart your iPhone.
6. **Build, Run & Trust**:
   - Select your iPhone in Xcode's destination bar and press **`⌘ + R`**.
   - On first launch, go to iPhone **`Settings -> General -> VPN & Device Management`**, tap your Apple ID, and tap **Trust**.

> Free Apple ID self-signed apps expire after **7 days**. Simply reconnect your iPhone and press `⌘ + R` in Xcode to re-sign — **all local server data and Keychain credentials are preserved**.

---

## Build & Run on Android

### Requirements
- **Android Studio** (or JDK 17+ with Android SDK platform 37)
- Android device or emulator running **Android 8.0+ (API 26+)** with OpenGL ES 3.0 support

### Steps
1. Open the `android/` directory in **Android Studio**, or build from the command line:
   ```bash
   cd android
   ./gradlew testDebugUnitTest      # Run all 16 JUnit test suites
   ./gradlew assembleDebug          # Build debug APK (or assembleRelease for release)
   ```
2. Install the generated APK onto your device (or run directly from Android Studio). No map SDK keys or Play Services configuration are required.

---

## Cloud Provider API Setup Guide

> An interactive bilingual setup guide is also built right into the app (**Top Bar Billing Icon -> API Guide** or **Data & Settings → API setup guide**). Always create **least-privilege read-only** credentials.

### 1. GCP (Compute Engine VM Sync + BigQuery Net Billing)
- **Auth**: Service Account JSON (local `Security.framework` PKCS#8 → PKCS#1 RS256 JWT + OAuth2).
- **Steps**:
  1. Go to **`IAM & Admin -> Service Accounts`**, create a read-only account, and download a **JSON key**.
  2. **VM Sync (free, no BigQuery needed)**: Grant **`Compute Viewer` (`roles/compute.viewer`)** and ensure Compute Engine API is enabled. Comma-separated multi-project IDs are supported.
  3. **Live Net Billing (optional, 1 TB/mo free BigQuery tier)**:
     - In **BigQuery Studio**, click `⋮ -> Create dataset` on your project (e.g. `billing_export`).
     - Enable **`Billing -> Billing export -> BigQuery export -> Standard usage cost`** targeting that dataset (initial table creation takes a few hours).
     - Click the generated `gcp_billing_export_v1_...` table → **`DETAILS`** → copy **`Table ID`** (`project.dataset.gcp_billing_export_v1_XXXXXX_XXXXXX_XXXXXX`; replace any `:` with `.`).
     - Grant project-level **`BigQuery Job User`** and dataset-level **`BigQuery Data Viewer`** (`Share -> Manage permissions`).

### 2. DigitalOcean (Live Billing + Droplet Sync)
- **Auth**: Fine-grained Personal Access Token (`Bearer`, free).
- **Steps**: Go to **`API -> Tokens -> Generate New Token`**, choose **Custom Scopes**, check only **`billing:read`** and **`droplet:read`**, and save the `dop_v1_...` token in OrbitNode Keychain.

### 3. Vultr (Pending Charges + Instance & Plan Sync)
- **Auth**: Account API Key (`Bearer`, free).
- **Steps**: Go to **`Account -> API`**, enable API, add your network IP under **Access Control**, and save the key in OrbitNode.

### 4. AWS (SigV4 · EC2/Lightsail Sync + Cost Explorer)
- **Auth**: Read-only IAM AccessKey + native `CryptoKit` **AWS Signature Version 4**.
- **Steps**: Create a read-only IAM user allowing `ec2:DescribeInstances`, `lightsail:GetInstances` (both free), and `ce:GetCostAndUsage`. Save keys and region codes (e.g. `us-east-1,us-west-2,ap-northeast-1`) in OrbitNode. Cost Explorer (`~$0.01/request`) is triggered only via its manual query button.

### 5. Alibaba Cloud (ACS3 · BSS Billing + ECS/SWAS Sync)
- **Auth**: Read-only RAM AccessKey + native `CryptoKit` **ACS3-HMAC-SHA256** (all endpoints free).
- **Steps**: Create a read-only RAM user with **`AliyunBSSReadOnlyAccess`**, **`AliyunECSReadOnlyAccess`**, and **`AliyunSWASReadOnlyAccess`**, then save the key and region codes (e.g. `cn-hongkong,ap-southeast-1,cn-hangzhou`). Synced instances automatically populate expiry dates for the 7-day renewal alert.

### 6. Microsoft Azure (Global & China 21Vianet · Cost Management + VM Sync)
- **Auth**: Microsoft Entra ID Service Principal OAuth2 Client Credentials (`login.microsoftonline.com` for Global, `login.chinacloudapi.cn` for China 21Vianet; all endpoints free).
- **Steps**: Register an app in Microsoft Entra ID (`portal.azure.com` for Global or `portal.azure.cn` for China 21Vianet), create a Client Secret, and grant only **`Reader`** and **`Cost Management Reader`** on your target subscription(s). Global and China environments can be configured independently in OrbitNode Keychain.

---

## JSON Import Format Example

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
    "notes": "API gateway and Docker services"
  }
]
```
