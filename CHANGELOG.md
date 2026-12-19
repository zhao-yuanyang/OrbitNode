# Changelog

All notable changes to **OrbitNode** are documented in this file.
Versioning follows [Semantic Versioning](https://semver.org/) paired with the **Orbital Altitude Codename System** (`Kármán` → `Perigee` → `Apogee` → `Helios` → `Lagrange`).

---

## [1.1.2] "Perigee" — 2026-12-19

### Added
- **Native Android Client (`android/`, Android 8.0+ / API 26+)**: Built a full-featured Kotlin + Jetpack Compose (Material 3) Android app with feature parity to iOS `v1.1.1`.
  - **Custom OpenGL ES 3.0 3D Satellite Globe**: Hardware-accelerated 3D Earth (`OrbitGlobeView`, `GlobeRenderer`, `TileCacheManager`) streaming zero-key Esri World Imagery satellite tiles with local disk cache and procedural dark-tech Earth fallback, smooth great-circle / antimeridian flight curves, spherical centroid auto-fit, and exact pin dot-center projection.
  - **UI & Launch Experience**: Ported the cold-launch orbital reveal animation (`LaunchSplashOverlay`), top-bar rotating telemetry logo with tap-to-probe ripple, 3-detent server drawer (`compact` / `preview` / `expanded`), dark/mint palette, and bilingual UI (`zh-Hans` & `en`) with live in-app switching.
  - **My Location, TCP Probing & RFC 8805 GeoIP**: Supports Android GPS/network location & local public IP user beacon with Haversine distance to the nearest node, concurrent agentless TCP handshake RTT probes, and cache-bypassing multi-source GeoIP (`ipinfo.io` → `api.ipapi.is` → `ipwho.is` → `get.geojs.io`).
  - **Native Multi-Cloud Billing & Server Sync (`Android Keystore`)**: AES-GCM Keystore-backed credential storage and native clients for all 6 providers — **AWS** (SigV4 EC2/Lightsail/Cost Explorer), **GCP** (RS256 JWT Compute Engine + BigQuery billing), **Microsoft Azure Global & China 21Vianet** (Entra ID OAuth2 Cost Management + ARM VM sync), **Alibaba Cloud** (ACS3 BSS/ECS/SWAS), **DigitalOcean**, and **Vultr** — plus Auto-Sync Cloud Credentials at the top of Add Server and resilient JSON backup/import.
  - **Automated Android Unit Tests (`OrbitNodeAndroidTests`)**: Added 16 JUnit test suites covering renewal boundaries, persistence, JSON round-trip, form validation, drawer detents, launch phases, 3D globe camera/projection, user location, GeoIP priority/deduplication, all 6 cloud signers/parsers, and bilingual localization parity.

---

## [1.1.1] "Perigee" — 2026-12-18

### Added
- Placed a dedicated Auto-Sync Cloud Credentials section at the top of Add Server above Manual Entry. Opening it selects the active provider and keeps any manual draft in place.
- Tap the top-left OrbitNode logo to run a global TCP probe across all servers with a tactile press bounce and mint radar ripple animation.

### Changed
- Grouped billing and settings in the header and separated the two map actions into a vertical strip.
- Server and location selections fly from the current camera with a turn, zoom and tilt. Flights across the date line take the shorter route.
- On cold launch, a mint dot traces the OrbitNode ring. The logo then shrinks into its position in the top bar as the globe appears.
- The top bar ring and dot rotate together during connection probes, location lookups, billing refreshes and instance sync. Reduce Motion keeps the launch fade and uses a mint ring to indicate activity.

### Fixed
- Eliminated the brief map stutter when opening a server or user-location detail sheet by keeping MapKit's viewport and safe-area inset constant, framing the flight target cleanly above the half sheet, and presenting the sheet once the flight settles.
- Anchored MapKit's bottom attribution (e.g. Amap / Legal labels in China) flush above the compact drawer height so it no longer floats in midair when pulling the drawer down to its lowest detent.
- Kept the drawer scroll view stable between heights. Dragging over the drawer title now moves a single step without also activating the title.

---

## [1.1.0] "Perigee" — 2026-12-17

### Added
- **X (Twitter)-Style Launch Animation**: Added a crisp vector `OrbitMark` cold-launch reveal (`LaunchSplashView`) with brief anticipation contraction followed by an accelerating zoom-through reveal into the live 3D satellite globe (with automatic crossfade fallback when Reduce Motion is enabled).
- **My Location on the 3D Globe (iPhone GPS & Local Public IP)**:
  - Display your current geographic location on the 3D globe via either **iPhone Location (CoreLocation When-In-Use + reverse geocoding)** or **Local Public IP** (zero-key HTTPS, no location permission required).
  - Added a dedicated location beacon pin (`UserLocationAnnotationView`), quick globe location button & source chooser, interactive `UserLocationSheet` (showing coordinates, public IP/ISP or GPS accuracy, and great-circle distance to your nearest server node), and a **My Location** section in Settings.
- **First-Class Microsoft Azure Integration (Global & China 21Vianet)**:
  - Added **Microsoft Azure** as a first-class built-in cloud provider supporting both **Azure Global** (`login.microsoftonline.com` / `management.azure.com`) and **Azure China operated by 21Vianet** (`login.chinacloudapi.cn` / `management.chinacloudapi.cn`), with independent Keychain credential slots so both environments can be connected simultaneously.
  - Native OAuth2 Client Credentials flow, free **Azure Cost Management** month-to-date billing breakdown by service (multi-subscription & automatic `Cost` / `PreTaxCost` fallback), free **ARM Virtual Machine + NIC + Public IP** sync, 50+ global & China region coordinates, smart-merge deduplication, and bilingual setup guide.

### Changed
- Redesigned the globe, server sheets, settings and cloud tools with a shared dark palette and mint controls inspired by the app icon.
- Added three drawer heights. The preview shows server endpoints, probe results and prices. Expand to filter by provider or drag down for a larger map.
- Moved JSON backup and import into a dedicated page under Settings. Kept sample management and IP calibration in Settings.
- Separated cloud bills from local monthly estimates. Open a provider’s credentials or setup guide directly from its billing entry.

### Fixed
- Adjusted the visible map area for the drawer and server details, and moved the globe control away from lower map labels.
- Kept the native language picker in place during language changes so its selection animation and Liquid Glass interaction can finish while localized labels update.
- IP lookups now bypass the local HTTP cache. Location labels show Singapore once in both languages and keep distinct city and state names such as York and New York.

---

## [1.0.1] "Kármán" — 2026-12-17

### Improved
- **Persistent Last Globe Camera**: OrbitNode now remembers your last 3D globe position, zoom distance, heading, and pitch when leaving or terminating the app and restores it on the next launch.
- **Spherical Centroid Auto-Fit Button**: Tapping the top-right globe button now finds the optimal 3D globe viewpoint covering the maximum number of current servers within Apple MapKit's latitude-dependent altitude limits (`~40,000 km × cos(lat)`) and portrait viewport aspect ratio so nodes and labels stay comfortably in view.

### Fixed
- **Instant Language Switching for Segmented Controls**: Fixed Batch JSON Import mode (`Append & Merge` / `Replace All`) and Display Language segmented controls in Settings retaining cached Chinese segment labels after hot-switching to English until an app restart.
- **Locale-Aware IP Geolocation Country Names**: Fixed `IPGeoLocationService` using the device system locale (`Locale.current`) instead of OrbitNode's active in-app language when formatting ISO country codes (preventing Chinese country names such as `"美国"` from appearing in English mode).
- **Dynamic Bilingual Server Locations & Structured Notes**: Added live bidirectional localization for persisted server locations (`regionName`), structured cloud-sync notes (`Project`, `Zone`, `Machine`, `Spec`, `OS`, `Image`, `Plan`, `Status`, `Tags`, `Private IP only`), built-in sample server descriptions, and cloud/storage error messages so English mode displays no residual Chinese text even for previously saved servers.

---

## [1.0.0] "Kármán" — 2026-12-16

Initial public milestone release of **OrbitNode** (iOS 17.0+, iPhone portrait, zero third-party dependencies, free Apple ID self-signing compatible).

### Added
- **3D Interactive Satellite Globe (`MapKit`)**
  - Realistic 3D Earth elevation imagery (`.imagery(elevation: .realistic)`) with free rotation, zoom, double-tap focus, smooth fly-to node focusing, and one-tap global camera reset.
  - Exact dot-center annotation anchoring (`ServerAnnotationView.dotAnchor`) with lightweight breathing status indicators (green online, red timeout/offline, gray untested) and zero drift during selection scaling.
  - Floating dark-tech glassmorphic HUD status bar (online/total count, global concurrent TCP probe, billing shortcut, settings, quick add) and pull-up server drawer with provider filter chips.
- **Server Detail Sheet & Management**
  - `.medium` / `.large` draggable detail sheet displaying overview, one-tap copyable Public IP with toast & haptics, TCP probe port, CPU/RAM/Disk/monthly traffic specs, billing & `≤ 7`-day renewal alert banner, multi-line notes, and per-node probe/edit/delete actions.
  - Built-in 45+ global cloud region coordinate presets plus manual latitude/longitude editing.
  - First-launch cross-continent sample servers with one-tap clear and reload controls.
  - Local JSON `Codable` persistence with resilient batch JSON import/export (supports Markdown fenced AI output, optional field defaults, and `YYYY-MM-DD` dates).
- **Lightweight TCP Connectivity Probing (`Network.framework`)**
  - Zero-agent `NWConnection` TCP handshake probe with 3-second timeout, thread-safe single-shot continuation guard (`OSAllocatedUnfairLock`), and concurrent global probing.
- **Public IP Geolocation (RFC 8805 Cloud Geofeed-Aware)**
  - Multi-source HTTPS zero-key IP/hostname geolocation (`ipinfo.io` → `api.ipapi.is` → `ipwho.is` → `get.geojs.io`) with local private/reserved IP filtering.
  - Supported in Add/Edit form (including auto-locate on save), Server Detail single-node relocation, Cloud Sync enrichment, and Settings batch calibration.
- **Native Multi-Cloud Billing & Server Sync (`Keychain`-Backed)**
  - **GCP**: Compute Engine aggregated global VM sync (multi-project, free) + BigQuery billing export live net/gross/credits breakdown via native PKCS#8 → PKCS#1 RSA RS256 JWT + OAuth2.
  - **DigitalOcean**: Live month-to-date usage, account balance, billing history, and paginated Droplet sync.
  - **Vultr**: Pending charges, balance, billing history, and paginated instance + plan price sync.
  - **AWS**: Native `CryptoKit` SigV4 signing for multi-region free EC2 (XML) & Lightsail sync, plus manual on-demand Cost Explorer queries.
  - **Alibaba Cloud**: Native `CryptoKit` ACS3-HMAC-SHA256 signing for free BSSOpenApi balance/monthly bill overview and multi-region ECS + SWAS sync (including automatic renewal expiry dates).
  - Built-in bilingual Cloud API Setup Guide with least-privilege steps and copyable snippets.
- **Bilingual UI (`zh-Hans` & `en`) & Minimal App Icon**
  - Full Simplified Chinese and English localization following iOS system language automatically, plus an instant in-app language switcher (`Follow System` / `简体中文` / `English`).
  - Minimalist dark-mode geometric orbital `OrbitNode-Minimal` 1024×1024 AppIcon.
- **Automated Unit Tests (`OrbitNodeTests`)**
  - 20 XCTest cases covering renewal countdown boundaries, persistence, flexible JSON import/export, annotation dot-anchor math, RFC 8805 GeoIP parsing, all 5 cloud provider parsers & cryptographic signers (RSA PKCS#8 RS256, AWS SigV4, Alibaba Cloud ACS3), and bilingual localization key parity.
