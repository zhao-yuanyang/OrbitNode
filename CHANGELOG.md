# Changelog

All notable changes to **OrbitNode** are documented in this file.
Versioning follows [Semantic Versioning](https://semver.org/) paired with the **Orbital Altitude Codename System** (`Kármán` → `Perigee` → `Apogee` → `Helios` → `Lagrange`).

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
