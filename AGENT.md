# AGENT.md — OrbitNode Engineering Guide for AI Coding Agents

This file defines the architecture, hard engineering constraints, subtle pitfalls, and verification workflows for **OrbitNode** (native iOS & Android 3D virtual server globe & multi-cloud billing panel). Read this before making any changes.

---

## 1. Non-Negotiable Constraints

1. **Platform & Orientation**: iOS 17.0+ (`IPHONEOS_DEPLOYMENT_TARGET = 17.0`), iPhone portrait only (`TARGETED_DEVICE_FAMILY = 1`, `UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait`).
2. **Zero Third-Party Dependencies**: Use **only Apple native frameworks** (`SwiftUI`, `MapKit`, `CoreLocation`, `Network`, `CryptoKit`, `Security`, `Foundation`, `UIKit`, `Darwin`). Never introduce CocoaPods, Carthage, or external Swift Package Manager dependencies.
3. **Free Apple ID Self-Signing Compatible**: Do **not** add paid Apple Developer capabilities or entitlements (no Push Notifications, CloudKit, App Groups, Associated Domains, or paid Wallet/HealthKit entitlements). Standard app-local Keychain (`Security.framework`) is permitted and works with free personal teams.
4. **Pure Local Storage**: Server inventory lives locally in `Application Support/OrbitNode/servers.json` (atomic JSON `Codable`). Cloud credentials live strictly in iOS Keychain (`KeychainService`) and must **never** be exported in JSON backups or logged.
5. **Dark Tech Visual Language**: Force `.preferredColorScheme(.dark)`, `.ultraThinMaterial` glassmorphic overlays, SF Symbols, monospaced digits for metrics/IPs/prices, and subtle haptics via `HapticService`.
6. **Out of Scope**: No SSH terminal / remote command execution; no backend server.

---

## 2. Architecture Overview (MVVM)

```text
OrbitNode/
├── OrbitNodeApp.swift                 # Root App owning OrbitViewModel, CloudBillingViewModel, LanguageManager
├── Models/                            # Pure Sendable Codable value types & coordinate tables
│   ├── CloudProvider.swift            # AWS, GCP, Microsoft Azure, Alibaba Cloud, DigitalOcean, Vultr, Other
│   ├── BillingCycle.swift             # BillingCycle & BillingCurrency (flexible Codable parsing)
│   ├── ProbeStatus.swift              # ProbeState & ProbeRecord
│   ├── ServerNode.swift               # Main node model, renewal countdown, ServerDateParser
│   ├── RegionPreset.swift             # Built-in presets + per-cloud region slug coordinate mappers
│   └── CloudBilling.swift             # Multi-cloud billing summaries, credentials, sync preview DTOs
├── Services/                          # Stateless / protocol-abstracted I/O & crypto services
│   ├── TCPProbeService.swift          # NWConnection TCP handshake probe (3s timeout, OSAllocatedUnfairLock)
│   ├── IPGeoLocationService.swift     # Multi-source HTTPS IP & local-device-IP geolocation (cache-bypassing)
│   ├── UserLocationService.swift      # User location (off / iPhone CoreLocation GPS / local public IP) & Haversine distance
│   ├── LocalizationService.swift      # AppLanguage, L10n, LanguageManager (.lproj bundle lookup)
│   ├── ServerStorageService.swift     # Local JSON persistence, sample seeding, resilient JSON import/export
│   ├── KeychainService.swift          # SecretStoring protocol + Security.framework Keychain implementation
│   ├── DigitalOceanService.swift      # DO API v2 balance, history, paginated Droplet sync
│   ├── GCPBillingService.swift        # Native PKCS#8->PKCS#1 ASN.1 unwrap, RS256 JWT, OAuth2, BigQuery billing
│   ├── GCPComputeService.swift        # Compute Engine aggregated instances sync across multi-projects
│   ├── VultrService.swift             # Vultr API v2 account, billing history, paginated instances + plans
│   ├── AWSService.swift               # Native CryptoKit SigV4, Cost Explorer, Lightsail JSON & EC2 XMLParser
│   ├── AliyunService.swift            # Native CryptoKit ACS3-HMAC-SHA256, BSSOpenApi, ECS & SWAS sync
│   ├── AzureService.swift             # Microsoft Entra ID OAuth2, Cost Management billing & ARM VM+NIC+PIP sync (Global & China 21Vianet)
│   └── HapticService.swift            # UIKit haptic generators (@MainActor)
├── ViewModels/                        # @MainActor ObservableObjects
│   ├── OrbitViewModel.swift           # Globe camera, filtering, concurrent probing, CRUD, merge, IP relocation
│   ├── ServerFormViewModel.swift      # Add/edit form state, validation, preset & IP auto-location
│   └── CloudBillingViewModel.swift    # Keychain state, billing caches, multi-cloud refresh & sync previews
├── Views/                             # SwiftUI views & sheets
│   ├── MainGlobeView.swift            # 3D MapKit satellite globe, HUD, user location beacon, drawer, sheet routing
│   ├── UserLocationSheet.swift        # User location sheet (GPS/IP switcher, coordinates, nearest server distance)
│   ├── ServerDetailSheet.swift        # .medium/.large sheet with copy IP, relocate, hardware, billing, notes
│   ├── ServerEditorSheet.swift        # Add/edit form + RegionPickerSheet
│   ├── SettingsSheet.swift            # Language picker, user location, cloud links, IP calibration, JSON backup subpage, samples
│   ├── BillingDashboardSheet.swift    # Unified multi-cloud billing & one-tap server sync dashboard
│   ├── CloudCredentialsSheet.swift    # Keychain-backed credential editor for all 6 cloud providers (incl. Azure Global & China)
│   ├── CloudAPIGuideSheet.swift       # Bilingual console setup steps & copyable snippets for all 6 providers
│   └── Components/                    # OrbitStyle, LaunchSplashView, UserLocationAnnotationView, ServerAnnotationView, TopStatusBarView, ServerDrawerView, ProviderBadgeView, ToastBannerView
└── Resources/
    ├── Assets.xcassets                # AppIcon (1024x1024) & AccentColor
    ├── zh-Hans.lproj/Localizable.strings
    └── en.lproj/Localizable.strings
```

---

## 3. Critical Engineering Rules & Known Gotchas

### 3.1 Never Overwrite `OrbitNode.xcodeproj/project.pbxproj` Wholesale
- The user has configured their own `DEVELOPMENT_TEAM` and `PRODUCT_BUNDLE_IDENTIFIER` inside `OrbitNode.xcodeproj/project.pbxproj`.
- When adding or removing Swift/resource files, **surgically edit** `project.pbxproj` (`PBXBuildFile`, `PBXFileReference`, `PBXGroup`, `PBXSourcesBuildPhase` / `PBXResourcesBuildPhase`) and leave `XCBuildConfiguration` signing fields untouched.
- Always validate after editing:
  ```bash
  plutil -lint OrbitNode.xcodeproj/project.pbxproj
  ```

### 3.2 3D Globe Annotation Pin Alignment
- MapKit `Annotation` aligns `anchor: UnitPoint` to `server.coordinate`.
- `ServerAnnotationView` uses a fixed vertical geometry (`dotFrameSize = 32`, `labelSpacing = 2`, `labelHeight = 22`, `totalHeight = 56`) with `ServerAnnotationView.dotAnchor = UnitPoint(x: 0.5, y: 16 / 56)`.
- **Both** `Annotation(..., anchor: ServerAnnotationView.dotAnchor)` and `.scaleEffect(..., anchor: Self.dotAnchor)` MUST use `dotAnchor` so the glowing dot center (not the label box center) stays pinned to exact coordinates even during selection animations.

### 3.3 Bilingual Localization (`zh-Hans` + `en`)
- All user-facing strings must go through `L10n.tr("key")` and exist in **both**:
  - `OrbitNode/Resources/zh-Hans.lproj/Localizable.strings`
  - `OrbitNode/Resources/en.lproj/Localizable.strings`
- Keep `CloudProvider` and `BillingCycle` `rawValue` strings unchanged so persisted `servers.json` files remain 100% backwards-compatible; localize only via `displayName` / `unitSuffix`.
- Views that display localized strings should observe `@EnvironmentObject private var languageManager: LanguageManager` so toggling language in Settings updates open sheets live without dismissing them.
- `testBilingualLocalizationParityAndEnglishUI` in `OrbitNodeTests` enforces exact key parity between `zh-Hans` and `en` and checks that English strings contain no accidental CJK characters.

### 3.4 Cloud API & Cryptography Rules
- **GCP RSA Private Keys**: GCP Service Account JSON keys are PEM **PKCS#8** (`BEGIN PRIVATE KEY`), while `SecKeyCreateWithData` on iOS expects **PKCS#1** (`RSAPrivateKey` DER). `GCPBillingService.unwrapPKCS8ToPKCS1` strips the RFC 5208 ASN.1 wrapper before signing RS256 JWTs.
- **AWS Cost Explorer Cost Protection**: `ce:GetCostAndUsage` charges `~$0.01/request`. Never call `refreshAWSBilling()` inside `refreshAllFreeBilling()` — keep AWS Cost Explorer strictly manual/on-demand while EC2/Lightsail sync remains free.
- **Alibaba Cloud Formatting Quirks**: `QueryAccountBalance` returns comma-formatted numbers (e.g. `"1,234.56"`), and ECS `ExpiredTime` omits seconds (`"2026-12-20T16:00Z"`). Both are handled by `AliyunService` and `ServerDateParser`.
- **Smart Merge Preservation**: `OrbitViewModel.mergeSyncedServers` matches synced cloud nodes by instance ID tag in `notes` (or matching `provider + ipAddress`) and preserves user-customized `port`, `price` (when incoming is `0`), and `renewalDate` (when incoming is `nil`).

### 3.5 IP Geolocation Source Ordering
- `IPGeoLocationService` queries HTTPS zero-key providers in strict priority order:
  `ipinfo.io` -> `api.ipapi.is` -> `ipwho.is` -> `get.geojs.io`.
- `ipinfo.io` and `api.ipapi.is` **must remain first** because they ingest RFC 8805 cloud geofeeds (e.g., accurately resolving GCP `us-west1` to The Dalles, Oregon instead of California headquarters).
- Private/reserved/bogon IPs are rejected locally before issuing HTTP requests, and `(0, 0)` coordinates are rejected as invalid.

### 3.6 SwiftUI & Concurrency Patterns
- **Toast Inside Sheets**: Modal `.sheet` windows sit above `MainGlobeView`. Sheets that trigger toasts (`ServerDetailSheet`, `SettingsSheet`, `BillingDashboardSheet`, `CloudCredentialsSheet`, `CloudAPIGuideSheet`) must render their own `ToastBannerView` overlay.
- **Swift 6 Concurrency Safety**: All service protocols are `Sendable`, all ViewModels are `@MainActor`, and `TCPProbeService` guards `CheckedContinuation` resumption with `OSAllocatedUnfairLock` so continuations never resume twice or leak `NWConnection` sockets on cancellation/timeout.

### 3.7 Versioning & Orbital Altitude Codename System
- OrbitNode follows **Semantic Versioning (`MAJOR.MINOR.PATCH`)** paired with the **Orbital Altitude Codename System**:
  - `v1.0.x` — **`Kármán`** (Kármán line, initial orbital launch)
  - `v1.1.x` — **`Perigee`** (current release `v1.1.2`)
  - `v1.2.x` — **`Apogee`**
  - `v1.3.x` — **`Helios`**
  - `v2.0.x` — **`Lagrange`**
- **Git & Release Rules**:
  - Keep Git tags strictly numeric SemVer (`v1.0.0`, `v1.0.1`, `v1.1.0`), placing the codename in the annotated tag message (e.g. `OrbitNode v1.0.0 "Kármán"`), release title, and `CHANGELOG.md`.
  - Keep Xcode `MARKETING_VERSION` in sync with SemVer, increment `CURRENT_PROJECT_VERSION` on new builds, and update the codename display in `SettingsSheet.swift` when advancing a minor/major codename line.
  - Record every notable change under `CHANGELOG.md` (Keep a Changelog format).

---

## 4. Build & Test Verification Commands

Always verify **both** real-device compilation (`iphoneos`) and unit tests (`iphonesimulator`) after code changes.

### Lint Project & Localization Files
```bash
plutil -lint OrbitNode.xcodeproj/project.pbxproj
plutil -lint OrbitNode/Resources/zh-Hans.lproj/Localizable.strings OrbitNode/Resources/en.lproj/Localizable.strings
```

### Build for iOS Device (Unsigned Compile Check)
```bash
/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
  -project OrbitNode.xcodeproj \
  -scheme OrbitNode \
  -sdk iphoneos \
  -configuration Debug \
  -derivedDataPath /tmp/OrbitNodeDerivedData \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO \
  CLANG_MODULE_CACHE_PATH=/tmp/OrbitNodeModuleCache \
  build
```

### Run Full Unit Test Suite (iOS Simulator)
Find an available iPhone simulator UUID via `simctl list devices available`, then run:
```bash
/Applications/Xcode.app/Contents/Developer/usr/bin/xcodebuild \
  -project OrbitNode.xcodeproj \
  -scheme OrbitNode \
  -destination "platform=iOS Simulator,id=<SIMULATOR_UUID>" \
  -derivedDataPath /tmp/OrbitNodeDerivedData \
  CLANG_MODULE_CACHE_PATH=/tmp/OrbitNodeModuleCache \
  test
```

All tests in `OrbitNodeTests` must pass with **0 failures** and **0 Swift compiler warnings** before concluding work.

### Android Client Verification (`android/`)
The native Android client lives under `android/` (Kotlin + Jetpack Compose + OpenGL ES 3.0, API 26+, Android Keystore, zero map SDK keys). Run unit tests before committing Android changes:
```bash
cd android && ./gradlew testDebugUnitTest
```
Keep `android/app/build.gradle.kts` (`versionCode` / `versionName`), `android/.gitignore` (never commit `app/release/`, `*.apk`, `*.dm`, `.gradle/`, `.kotlin/`, `local.properties`), and `OrbitNodeAndroidTests` clean and passing.
