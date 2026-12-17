# OrbitNode — iOS 3D Virtual Server Globe & Cloud Billing Panel

**English** | [简体中文](README_zh.md)

**OrbitNode** is a native iOS 17.0+ SwiftUI + MapKit application that visualizes your global VPS and cloud servers on an interactive 3D satellite Earth — complete with live TCP latency probes, RFC 8805-aware public IP geolocation, renewal reminders, and native multi-cloud billing & instance sync for **GCP, DigitalOcean, Vultr, AWS, and Alibaba Cloud**.

- **Zero Third-Party Dependencies**: Built exclusively with Apple native frameworks (`SwiftUI`, `MapKit`, `Network`, `CryptoKit`, `Security`, `Foundation`, `UIKit`) — opens and compiles in Xcode out of the box.
- **Free Apple ID Self-Signing Compatible**: Requires no paid Apple Developer entitlements (no Push Notifications, CloudKit, or App Groups).
- **Bilingual UI (`en` & `zh-Hans`)**: Automatically follows your iPhone system language, with an instant in-app switcher (`Follow System` / `简体中文` / `English`).
- **Local-Only Privacy**: Server data is stored locally as JSON on your device; cloud API tokens and private keys are encrypted in iOS **Keychain** and are never exported in JSON backups.

---

## Features

- **Interactive 3D Satellite Globe**: Built on `MapKit` realistic elevation imagery (`.imagery(elevation: .realistic)`) with free pan/rotation, pinch zoom, double-tap focus, smooth fly-to node focusing, and one-tap global camera reset. Status dots anchor strictly by their geometric center to exact latitude/longitude coordinates with zero drift during selection animations.
- **RFC 8805 Cloud Geofeed-Aware IP Geolocation**: Auto-locate any public IP or hostname to coordinates and city/region using a multi-source HTTPS zero-key fallback chain (`ipinfo.io` → `api.ipapi.is` → `ipwho.is` → `get.geojs.io`) that accurately resolves cloud IPs (such as GCP `us-west1` The Dalles, Oregon). Includes 45+ built-in cloud region presets and manual coordinate override.
- **Floating HUD & Pull-Up Server Drawer**: Displays live `Online / Total` counts, one-tap concurrent global TCP probing, quick Cloud Billing access, and a draggable bottom drawer with cloud provider filter chips (`GCP`, `DigitalOcean`, `AWS`, `Vultr`, `Alibaba Cloud`, `Other`).
- **Native Multi-Cloud Billing & Server Sync**:
  - **GCP**: One-tap global Compute Engine VM sync (multi-project, free, works without BigQuery) + BigQuery billing export net/gross/credits breakdown via native PKCS#8 → PKCS#1 RSA RS256 JWT + OAuth2.
  - **DigitalOcean**: Live month-to-date usage, account balance, billing history, and paginated Droplet sync.
  - **Vultr**: Pending charges, balance, billing history, and paginated instance + plan monthly pricing sync.
  - **AWS**: Native `CryptoKit` SigV4 signing for multi-region free **EC2 + Lightsail** sync, plus manual on-demand **Cost Explorer** queries (excluded from global refresh to avoid unintended `~$0.01/request` charges).
  - **Alibaba Cloud**: Native `CryptoKit` ACS3-HMAC-SHA256 signing for free **BSSOpenApi** monthly bills/balance and multi-region **ECS + SWAS** sync (auto-importing expiry dates for renewal alerts).
- **Server Detail Sheet (`.medium` / `.large`)**: Overview & live latency, one-tap copy Public IP (with toast & haptics), one-tap IP location update, CPU/RAM/Disk/monthly traffic specs, billing & `≤ 7`-day renewal alert banner, multi-line notes, and per-node probe/edit/delete controls.
- **Agentless TCP Connectivity Probing**: Uses `Network.framework` (`NWConnection`) for direct `IP:Port` TCP handshake RTT measurement with a 3-second timeout — no server-side agent required.
- **JSON Backup & AI-Friendly Batch Import**: First-launch cross-continent sample servers (one-tap clear/reload), one-tap JSON copy/share, copyable AI JSON template, and resilient import supporting Markdown fenced blocks and `YYYY-MM-DD` dates.

---

## Versioning & Codenames

OrbitNode follows [Semantic Versioning](https://semver.org/) (`MAJOR.MINOR.PATCH`) paired with the **Orbital Altitude Codename System**:

| Version | Codename | Meaning | Status |
| :--- | :--- | :--- | :--- |
| **`v1.0.x`** | **`Kármán`** | The Kármán line (100 km) — initial orbital launch | **Current (`v1.0.1`)** |
| **`v1.1.x`** | **`Perigee`** | Closest orbital point — polish & efficiency | Planned |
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
│   ├── Services/                   # TCP probe, GeoIP, l10n, Keychain & 5 cloud API clients
│   ├── ViewModels/                 # MVVM @MainActor ObservableObjects
│   ├── Views/                      # 3D globe, drawer, detail, editor, billing, credentials & guide
│   └── Resources/
│       ├── Assets.xcassets         # OrbitNode-Minimal 1024x1024 AppIcon & AccentColor
│       ├── en.lproj/Localizable.strings
│       └── zh-Hans.lproj/Localizable.strings
└── OrbitNodeTests/                 # 20 unit tests (crypto signers, parsers, GeoIP, l10n parity)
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

## Cloud Provider API Setup Guide

> An interactive bilingual setup guide is also built right into the app (**Top Bar Billing Icon -> API Guide** or **Settings -> Cloud API Setup Guide**). Always create **least-privilege read-only** credentials.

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
