import MapKit
import os
import Security
import SwiftUI
import XCTest
@testable import OrbitNode

final class OrbitNodeTests: XCTestCase {

    private func makeTempStorage() -> (ServerStorageService, URL, UserDefaults, String) {
        let suiteName = "com.orbitnode.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("OrbitNodeTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = tempDir.appendingPathComponent("servers.json")
        let storage = ServerStorageService(
            fileURL: fileURL,
            userDefaults: defaults,
            seededKey: "seeded"
        )
        return (storage, tempDir, defaults, suiteName)
    }

    func testRenewalExpiringSoonBoundary() {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }
        L10n.currentLanguage = .zhHans

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let reference = calendar.date(from: DateComponents(year: 2026, month: 12, day: 16, hour: 12))!

        let makeNode: (Int) -> ServerNode = { daysOffset in
            ServerNode(
                name: "Test",
                provider: .gcp,
                regionName: "Tokyo",
                latitude: 35.67,
                longitude: 139.65,
                ipAddress: "1.1.1.1",
                renewalDate: calendar.date(byAdding: .day, value: daysOffset, to: reference)
            )
        }

        XCTAssertTrue(makeNode(-2).isRenewalExpiringSoon(referenceDate: reference, calendar: calendar))
        XCTAssertEqual(makeNode(-2).renewalCountdownText(referenceDate: reference, calendar: calendar), "已逾期 2 天")

        XCTAssertTrue(makeNode(0).isRenewalExpiringSoon(referenceDate: reference, calendar: calendar))
        XCTAssertEqual(makeNode(0).renewalCountdownText(referenceDate: reference, calendar: calendar), "今日到期")

        XCTAssertTrue(makeNode(7).isRenewalExpiringSoon(referenceDate: reference, calendar: calendar))
        XCTAssertEqual(makeNode(7).renewalCountdownText(referenceDate: reference, calendar: calendar), "剩余 7 天")

        XCTAssertFalse(makeNode(8).isRenewalExpiringSoon(referenceDate: reference, calendar: calendar))
        XCTAssertEqual(makeNode(8).renewalCountdownText(referenceDate: reference, calendar: calendar), "剩余 8 天")
    }

    func testFirstLaunchSeedsSampleServersAndPersistsAfterClearing() throws {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let initial = storage.loadInitialServers()
        XCTAssertEqual(initial.count, 4)
        XCTAssertTrue(initial.allSatisfy(\.isSample))

        try storage.saveServers([])
        let afterClear = storage.loadInitialServers()
        XCTAssertTrue(afterClear.isEmpty)
    }

    func testFlexibleJSONImportSupportsMarkdownFencesAndDigitalOcean() throws {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let aiGenerated = """
        ```json
        [
          {
            "name": "SG Edge",
            "provider": "Google Cloud",
            "regionName": "新加坡",
            "latitude": 1.3521,
            "longitude": 103.8198,
            "ipAddress": "8.8.8.8",
            "billingCycle": "monthly",
            "currency": "$",
            "price": 5,
            "renewalDate": "2027-01-10"
          },
          {
            "name": "DO NYC",
            "provider": "digital ocean",
            "regionName": "DigitalOcean NYC3 纽约",
            "latitude": 40.7128,
            "longitude": -74.0060,
            "ipAddress": "142.93.1.10"
          }
        ]
        ```
        """

        let imported = try storage.parseImportJSON(aiGenerated)
        XCTAssertEqual(imported.count, 2)
        XCTAssertEqual(imported[0].provider, .gcp)
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }
        L10n.currentLanguage = .zhHans
        XCTAssertEqual(imported[0].formattedPrice, "$5/月")
        L10n.currentLanguage = .english
        XCTAssertEqual(imported[0].formattedPrice, "$5/mo")
        XCTAssertEqual(imported[1].provider, .digitalOcean)
        XCTAssertEqual(imported[1].port, 22)
    }

    func testExportAndReimportRoundTrip() throws {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let originals = SampleServers.makeDefault()
        let json = try storage.exportJSON(servers: originals)
        let roundTripped = try storage.parseImportJSON(json)

        XCTAssertEqual(roundTripped.count, originals.count)
        XCTAssertEqual(roundTripped.map(\.name), originals.map(\.name))
        XCTAssertEqual(roundTripped.map(\.ipAddress), originals.map(\.ipAddress))
    }

    func testImportRejectsInvalidCoordinates() {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let badJSON = """
        [
          {
            "name": "Bad Node",
            "latitude": 120.0,
            "longitude": 10.0,
            "ipAddress": "1.1.1.1"
          }
        ]
        """

        XCTAssertThrowsError(try storage.parseImportJSON(badJSON))
    }

    @MainActor
    func testServerFormValidationAndPresetApplication() {
        let form = ServerFormViewModel()
        if case .failure(let error) = form.buildServerNode() {
            XCTAssertEqual(error, .emptyName)
        } else {
            XCTFail("Expected emptyName validation error")
        }

        form.name = "My DO SGP"
        form.ipAddress = "128.199.10.20"
        form.portText = "443"
        let preset = RegionPreset.allPresets.first { $0.id == "do-sgp1" }!
        form.applyPreset(preset)

        XCTAssertEqual(form.provider, .digitalOcean)
        XCTAssertEqual(form.regionName, preset.localizedDisplayName)

        switch form.buildServerNode() {
        case .success(let node):
            XCTAssertEqual(node.name, "My DO SGP")
            XCTAssertEqual(node.provider, .digitalOcean)
            XCTAssertEqual(node.port, 443)
            XCTAssertEqual(node.latitude, preset.latitude, accuracy: 0.001)
            XCTAssertEqual(node.longitude, preset.longitude, accuracy: 0.001)
            XCTAssertFalse(node.isSample)
        case .failure(let error):
            XCTFail("Unexpected failure: \(error)")
        }
    }

    @MainActor
    func testViewModelClearSampleKeepsUserNodes() async {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        struct MockProber: TCPProbing {
            func probe(host: String, port: Int, timeout: TimeInterval) async -> ProbeState {
                .online(latencyMs: 25)
            }
        }

        let vm = OrbitViewModel(storageService: storage, probeService: MockProber())
        XCTAssertEqual(vm.totalCount, 4)
        XCTAssertEqual(vm.sampleServerCount, 4)

        let custom = ServerNode(
            name: "User Custom VPS",
            provider: .vultr,
            regionName: "东京",
            latitude: 35.6762,
            longitude: 139.6503,
            ipAddress: "203.0.113.5",
            port: 22,
            isSample: false
        )
        vm.addServer(custom)
        XCTAssertEqual(vm.totalCount, 5)

        vm.clearSampleServers()
        XCTAssertEqual(vm.totalCount, 1)
        XCTAssertEqual(vm.servers.first?.name, "User Custom VPS")
        XCTAssertFalse(vm.hasSampleServers)
    }

    // MARK: - DigitalOcean 账单与 Droplet 同步测试

    func testDigitalOceanBalanceAndDropletsParsing() throws {
        let balanceJSON = """
        {
          "month_to_date_balance": "24.50",
          "account_balance": "-10.00",
          "month_to_date_usage": "14.50",
          "generated_at": "2026-12-16T02:00:00Z"
        }
        """.data(using: .utf8)!

        let parsedBalance = try DigitalOceanService.parseBalanceResponse(balanceJSON)
        XCTAssertEqual(parsedBalance.monthToDateUsage, 14.50, accuracy: 0.001)
        XCTAssertEqual(parsedBalance.accountBalance, -10.00, accuracy: 0.001)
        XCTAssertNotNil(parsedBalance.generatedAt)

        let dropletsJSON = """
        {
          "droplets": [
            {
              "id": 9876543,
              "name": "do-sgp-api",
              "memory": 2048,
              "vcpus": 2,
              "disk": 50,
              "status": "active",
              "tags": ["prod", "api"],
              "size_slug": "s-2vcpu-2gb",
              "image": { "distribution": "Ubuntu", "name": "24.04 x64" },
              "size": { "price_monthly": 18.0, "transfer": 3.0 },
              "region": { "name": "Singapore 1", "slug": "sgp1" },
              "networks": {
                "v4": [
                  { "ip_address": "10.130.0.2", "type": "private" },
                  { "ip_address": "128.199.10.20", "type": "public" }
                ],
                "v6": []
              }
            }
          ]
        }
        """.data(using: .utf8)!

        let page = try DigitalOceanService.parseDropletsPage(dropletsJSON)
        XCTAssertEqual(page.nodes.count, 1)
        let node = page.nodes[0]
        XCTAssertEqual(node.name, "do-sgp-api")
        XCTAssertEqual(node.provider, .digitalOcean)
        XCTAssertEqual(node.ipAddress, "128.199.10.20")
        XCTAssertEqual(node.cpuCores, 2)
        XCTAssertEqual(node.memoryGB, 2.0, accuracy: 0.001)
        XCTAssertEqual(node.diskGB, 50)
        XCTAssertEqual(node.monthlyTrafficGB, 3000)
        XCTAssertEqual(node.price, 18.0, accuracy: 0.001)
        XCTAssertEqual(node.latitude, 1.3521, accuracy: 0.01)
        XCTAssertTrue(node.notes.contains("DO Droplet #9876543"))
    }

    @MainActor
    func testMergeDigitalOceanDropletsPreservesCustomPortAndRenewalDate() {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        let vm = OrbitViewModel(storageService: storage)
        vm.clearSampleServers()

        let customRenewal = Date(timeIntervalSince1970: 1_800_000_000)
        let existing = ServerNode(
            name: "old-name",
            provider: .digitalOcean,
            regionName: "DigitalOcean SGP1 新加坡",
            latitude: 1.3521,
            longitude: 103.8198,
            ipAddress: "128.199.10.20",
            port: 2222,
            cpuCores: 1,
            memoryGB: 1,
            diskGB: 25,
            price: 6,
            renewalDate: customRenewal,
            notes: "DO Droplet #9876543 | 旧备注"
        )
        vm.addServer(existing)

        let syncedUpdated = ServerNode(
            name: "do-sgp-upgraded",
            provider: .digitalOcean,
            regionName: "DigitalOcean SGP1 新加坡",
            latitude: 1.3521,
            longitude: 103.8198,
            ipAddress: "128.199.10.20",
            port: 22,
            cpuCores: 2,
            memoryGB: 2,
            diskGB: 50,
            price: 18,
            notes: "DO Droplet #9876543 | 规格：s-2vcpu-2gb"
        )
        let syncedNew = ServerNode(
            name: "do-fra-worker",
            provider: .digitalOcean,
            regionName: "DigitalOcean FRA1 法兰克福",
            latitude: 50.1109,
            longitude: 8.6821,
            ipAddress: "164.92.1.5",
            port: 22,
            cpuCores: 1,
            memoryGB: 1,
            diskGB: 25,
            price: 6,
            notes: "DO Droplet #112233"
        )

        let outcome = vm.mergeDigitalOceanDroplets([syncedUpdated, syncedNew])
        XCTAssertEqual(outcome.added, 1)
        XCTAssertEqual(outcome.updated, 1)
        XCTAssertEqual(vm.totalCount, 2)

        let updatedNode = vm.servers.first { $0.id == existing.id }!
        XCTAssertEqual(updatedNode.name, "do-sgp-upgraded")
        XCTAssertEqual(updatedNode.cpuCores, 2)
        XCTAssertEqual(updatedNode.port, 2222)
        XCTAssertEqual(updatedNode.renewalDate, customRenewal)
    }

    // MARK: - GCP PKCS#8 RSA JWT 签名与 BigQuery 账单解析测试

    func testGCPPKCS8UnwrapAndRS256JWTSigningVerification() throws {
        // 动态生成 2048-bit RSA 密钥并包装为真实 RFC 5208 PKCS#8 PEM
        let keyAttrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeySizeInBits as String: 2048
        ]
        var error: Unmanaged<CFError>?
        guard let privateKey = SecKeyCreateRandomKey(keyAttrs as CFDictionary, &error),
              let publicKey = SecKeyCopyPublicKey(privateKey),
              let pkcs1DER = SecKeyCopyExternalRepresentation(privateKey, &error) as Data? else {
            XCTFail("Failed to generate RSA test key")
            return
        }

        let pkcs8DER = wrapPKCS1IntoPKCS8(pkcs1DER)
        let pem = """
        -----BEGIN PRIVATE KEY-----
        \(pkcs8DER.base64EncodedString())
        -----END PRIVATE KEY-----
        """

        let saKey = GCPServiceAccountKey(
            clientEmail: "billing-reader@demo-project.iam.gserviceaccount.com",
            privateKey: pem,
            projectId: "demo-project"
        )

        let jwt = try GCPBillingService.makeSignedJWT(for: saKey)
        let segments = jwt.split(separator: ".")
        XCTAssertEqual(segments.count, 3)

        let signingInput = "\(segments[0]).\(segments[1])".data(using: .utf8)!
        let signature = try base64URLDecode(String(segments[2]))

        let verified = SecKeyVerifySignature(
            publicKey,
            .rsaSignatureMessagePKCS1v15SHA256,
            signingInput as CFData,
            signature as CFData,
            &error
        )
        XCTAssertTrue(verified, "RS256 JWT signature must verify against corresponding RSA public key")
    }

    func testGCPTableValidationAndBigQueryResponseParsing() throws {
        let cleaned = try GCPBillingService.sanitizeAndValidateTableFQN("`my-proj-123.billing_export.gcp_billing_export_v1_012345_6789AB_CDEF01`")
        XCTAssertEqual(cleaned, "my-proj-123.billing_export.gcp_billing_export_v1_012345_6789AB_CDEF01")
        XCTAssertThrowsError(try GCPBillingService.sanitizeAndValidateTableFQN("invalid; DROP TABLE x"))

        let bqResponse = """
        {
          "jobComplete": true,
          "rows": [
            {
              "f": [
                { "v": "Compute Engine" },
                { "v": "us-west1" },
                { "v": "7.50" },
                { "v": "-7.50" },
                { "v": "0.00" },
                { "v": "USD" }
              ]
            },
            {
              "f": [
                { "v": "Networking" },
                { "v": "asia-east1" },
                { "v": "2.35" },
                { "v": "0" },
                { "v": "2.35" },
                { "v": "USD" }
              ]
            }
          ]
        }
        """.data(using: .utf8)!

        let summary = try GCPBillingService.parseBigQueryResponse(
            bqResponse,
            projectId: "my-proj-123",
            tableName: cleaned
        )
        XCTAssertEqual(summary.items.count, 2)
        XCTAssertEqual(summary.grossCost, 9.85, accuracy: 0.001)
        XCTAssertEqual(summary.creditsTotal, -7.50, accuracy: 0.001)
        XCTAssertEqual(summary.netCost, 2.35, accuracy: 0.001)
        XCTAssertEqual(summary.currency, "USD")
    }

    @MainActor
    func testCloudBillingViewModelCombinesDOAndGCPTotals() async throws {
        final class InMemorySecrets: SecretStoring, @unchecked Sendable {
            private var storage: [String: String] = [:]
            func saveSecret(_ value: String, account: String) throws { storage[account] = value }
            func readSecret(account: String) -> String? { storage[account] }
            func deleteSecret(account: String) { storage.removeValue(forKey: account) }
        }

        struct MockDO: DigitalOceanClient {
            func fetchBillingSummary(token: String) async throws -> DigitalOceanBillingSummary {
                DigitalOceanBillingSummary(
                    monthToDateUsage: 12.50,
                    monthToDateBalance: 12.50,
                    accountBalance: 0,
                    generatedAt: Date(),
                    recentHistory: [],
                    fetchedAt: Date()
                )
            }
            func fetchDroplets(token: String) async throws -> [ServerNode] { [] }
        }

        struct MockGCP: GCPBillingClient {
            func fetchCurrentMonthBilling(serviceAccount: GCPServiceAccountKey, config: GCPBillingConfig) async throws -> GCPBillingSummary {
                GCPBillingSummary(
                    invoiceMonth: "202612",
                    projectId: "demo",
                    tableName: config.billingTableFQN,
                    grossCost: 10.0,
                    creditsTotal: -6.5,
                    netCost: 3.5,
                    currency: "USD",
                    items: [],
                    fetchedAt: Date()
                )
            }
        }

        let suiteName = "com.orbitnode.billing.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let secrets = InMemorySecrets()
        let vm = CloudBillingViewModel(
            secretStore: secrets,
            doClient: MockDO(),
            gcpBillingClient: MockGCP(),
            userDefaults: defaults
        )

        try vm.saveDigitalOceanToken("dop_v1_test_token")
        await vm.refreshDigitalOceanBilling()
        XCTAssertEqual(vm.doSummary?.monthToDateUsage ?? -1, 12.50, accuracy: 0.001)
        XCTAssertEqual(vm.combinedMonthTotalsByCurrency.first?.total ?? -1, 12.50, accuracy: 0.001)

        // 验证清除凭据会同时清除缓存账单
        vm.clearDigitalOceanToken()
        XCTAssertFalse(vm.isDigitalOceanConfigured)
        XCTAssertNil(vm.doSummary)
    }

    // MARK: - GCP Compute / Vultr / AWS SigV4 / 阿里云 ACS3 单元测试

    func testGCPComputeAggregatedInstancesAndMachineTypeParsing() throws {
        XCTAssertEqual(GCPComputeService.parseMachineTypeSpecs("e2-micro").vcpus, 2)
        XCTAssertEqual(GCPComputeService.parseMachineTypeSpecs("e2-micro").memoryGB, 1.0, accuracy: 0.001)
        XCTAssertEqual(GCPComputeService.parseMachineTypeSpecs("e2-custom-4-8192").vcpus, 4)
        XCTAssertEqual(GCPComputeService.parseMachineTypeSpecs("e2-custom-4-8192").memoryGB, 8.0, accuracy: 0.001)
        XCTAssertEqual(GCPComputeService.parseMachineTypeSpecs("n2-standard-2").memoryGB, 8.0, accuracy: 0.001)

        let json = """
        {
          "items": {
            "zones/us-west1-b": {
              "instances": [
                {
                  "id": "555123456",
                  "name": "oregon-free",
                  "zone": "https://www.googleapis.com/compute/v1/projects/demo/zones/us-west1-b",
                  "machineType": "https://www.googleapis.com/compute/v1/projects/demo/machineTypes/e2-micro",
                  "status": "RUNNING",
                  "disks": [{ "diskSizeGb": "30" }],
                  "networkInterfaces": [
                    {
                      "networkIP": "10.138.0.2",
                      "accessConfigs": [{ "natIP": "34.82.10.20" }]
                    }
                  ],
                  "labels": { "env": "prod" }
                }
              ]
            }
          }
        }
        """.data(using: .utf8)!

        let parsed = try GCPComputeService.parseAggregatedInstancesResponse(json, projectId: "demo")
        XCTAssertEqual(parsed.nodes.count, 1)
        let vm = parsed.nodes[0]
        XCTAssertEqual(vm.name, "oregon-free")
        XCTAssertEqual(vm.provider, .gcp)
        XCTAssertEqual(vm.ipAddress, "34.82.10.20")
        XCTAssertEqual(vm.diskGB, 30)
        XCTAssertEqual(vm.billingCycle, .freeTier)
        XCTAssertTrue(vm.notes.contains("GCP VM #555123456"))
    }

    func testVultrBillingAndInstancesParsing() throws {
        let acctJSON = """
        {
          "account": {
            "balance": -15.0,
            "pending_charges": 6.42,
            "last_payment_amount": -20.0,
            "last_payment_date": "2026-12-01T00:00:00Z"
          }
        }
        """.data(using: .utf8)!
        let acct = try VultrService.parseAccountResponse(acctJSON)
        XCTAssertEqual(acct.balance, -15.0, accuracy: 0.001)
        XCTAssertEqual(acct.pendingCharges, 6.42, accuracy: 0.001)

        let instancesJSON = """
        {
          "instances": [
            {
              "id": "cb676a46-66fd-4dfb-b839-443f2e6c0b60",
              "os": "Ubuntu 24.04 LTS x64",
              "ram": 2048,
              "disk": 55,
              "main_ip": "45.76.10.20",
              "vcpu_count": 2,
              "region": "nrt",
              "plan": "vc2-2c-2gb",
              "label": "tokyo-vultr",
              "status": "active",
              "power_status": "running",
              "allowed_bandwidth": 2000
            }
          ]
        }
        """.data(using: .utf8)!

        let nodes = try VultrService.parseInstancesResponse(instancesJSON, planMonthlyCost: ["vc2-2c-2gb": 12.0])
        XCTAssertEqual(nodes.count, 1)
        let node = nodes[0]
        XCTAssertEqual(node.name, "tokyo-vultr")
        XCTAssertEqual(node.provider, .vultr)
        XCTAssertEqual(node.ipAddress, "45.76.10.20")
        XCTAssertEqual(node.memoryGB, 2.0, accuracy: 0.001)
        XCTAssertEqual(node.price, 12.0, accuracy: 0.001)
        XCTAssertEqual(node.latitude, 35.6762, accuracy: 0.01)
        XCTAssertTrue(node.notes.contains("Vultr #cb676a46"))
    }

    func testAWSSigV4SigningCostExplorerLightsailAndEC2XML() throws {
        let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)
        let req = AWSService.signRequest(
            url: URL(string: "https://ce.us-east-1.amazonaws.com/")!,
            method: "POST",
            region: "us-east-1",
            service: "ce",
            headers: [
                "Content-Type": "application/x-amz-json-1.1",
                "X-Amz-Target": "AWSInsightsIndexService.GetCostAndUsage"
            ],
            body: Data("{}".utf8),
            credentials: AWSCredentials(accessKeyId: "AKIATESTKEY", secretAccessKey: "secret-test-key"),
            date: fixedDate
        )
        let auth = req.value(forHTTPHeaderField: "Authorization") ?? ""
        XCTAssertTrue(auth.hasPrefix("AWS4-HMAC-SHA256 Credential=AKIATESTKEY/"))
        XCTAssertTrue(auth.contains("SignedHeaders=content-type;host;x-amz-date;x-amz-target"))
        XCTAssertTrue(auth.contains("Signature="))

        let ceJSON = """
        {
          "ResultsByTime": [
            {
              "Groups": [
                { "Keys": ["Amazon Lightsail"], "Metrics": { "UnblendedCost": { "Amount": "10.00", "Unit": "USD" } } },
                { "Keys": ["AWS Data Transfer"], "Metrics": { "UnblendedCost": { "Amount": "1.25", "Unit": "USD" } } }
              ]
            }
          ]
        }
        """.data(using: .utf8)!
        let ce = try AWSService.parseCostExplorerResponse(ceJSON, periodStart: "2026-12-01", periodEnd: "2026-12-17")
        XCTAssertEqual(ce.totalCost, 11.25, accuracy: 0.001)
        XCTAssertEqual(ce.items.count, 2)

        let ec2XML = """
        <?xml version="1.0" encoding="UTF-8"?>
        <DescribeInstancesResponse>
          <reservationSet>
            <item>
              <instancesSet>
                <item>
                  <instanceId>i-0abc123456</instanceId>
                  <instanceState><name>running</name></instanceState>
                  <instanceType>t3.small</instanceType>
                  <placement><availabilityZone>ap-northeast-1a</availabilityZone></placement>
                  <privateIpAddress>172.31.0.10</privateIpAddress>
                  <ipAddress>54.65.10.20</ipAddress>
                  <tagSet>
                    <item><key>Name</key><value>tokyo-ec2</value></item>
                  </tagSet>
                </item>
                <item>
                  <instanceId>i-0terminated</instanceId>
                  <instanceState><name>terminated</name></instanceState>
                  <instanceType>t3.micro</instanceType>
                </item>
              </instancesSet>
            </item>
          </reservationSet>
        </DescribeInstancesResponse>
        """.data(using: .utf8)!
        let ec2Nodes = AWSService.parseEC2DescribeInstancesXML(ec2XML, region: "ap-northeast-1")
        XCTAssertEqual(ec2Nodes.count, 1)
        XCTAssertEqual(ec2Nodes[0].name, "tokyo-ec2")
        XCTAssertEqual(ec2Nodes[0].ipAddress, "54.65.10.20")
        XCTAssertEqual(ec2Nodes[0].memoryGB, 2.0, accuracy: 0.001)
        XCTAssertTrue(ec2Nodes[0].notes.contains("AWS EC2 #i-0abc123456"))
    }

    func testAliyunACS3SigningBillingAndECSSWASParsing() throws {
        let req = AliyunService.makeSignedRequest(
            host: "business.aliyuncs.com",
            action: "QueryAccountBalance",
            version: "2017-12-14",
            queryParams: [:],
            credentials: AliyunCredentials(accessKeyId: "LTAITEST", accessKeySecret: "test-secret"),
            nonce: "fixed-nonce-123"
        )
        let auth = req.value(forHTTPHeaderField: "Authorization") ?? ""
        XCTAssertTrue(auth.hasPrefix("ACS3-HMAC-SHA256 Credential=LTAITEST,SignedHeaders="))
        XCTAssertTrue(auth.contains(",Signature="))
        XCTAssertEqual(req.value(forHTTPHeaderField: "x-acs-action"), "QueryAccountBalance")

        let balJSON = """
        { "Success": true, "Data": { "AvailableAmount": "1,234.56", "Currency": "CNY" } }
        """.data(using: .utf8)!
        let bal = try AliyunService.parseAccountBalanceResponse(balJSON)
        XCTAssertEqual(bal.availableAmount, 1234.56, accuracy: 0.001)
        XCTAssertEqual(bal.currency, "CNY")

        let ecsJSON = """
        {
          "Instances": {
            "Instance": [
              {
                "InstanceId": "i-j6c123456",
                "InstanceName": "hk-ecs-prod",
                "RegionId": "cn-hongkong",
                "InstanceType": "ecs.e-c1m2.large",
                "Status": "Running",
                "Cpu": 2,
                "Memory": 4096,
                "ExpiredTime": "2026-12-20T16:00Z",
                "InstanceChargeType": "PrePaid",
                "PublicIpAddress": { "IpAddress": ["47.57.10.20"] }
              }
            ]
          }
        }
        """.data(using: .utf8)!
        let ecsNodes = try AliyunService.parseECSInstancesResponse(ecsJSON, defaultRegion: "cn-hongkong")
        XCTAssertEqual(ecsNodes.count, 1)
        XCTAssertEqual(ecsNodes[0].name, "hk-ecs-prod")
        XCTAssertEqual(ecsNodes[0].ipAddress, "47.57.10.20")
        XCTAssertEqual(ecsNodes[0].memoryGB, 4.0, accuracy: 0.001)
        XCTAssertNotNil(ecsNodes[0].renewalDate)
        XCTAssertTrue(ecsNodes[0].notes.contains("Aliyun ECS #i-j6c123456"))
    }

    @MainActor
    func testDrawerDetentsAndDragThresholds() {
        let regular = DrawerLayout(height: 810, bottom: 34, largeText: false, serverCount: 4)
        let small = DrawerLayout(height: 647, bottom: 12, largeText: false, serverCount: 4)
        let enlarged = DrawerLayout(height: 810, bottom: 34, largeText: true, serverCount: 4)
        let single = DrawerLayout(height: 810, bottom: 34, largeText: false, serverCount: 1)

        XCTAssertEqual(regular.preview - regular.compact, 2 * regular.row)
        for layout in [regular, small, enlarged, single] {
            XCTAssertEqual(layout.mapAttributionInset, layout.compact)
        }
        for layout in [small, enlarged, single] {
            XCTAssertEqual(layout.preview - layout.compact, layout.row)
            XCTAssertLessThan(layout.preview, layout.expanded)
            XCTAssertLessThan(layout.expanded, layout.height)
        }
        XCTAssertEqual(regular.target(from: .compact, travel: -120), .preview)
        XCTAssertEqual(regular.target(from: .preview, travel: -120), .expanded)
        XCTAssertEqual(regular.target(from: .expanded, travel: -120), .expanded)
        XCTAssertEqual(regular.target(from: .expanded, travel: 120), .preview)
        XCTAssertEqual(regular.target(from: .preview, travel: 12), .preview)
        XCTAssertEqual(regular.target(from: .preview, travel: 120), .compact)
        XCTAssertEqual(regular.target(from: .compact, travel: 120), .compact)
    }

    @MainActor
    func testFocusingFilteredServerCollapsesDrawerWithoutLosingFilter() throws {
        let (storage, directory, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suiteName)
        }
        let model = OrbitViewModel(storageService: storage, userDefaults: defaults)
        XCTAssertEqual(model.drawerPosition, .preview)
        model.drawerPosition = .expanded
        model.selectedProviderFilter = .gcp
        let server = try XCTUnwrap(model.filteredServers.first)
        let start = model.cameraPosition
        model.focusOnServer(server)
        let flight = try XCTUnwrap(model.cameraFlight)
        XCTAssertEqual(model.cameraPosition, start)
        XCTAssertEqual(flight.target.centerCoordinate.latitude, server.latitude)
        XCTAssertEqual(flight.target.centerCoordinate.longitude, server.longitude)
        XCTAssertGreaterThan(flight.duration, 0)
        model.focusOnServer(server)
        XCTAssertNotEqual(model.cameraFlight?.id, flight.id)
        XCTAssertEqual(model.drawerPosition, .compact)
        XCTAssertEqual(model.selectedServerID, server.id)
        XCTAssertEqual(model.selectedProviderFilter, .gcp)
        XCTAssertEqual(model.totalCount, 4)

        let latest = try XCTUnwrap(model.cameraFlight)
        model.finishFlight(flight)
        XCTAssertNil(model.presentedDetail)
        XCTAssertEqual(model.cameraFlight?.id, latest.id)
        model.resetGlobeCamera()
        model.finishFlight(latest)
        XCTAssertNil(model.presentedDetail)
        XCTAssertNil(model.selectedServerID)

        model.focusOnServer(server)
        model.finishFlight(try XCTUnwrap(model.cameraFlight))
        XCTAssertEqual(model.presentedDetail, .server(server.id))
        model.focusOnServer(server)
        model.presentedDetail = nil
        model.finishFlight(try XCTUnwrap(model.cameraFlight))
        XCTAssertNil(model.presentedDetail)
    }

    @MainActor
    func testCameraFlightUsesShortWayAcrossDateLineAndNorth() {
        XCTAssertEqual(GlobeFlight.nearestAngle(-121, from: 139), 239)
        XCTAssertEqual(GlobeFlight.nearestAngle(139, from: -121), -221)
        XCTAssertEqual(GlobeFlight.nearestAngle(0, from: 355), 360)
        XCTAssertEqual(GlobeFlight.nearestAngle(20, from: 30), 20)

        let west = MapCamera(centerCoordinate: .init(latitude: 45, longitude: -121), distance: 3_400_000)
        let east = MapCamera(centerCoordinate: .init(latitude: 35, longitude: 139), distance: 4_200_000)
        XCTAssertGreaterThan(GlobeFlight.peakDistance(from: west, to: east), east.distance)
        XCTAssertEqual(GlobeFlight.peakDistance(from: west, to: west), west.distance)
        let overview = OrbitViewModel.defaultGlobeCamera
        XCTAssertEqual(GlobeFlight.peakDistance(from: west, to: overview), overview.distance)

        let plainFlight = GlobeFlight(target: west, duration: 0.9, detail: nil)
        XCTAssertEqual(plainFlight.framedTarget.centerCoordinate.latitude, west.centerCoordinate.latitude, accuracy: 0.0001)
        let detailFlight = GlobeFlight(target: west, duration: 0.9, detail: .userLocation)
        XCTAssertLessThan(detailFlight.framedTarget.centerCoordinate.latitude, west.centerCoordinate.latitude)
        XCTAssertEqual(detailFlight.framedTarget.centerCoordinate.longitude, west.centerCoordinate.longitude, accuracy: 0.0001)
    }

    func testServerAnnotationDotAnchorAlignsExactDotCenter() {
        let expectedY = (ServerAnnotationView.dotFrameSize / 2.0) / ServerAnnotationView.totalHeight
        XCTAssertEqual(ServerAnnotationView.dotAnchor.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(ServerAnnotationView.dotAnchor.y, expectedY, accuracy: 0.0001)
    }

    // MARK: - IP 地理定位测试

    func testIPGeoLocationPrivateDetectionAndResponseParsing() throws {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }
        L10n.currentLanguage = .english

        XCTAssertTrue(IPGeoLocationService.isPrivateOrReservedIP("10.0.0.1"))
        XCTAssertTrue(IPGeoLocationService.isPrivateOrReservedIP("192.168.1.5"))
        XCTAssertTrue(IPGeoLocationService.isPrivateOrReservedIP("172.16.20.1"))
        XCTAssertTrue(IPGeoLocationService.isPrivateOrReservedIP("198.51.100.42"))
        XCTAssertTrue(IPGeoLocationService.isPrivateOrReservedIP("::1"))
        XCTAssertFalse(IPGeoLocationService.isPrivateOrReservedIP("8.8.8.8"))
        XCTAssertFalse(IPGeoLocationService.isPrivateOrReservedIP("34.82.10.20"))

        let ipWhoisJSON = """
        {
          "ip": "34.82.10.20",
          "success": true,
          "country": "United States",
          "region": "Oregon",
          "city": "The Dalles",
          "latitude": 45.5945645,
          "longitude": -121.1786823,
          "connection": { "isp": "Google LLC" }
        }
        """.data(using: .utf8)!
        let whois = try IPGeoLocationService.parseIPWhoisResponse(ipWhoisJSON, fallbackIP: "34.82.10.20")
        XCTAssertEqual(whois.latitude, 45.5945, accuracy: 0.001)
        XCTAssertEqual(whois.longitude, -121.1786, accuracy: 0.001)
        XCTAssertEqual(whois.displayRegionName, "The Dalles, Oregon, United States")
        XCTAssertEqual(whois.isp, "Google LLC")

        let ipInfoJSON = """
        {
          "ip": "34.82.10.20",
          "city": "The Dalles",
          "region": "Oregon",
          "country": "US",
          "loc": "45.5946,-121.1787",
          "org": "AS396982 Google LLC"
        }
        """.data(using: .utf8)!
        let ipinfo = try IPGeoLocationService.parseIPInfoResponse(ipInfoJSON, fallbackIP: "34.82.10.20")
        XCTAssertEqual(ipinfo.latitude, 45.5946, accuracy: 0.0001)
        XCTAssertEqual(ipinfo.longitude, -121.1787, accuracy: 0.0001)
        XCTAssertTrue(ipinfo.displayRegionName.contains("The Dalles"))
        XCTAssertTrue(ipinfo.displayRegionName.contains("Oregon"))

        let ipapiIsJSON = """
        {
          "ip": "34.82.10.20",
          "is_bogon": false,
          "location": {
            "country": "United States",
            "country_code": "US",
            "state": "Oregon",
            "city": "The Dalles",
            "latitude": 45.5946,
            "longitude": -121.1787
          },
          "company": { "name": "Google LLC" }
        }
        """.data(using: .utf8)!
        let ipapiIs = try IPGeoLocationService.parseIPAPIIsResponse(ipapiIsJSON, fallbackIP: "34.82.10.20")
        XCTAssertEqual(ipapiIs.latitude, 45.5946, accuracy: 0.0001)
        XCTAssertEqual(ipapiIs.displayRegionName, "The Dalles, Oregon, United States")

        let geoJSJSON = """
        {
          "ip": "128.199.10.20",
          "city": "Singapore",
          "region": "Central Singapore",
          "country": "Singapore",
          "latitude": "1.2897",
          "longitude": "103.8501",
          "organization_name": "DigitalOcean, LLC"
        }
        """.data(using: .utf8)!
        let geojs = try IPGeoLocationService.parseGeoJSResponse(geoJSJSON, fallbackIP: "128.199.10.20")
        XCTAssertEqual(geojs.displayRegionName, "Singapore")
        XCTAssertEqual(geojs.latitude, 1.2897, accuracy: 0.001)

        // (0, 0) 空岛坐标应被拒绝
        let bogusJSON = """
        { "ip": "1.2.3.4", "success": true, "latitude": 0.0, "longitude": 0.0 }
        """.data(using: .utf8)!
        XCTAssertThrowsError(try IPGeoLocationService.parseIPWhoisResponse(bogusJSON, fallbackIP: "1.2.3.4"))
    }

    func testGeoIPRegionNamesDeduplicateOnlyMatchingPlaces() throws {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }
        let singapore = try IPGeoLocationService.parseIPInfoResponse(
            Data(#"{"city":"Singapore","region":"Central Singapore","country":"SG","loc":"1.29,103.85"}"#.utf8),
            fallbackIP: "128.199.10.20"
        )
        let york = try IPGeoLocationService.parseIPInfoResponse(
            Data(#"{"city":"York","region":"New York","country":"US","loc":"42.87,-77.89"}"#.utf8),
            fallbackIP: "1.1.1.1"
        )
        L10n.currentLanguage = .zhHans
        XCTAssertEqual(singapore.displayRegionName, "新加坡")
        XCTAssertEqual(york.displayRegionName, "York, New York, 美国")
        L10n.currentLanguage = .english
        XCTAssertEqual(singapore.displayRegionName, "Singapore")
        XCTAssertEqual(york.displayRegionName, "York, New York, United States")
    }

    @MainActor
    func testGeoIPSourceOrderAndServerUpdates() async throws {
        // 只在当前测试会话中拦截请求，不访问定位服务或依赖实时数据。
        final class GeoProtocol: URLProtocol, @unchecked Sendable {
            struct Reply {
                let url: String
                let status: Int
                let body: String
            }

            static let replies = OSAllocatedUnfairLock(initialState: [Reply]())
            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func stopLoading() {}

            override func startLoading() {
                let reply = Self.replies.withLock { $0.isEmpty ? nil : $0.removeFirst() }
                guard let url = request.url, let reply else {
                    XCTFail("Unexpected GeoIP request: \(request)")
                    client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                    return
                }
                XCTAssertEqual(url.absoluteString, reply.url)
                XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
                let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
        }

        let originalLang = L10n.currentLanguage
        let (storage, directory, defaults, suite) = makeTempStorage()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GeoProtocol.self]
        let session = URLSession(configuration: config)
        defer {
            session.invalidateAndCancel()
            GeoProtocol.replies.withLock { $0.removeAll() }
            L10n.currentLanguage = originalLang
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: directory)
        }
        L10n.currentLanguage = .zhHans
        let ip = "34.82.10.20"
        let endpoints = [
            "https://ipinfo.io/\(ip)/json", "https://api.ipapi.is/?q=\(ip)",
            "https://ipwho.is/\(ip)", "https://get.geojs.io/v1/ip/geo/\(ip).json"
        ]
        let node = ServerNode(name: "Oregon", provider: .gcp, regionName: "San Jose",
                              latitude: 37.33, longitude: -121.89, ipAddress: ip, port: 443)
        let local = ServerNode(name: "LAN", provider: .other, regionName: "Manual",
                               latitude: 30, longitude: 120, ipAddress: "192.168.1.10")
        try storage.saveServers([node, local])
        let locator = IPGeoLocationService(session: session)
        let model = OrbitViewModel(storageService: storage, geoLocator: locator, userDefaults: defaults)
        let limited = GeoProtocol.Reply(url: endpoints[0], status: 429, body: "{}")
        let invalid = GeoProtocol.Reply(url: endpoints[1], status: 200,
                                        body: #"{"location":{"latitude":0,"longitude":0}}"#)
        GeoProtocol.replies.withLock {
            $0 = [.init(url: endpoints[0], status: 200, body: #"{"city":"The Dalles","region":"Oregon","country":"US","loc":"45.5946,-121.1787"}"#)]
        }
        await model.relocateServerByIP(node)
        XCTAssertEqual(model.servers[0].regionName, "The Dalles, Oregon, 美国")
        XCTAssertEqual(model.servers[0].latitude, 45.5946)
        XCTAssertEqual(model.servers[0].longitude, -121.1787)
        XCTAssertEqual(model.servers[0].port, 443)
        XCTAssertTrue(GeoProtocol.replies.withLock { $0.isEmpty })

        GeoProtocol.replies.withLock {
            $0 = [limited, .init(url: endpoints[1], status: 200, body: #"{"location":{"city":"The Dalles","state":"Oregon","country":"United States","latitude":45.59,"longitude":-121.18}}"#)]
        }
        await model.relocateAllServersByIP()
        let saved = storage.loadInitialServers()
        XCTAssertEqual(saved[0].latitude, 45.59)
        XCTAssertEqual(saved[0].regionName, "The Dalles, Oregon, 美国")
        XCTAssertEqual(saved[1], local)
        XCTAssertTrue(GeoProtocol.replies.withLock { $0.isEmpty })

        GeoProtocol.replies.withLock {
            $0 = [limited, invalid, .init(url: endpoints[2], status: 200, body: #"{"success":false}"#),
                  .init(url: endpoints[3], status: 200, body: #"{"latitude":"45.6","longitude":"-121.2","city":"The Dalles"}"#)]
        }
        let fallback = try await locator.locate(hostOrIP: ip)
        XCTAssertEqual(fallback.city, "The Dalles")
        XCTAssertEqual(fallback.longitude, -121.2)
        XCTAssertTrue(GeoProtocol.replies.withLock { $0.isEmpty })

        GeoProtocol.replies.withLock { $0 = endpoints.map { .init(url: $0, status: 503, body: "{}") } }
        await model.relocateAllServersByIP()
        XCTAssertEqual(model.servers, saved)
        XCTAssertEqual(storage.loadInitialServers(), saved)
        XCTAssertTrue(GeoProtocol.replies.withLock { $0.isEmpty })
    }

    @MainActor
    func testServerFormAndCloudSyncUseIPGeoLocation() async {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }
        L10n.currentLanguage = .english

        struct MockLocator: IPGeoLocating {
            func locate(hostOrIP: String) async throws -> IPGeoLocationResult {
                if hostOrIP == "45.76.10.20" {
                    return IPGeoLocationResult(
                        resolvedIP: hostOrIP,
                        latitude: 35.6895,
                        longitude: 139.6917,
                        city: "Tokyo",
                        region: "Tokyo",
                        country: "Japan",
                        isp: "Vultr"
                    )
                }
                throw IPGeoLocationError.lookupFailed("not found")
            }
        }

        let form = ServerFormViewModel(geoLocator: MockLocator())
        form.name = "Tokyo Node"
        form.ipAddress = "45.76.10.20"
        XCTAssertFalse(form.hasCoordinatesFilled)

        let success = await form.locateFromIPAddress()
        XCTAssertTrue(success)
        XCTAssertTrue(form.hasCoordinatesFilled)
        XCTAssertEqual(form.regionName, "Tokyo, Japan")
        XCTAssertEqual(form.latitudeText, "35.6895")
        XCTAssertEqual(form.longitudeText, "139.6917")
    }

    // MARK: - 双语本地化完整性与英文 UI 测试

    func testBilingualLocalizationParityAndEnglishUI() throws {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }

        let zhPath = try XCTUnwrap(Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "zh-Hans"))
        let enPath = try XCTUnwrap(Bundle.main.path(forResource: "Localizable", ofType: "strings", inDirectory: nil, forLocalization: "en"))

        let zhDict = try XCTUnwrap(NSDictionary(contentsOfFile: zhPath) as? [String: String])
        let enDict = try XCTUnwrap(NSDictionary(contentsOfFile: enPath) as? [String: String])

        XCTAssertGreaterThan(zhDict.count, 100)
        XCTAssertEqual(Set(zhDict.keys), Set(enDict.keys), "zh-Hans and en Localizable.strings must have identical keys")

        // 确保英文字符串表中没有遗漏翻译的中文字符
        for (key, value) in enDict {
            let hasCJK = value.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
            XCTAssertFalse(hasCJK, "English localization key '\(key)' unexpectedly contains CJK characters: \(value)")
        }

        // 验证英文模式下的核心 UI 文案
        L10n.currentLanguage = .english
        XCTAssertEqual(CloudProvider.aliyun.displayName, "Alibaba Cloud")
        XCTAssertEqual(CloudProvider.other.displayName, "Other")
        XCTAssertEqual(BillingCycle.monthly.displayName, "Monthly")
        XCTAssertEqual(BillingCycle.freeTier.displayName, "Free Tier")
        XCTAssertEqual(ProbeState.online(latencyMs: 25).statusLabel, "Online")
        XCTAssertEqual(ProbeState.unknown.statusLabel, "Untested")
        XCTAssertEqual(L10n.tr("drawer.title"), "Servers")
        XCTAssertEqual(L10n.tr("billing.title"), "Cloud Billing & Sync")

        // 验证中文模式下的核心 UI 文案
        L10n.currentLanguage = .zhHans
        XCTAssertEqual(CloudProvider.aliyun.displayName, "阿里云")
        XCTAssertEqual(BillingCycle.monthly.displayName, "月付")
        XCTAssertEqual(L10n.tr("drawer.title"), "服务器列表")
    }

    @MainActor
    func testLocalizedRegionNameNotesAndGeoIPFollowAppLanguage() {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }

        // 1. GeoIP ISO 国家码跟随 App 语言而非系统 Locale
        let geoResult = IPGeoLocationResult(
            resolvedIP: "34.82.10.20",
            latitude: 45.5946,
            longitude: -121.1787,
            city: "The Dalles",
            region: "Oregon",
            country: "US",
            isp: "Google LLC"
        )
        L10n.currentLanguage = .english
        XCTAssertEqual(geoResult.displayRegionName, "The Dalles, Oregon, United States")
        L10n.currentLanguage = .zhHans
        XCTAssertEqual(geoResult.displayRegionName, "The Dalles, Oregon, 美国")

        // 2. 历史已持久化节点的位置名称与结构化备注在英文模式下无中文残留
        let legacyGCP = ServerNode(
            name: "oregon-vm",
            provider: .gcp,
            regionName: "The Dalles, Oregon, 美国",
            latitude: 45.5946,
            longitude: -121.1787,
            ipAddress: "34.82.10.20",
            notes: "GCP VM #555123456 | 项目：demo-proj | 可用区：us-west1-b | 机型：e2-micro | 状态：RUNNING | 标签：env=prod"
        )
        let legacyDO = ServerNode(
            name: "sgp-droplet",
            provider: .digitalOcean,
            regionName: "DigitalOcean SGP1 新加坡",
            latitude: 1.3521,
            longitude: 103.8198,
            ipAddress: "128.199.10.20",
            notes: "DO Droplet #9876543 | 系统：Ubuntu 24.04 x64 | 规格：s-2vcpu-2gb | 状态：active | 标签：prod, api"
        )

        L10n.currentLanguage = .english
        XCTAssertEqual(legacyGCP.localizedRegionName, "The Dalles, Oregon, United States")
        XCTAssertEqual(
            legacyGCP.localizedNotes,
            "GCP VM #555123456 | Project: demo-proj | Zone: us-west1-b | Machine: e2-micro | Status: RUNNING | Tags: env=prod"
        )
        XCTAssertEqual(legacyDO.localizedRegionName, "DigitalOcean SGP1 Singapore")
        XCTAssertEqual(
            legacyDO.localizedNotes,
            "DO Droplet #9876543 | OS: Ubuntu 24.04 x64 | Spec: s-2vcpu-2gb | Status: active | Tags: prod, api"
        )
        XCTAssertEqual(CloudBillingViewModel.extractCloudInstanceTag(from: legacyGCP.localizedNotes), "GCP VM #555123456")
        XCTAssertEqual(CloudBillingViewModel.extractCloudInstanceTag(from: legacyDO.localizedNotes), "DO Droplet #9876543")

        // 确保示例节点在英文模式下不含任何中文字符
        let sampleNodes = SampleServers.makeDefault()
        for sample in sampleNodes {
            let hasRegionCJK = sample.localizedRegionName.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
            let hasNotesCJK = sample.localizedNotes.unicodeScalars.contains { (0x4E00...0x9FFF).contains($0.value) }
            XCTAssertFalse(hasRegionCJK, "Sample region unexpectedly contains CJK: \(sample.localizedRegionName)")
            XCTAssertFalse(hasNotesCJK, "Sample notes unexpectedly contain CJK: \(sample.localizedNotes)")
        }

        // 切回中文模式时反向本地化也正常生效
        L10n.currentLanguage = .zhHans
        let englishSaved = ServerNode(
            name: "en-vm",
            provider: .gcp,
            regionName: "The Dalles, Oregon, United States",
            latitude: 45.5946,
            longitude: -121.1787,
            ipAddress: "34.82.10.20",
            notes: "GCP VM #555123456 | Project: demo-proj | Zone: us-west1-b | Machine: e2-micro | Status: RUNNING | Tags: env=prod"
        )
        XCTAssertEqual(englishSaved.localizedRegionName, "The Dalles, Oregon, 美国")
        XCTAssertEqual(
            englishSaved.localizedNotes,
            "GCP VM #555123456 | 项目：demo-proj | 可用区：us-west1-b | 机型：e2-micro | 状态：RUNNING | 标签：env=prod"
        )
    }

    func testDefaultCloudProviderOrder() {
        XCTAssertEqual(
            CloudProvider.integratedProviders,
            [.aws, .gcp, .azure, .aliyun, .digitalOcean, .vultr]
        )
        XCTAssertEqual(
            CloudProvider.allCases,
            [.aws, .gcp, .azure, .aliyun, .digitalOcean, .vultr, .other]
        )
    }

    // MARK: - v1.1.0 "Perigee" Tests (Launch Splash, User Location, Microsoft Azure Global & China)

    func testLaunchSplashPhasesAndReduceMotion() throws {
        let screen = try XCTUnwrap(Bundle.main.object(forInfoDictionaryKey: "UILaunchScreen") as? [String: Any])
        let mark = try XCTUnwrap(UIImage(named: XCTUnwrap(screen["UIImageName"] as? String)))
        XCTAssertEqual(mark.size, CGSize(width: 104, height: 104))
        XCTAssertNotNil(UIColor(named: try XCTUnwrap(screen["UIColorName"] as? String)))
        XCTAssertLessThan(LaunchFrame.duration, 0.95) // Finish before the scheduled location refresh.
        XCTAssertLessThan(LaunchFrame.reducedDuration, LaunchFrame.duration)

        let first = LaunchFrame(progress: 0, reduceMotion: false)
        XCTAssertEqual(first.orbit, 0)
        XCTAssertEqual(first.sky, 0)
        XCTAssertEqual(first.opacity, 1)
        let logo = LaunchFrame(progress: 0.5, reduceMotion: false)
        XCTAssertEqual(logo.orbit, 1)
        XCTAssertEqual(logo.flight, 0)
        let last = LaunchFrame(progress: 1, reduceMotion: false)
        XCTAssertEqual(last.flight, 1)
        XCTAssertEqual(last.opacity, 0)
        let screenSize = CGSize(width: 402, height: 874)
        let launchRect = CGRect(x: 149, y: 385, width: 104, height: 104)
        for top in [53.0, 74.5, 106.0] {
            let target = CGRect(x: 20, y: top, width: 39, height: 39)
            XCTAssertEqual(logo.markRect(in: screenSize, initialSide: mark.size.width, destination: target), launchRect)
            XCTAssertEqual(last.markRect(in: screenSize, initialSide: mark.size.width, destination: target), target)
        }

        var previous = first
        var reducedOpacity = 1.0
        for step in 0...100 {
            let progress = Double(step) / 100
            let frame = LaunchFrame(progress: progress, reduceMotion: false)
            XCTAssertGreaterThanOrEqual(frame.orbit, previous.orbit)
            XCTAssertGreaterThanOrEqual(frame.flight, previous.flight)
            XCTAssertLessThanOrEqual(frame.opacity, previous.opacity)
            if frame.flight > 0 { XCTAssertEqual(frame.orbit, 1) }
            previous = frame

            let reduced = LaunchFrame(progress: progress, reduceMotion: true)
            XCTAssertEqual(reduced.orbit, 0)
            XCTAssertEqual(reduced.flight, 0)
            XCTAssertEqual(reduced.sky, 0)
            XCTAssertLessThanOrEqual(reduced.opacity, reducedOpacity)
            reducedOpacity = reduced.opacity
        }
        XCTAssertEqual(reducedOpacity, 0)
    }

    @MainActor
    func testPendingActivitySurvivesOverlappingLookupsAndProbeCancellation() async throws {
        let (storage, directory, defaults, suite) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: directory)
            defaults.removePersistentDomain(forName: suite)
        }

        struct PendingLocator: IPGeoLocating {
            let started: XCTestExpectation
            let editorGate: AsyncStream<Void>
            let detailsGate: AsyncStream<Void>

            func locate(hostOrIP: String) async throws -> IPGeoLocationResult {
                started.fulfill()
                let gate = hostOrIP == "editor.example" ? editorGate : detailsGate
                for await _ in gate { break }
                throw URLError(.timedOut)
            }
        }
        struct Prober: TCPProbing {
            func probe(host: String, port: Int, timeout: TimeInterval) async -> ProbeState {
                .online(latencyMs: 15)
            }
        }

        let started = expectation(description: "Editor and detail sheet lookups started")
        started.expectedFulfillmentCount = 2
        let (editorGate, release) = AsyncStream<Void>.makeStream()
        let (detailsGate, detailsRelease) = AsyncStream<Void>.makeStream()
        defer { detailsRelease.finish() }
        let model = OrbitViewModel(storageService: storage, probeService: Prober(),
                                   geoLocator: PendingLocator(started: started, editorGate: editorGate, detailsGate: detailsGate),
                                   userDefaults: defaults)
        let node = try XCTUnwrap(model.servers.first)
        XCTAssertFalse(model.hasPendingActivity)
        let form = model.makeServerForm(server: node)
        form.ipAddress = "editor.example"
        let editor = Task { await form.locateFromIPAddress() }
        let details = Task { await model.relocateServerByIP(node) }
        await fulfillment(of: [started], timeout: 2)
        XCTAssertTrue(model.hasPendingActivity)
        XCTAssertTrue(model.relocatingServerIDs.contains(node.id))

        details.cancel()
        await details.value
        XCTAssertTrue(model.relocatingServerIDs.isEmpty)
        XCTAssertTrue(model.hasPendingActivity)
        release.finish()
        _ = await editor.value
        XCTAssertFalse(model.hasPendingActivity)

        model.probeServer(node)
        XCTAssertTrue(model.hasPendingActivity)
        model.probeAllServers()
        XCTAssertTrue(model.hasPendingActivity)
        model.applyImportedServers([], mode: .replace)
        XCTAssertFalse(model.hasPendingActivity)
    }

    func testUserLocationAnnotationAnchorAndHaversineDistance() {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }

        let expectedY = (UserLocationAnnotationView.dotFrameSize / 2.0) / UserLocationAnnotationView.totalHeight
        XCTAssertEqual(UserLocationAnnotationView.dotAnchor.x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(UserLocationAnnotationView.dotAnchor.y, expectedY, accuracy: 0.0001)

        let shanghai = UserLocationSnapshot(
            latitude: 31.2304,
            longitude: 121.4737,
            regionName: "Shanghai, 中国",
            source: .deviceGPS,
            ipAddress: nil,
            isp: nil,
            accuracyMeters: 50,
            updatedAt: Date()
        )
        let tokyo = ServerNode(name: "Tokyo", provider: .vultr, regionName: "Tokyo", latitude: 35.6762, longitude: 139.6503, ipAddress: "45.76.1.1")
        let oregon = ServerNode(name: "Oregon", provider: .gcp, regionName: "Oregon", latitude: 45.5946, longitude: -121.1787, ipAddress: "34.82.1.1")

        let kmToTokyo = shanghai.distanceKilometers(toLatitude: tokyo.latitude, longitude: tokyo.longitude)
        XCTAssertGreaterThan(kmToTokyo, 1700)
        XCTAssertLessThan(kmToTokyo, 1820)

        let nearest = shanghai.nearestServer(in: [oregon, tokyo])
        XCTAssertEqual(nearest?.server.id, tokyo.id)

        L10n.currentLanguage = .zhHans
        XCTAssertEqual(
            UserLocationSnapshot.formatPlacemarkRegion(city: "Singapore", administrativeArea: "Central Singapore", country: "Singapore", isoCountryCode: "SG"),
            "新加坡"
        )
        L10n.currentLanguage = .english
        XCTAssertEqual(
            UserLocationSnapshot.formatPlacemarkRegion(city: "Singapore", administrativeArea: "Central Singapore", country: "Singapore", isoCountryCode: "SG"),
            "Singapore"
        )
    }

    @MainActor
    func testUserLocationModesGPSAndLocalIPAndPersistence() async throws {
        final class SelfIPProtocol: URLProtocol {
            struct Reply { let url: String; let status: Int; let body: String }
            static let replies = OSAllocatedUnfairLock(initialState: [Reply]())

            override class func canInit(with request: URLRequest) -> Bool { true }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func stopLoading() {}

            override func startLoading() {
                let reply = Self.replies.withLock { $0.isEmpty ? nil : $0.removeFirst() }
                guard let url = request.url, let reply else {
                    XCTFail("Unexpected self-IP GeoIP request: \(request)")
                    client?.urlProtocol(self, didFailWithError: URLError(.badURL))
                    return
                }
                XCTAssertEqual(url.absoluteString, reply.url)
                XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
                let response = HTTPURLResponse(url: url, statusCode: reply.status, httpVersion: nil, headerFields: nil)!
                client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                client?.urlProtocol(self, didLoad: Data(reply.body.utf8))
                client?.urlProtocolDidFinishLoading(self)
            }
        }

        final class MockGPSProvider: DeviceLocationProviding, @unchecked Sendable {
            private let lock = OSAllocatedUnfairLock<Result<UserLocationSnapshot, Error>>(
                initialState: .failure(UserLocationError.permissionDenied)
            )
            func setResult(_ result: Result<UserLocationSnapshot, Error>) {
                lock.withLock { $0 = result }
            }
            func requestCurrentLocation() async throws -> UserLocationSnapshot {
                try lock.withLock { $0 }.get()
            }
        }

        let originalLang = L10n.currentLanguage
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SelfIPProtocol.self]
        let session = URLSession(configuration: config)
        defer {
            session.invalidateAndCancel()
            SelfIPProtocol.replies.withLock { $0.removeAll() }
            L10n.currentLanguage = originalLang
            defaults.removePersistentDomain(forName: suiteName)
            try? FileManager.default.removeItem(at: tempDir)
        }
        L10n.currentLanguage = .zhHans

        let locator = IPGeoLocationService(session: session)
        let mockGPS = MockGPSProvider()
        let vm = OrbitViewModel(
            storageService: storage,
            geoLocator: locator,
            deviceLocationProvider: mockGPS,
            userDefaults: defaults
        )
        XCTAssertEqual(vm.userLocationMode, .off)
        XCTAssertNil(vm.userLocation)

        // 1. 本机公网 IP 定位：ipinfo 429 自动降级至 api.ipapi.is
        SelfIPProtocol.replies.withLock {
            $0 = [
                .init(url: "https://ipinfo.io/json", status: 429, body: "{}"),
                .init(
                    url: "https://api.ipapi.is/",
                    status: 200,
                    body: #"{"ip":"203.0.113.88","company":{"name":"China Telecom"},"location":{"city":"Shanghai","state":"Shanghai","country":"China","latitude":31.2304,"longitude":121.4737}}"#
                )
            ]
        }
        vm.setUserLocationMode(.localIP, autoRefresh: false)
        await vm.refreshUserLocation(focusOnGlobe: false, showSuccessToast: false)
        XCTAssertEqual(vm.userLocationMode, .localIP)
        XCTAssertEqual(vm.userLocation?.source, .localIP)
        XCTAssertEqual(vm.userLocation?.ipAddress, "203.0.113.88")
        XCTAssertEqual(vm.userLocation?.regionName, "Shanghai, 中国")
        XCTAssertEqual(vm.userLocation?.isp, "China Telecom")
        XCTAssertTrue(SelfIPProtocol.replies.withLock { $0.isEmpty })
        let start = vm.cameraPosition
        vm.focusOnUserLocation(openDetail: true)
        XCTAssertEqual(vm.cameraPosition, start)
        XCTAssertEqual(vm.cameraFlight?.target.centerCoordinate.latitude, 31.2304)
        XCTAssertEqual(vm.cameraFlight?.target.centerCoordinate.longitude, 121.4737)
        XCTAssertEqual(vm.drawerPosition, .compact)
        XCTAssertNil(vm.presentedDetail)
        vm.finishFlight(try XCTUnwrap(vm.cameraFlight))
        XCTAssertEqual(vm.presentedDetail, .userLocation)
        vm.presentedDetail = nil

        // 2. 重建 OrbitViewModel 应恢复已保存的用户位置模式与快照
        let relaunched = OrbitViewModel(
            storageService: storage,
            geoLocator: locator,
            deviceLocationProvider: mockGPS,
            userDefaults: defaults
        )
        XCTAssertEqual(relaunched.userLocationMode, .localIP)
        XCTAssertEqual(relaunched.userLocation?.ipAddress, "203.0.113.88")

        // 3. iPhone GPS 权限拒绝时置位 isUserLocationPermissionDenied
        mockGPS.setResult(.failure(UserLocationError.permissionDenied))
        vm.setUserLocationMode(.deviceGPS, autoRefresh: false)
        await vm.refreshUserLocation(focusOnGlobe: false, showSuccessToast: false)
        XCTAssertTrue(vm.isUserLocationPermissionDenied)
        XCTAssertNotNil(vm.userLocationError)

        // 4. iPhone GPS 成功返回位置
        let gpsSnapshot = UserLocationSnapshot(
            latitude: 35.6895,
            longitude: 139.6917,
            regionName: "Tokyo, 日本",
            source: .deviceGPS,
            ipAddress: nil,
            isp: nil,
            accuracyMeters: 25,
            updatedAt: Date()
        )
        mockGPS.setResult(.success(gpsSnapshot))
        await vm.refreshUserLocation(focusOnGlobe: true, showSuccessToast: false)
        XCTAssertFalse(vm.isUserLocationPermissionDenied)
        XCTAssertNil(vm.userLocationError)
        XCTAssertEqual(vm.userLocation?.source, .deviceGPS)
        XCTAssertEqual(vm.userLocation?.latitude ?? 0, 35.6895, accuracy: 0.0001)

        // 5. 关闭定位清除当前位置快照
        vm.setUserLocationMode(.off)
        XCTAssertEqual(vm.userLocationMode, .off)
        XCTAssertNil(vm.userLocation)
    }

    func testAzureEnvironmentsOAuthCostManagementAndVMSync() throws {
        let originalLang = L10n.currentLanguage
        defer { L10n.currentLanguage = originalLang }
        L10n.currentLanguage = .zhHans

        // 1. CloudProvider 宽容解析支持国际版与世纪互联中国版别名
        XCTAssertEqual(CloudProvider.parseFlexible("Azure"), .azure)
        XCTAssertEqual(CloudProvider.parseFlexible("Microsoft Azure"), .azure)
        XCTAssertEqual(CloudProvider.parseFlexible("Azure China"), .azure)
        XCTAssertEqual(CloudProvider.parseFlexible("21Vianet"), .azure)
        XCTAssertEqual(CloudProvider.parseFlexible("世纪互联"), .azure)
        XCTAssertEqual(CloudProvider.parseFlexible("微软云"), .azure)

        // 2. 国际版 vs 中国版端点、OAuth2 Scope 与默认币种校验
        XCTAssertEqual(AzureCloudEnvironment.global.authorityHost, "https://login.microsoftonline.com")
        XCTAssertEqual(AzureCloudEnvironment.global.managementBaseURL, "https://management.azure.com")
        XCTAssertEqual(AzureCloudEnvironment.global.oauthScope, "https://management.azure.com/.default")
        XCTAssertEqual(AzureCloudEnvironment.global.defaultCurrency, "USD")

        XCTAssertEqual(AzureCloudEnvironment.china.authorityHost, "https://login.chinacloudapi.cn")
        XCTAssertEqual(AzureCloudEnvironment.china.managementBaseURL, "https://management.chinacloudapi.cn")
        XCTAssertEqual(AzureCloudEnvironment.china.oauthScope, "https://management.chinacloudapi.cn/.default")
        XCTAssertEqual(AzureCloudEnvironment.china.defaultCurrency, "CNY")

        let globalCreds = AzureCredentials(
            environment: .global,
            tenantId: "tenant-global-1",
            clientId: "client-global-1",
            clientSecret: "sec+ret/with=special&chars",
            subscriptionIdsCSV: "sub-1, sub-2, sub-1"
        )
        XCTAssertEqual(globalCreds.subscriptionIds, ["sub-1", "sub-2"])

        let globalTokenReq = try AzureService.makeOAuthTokenRequest(credentials: globalCreds)
        XCTAssertEqual(globalTokenReq.url?.absoluteString, "https://login.microsoftonline.com/tenant-global-1/oauth2/v2.0/token")
        let globalBody = String(decoding: globalTokenReq.httpBody ?? Data(), as: UTF8.self)
        XCTAssertTrue(globalBody.contains("grant_type=client_credentials"))
        XCTAssertTrue(globalBody.contains("client_secret=sec%2Bret%2Fwith%3Dspecial%26chars"))
        XCTAssertTrue(globalBody.contains("scope=https%3A%2F%2Fmanagement.azure.com%2F.default"))

        let chinaCreds = AzureCredentials(
            environment: .china,
            tenantId: "tenant-cn-1",
            clientId: "client-cn-1",
            clientSecret: "cn-secret",
            subscriptionIdsCSV: "sub-cn-1"
        )
        let chinaTokenReq = try AzureService.makeOAuthTokenRequest(credentials: chinaCreds)
        XCTAssertEqual(chinaTokenReq.url?.absoluteString, "https://login.chinacloudapi.cn/tenant-cn-1/oauth2/v2.0/token")
        let chinaBody = String(decoding: chinaTokenReq.httpBody ?? Data(), as: UTF8.self)
        XCTAssertTrue(chinaBody.contains("scope=https%3A%2F%2Fmanagement.chinacloudapi.cn%2F.default"))

        // 3. Cost Management 响应解析（兼容新版 Cost 与旧版/中国版 PreTaxCost）
        let globalCostJSON = Data(#"""
        {
          "properties": {
            "columns": [
              {"name": "Cost", "type": "Number"},
              {"name": "ServiceName", "type": "String"},
              {"name": "Currency", "type": "String"}
            ],
            "rows": [
              [4.25, "Storage", "USD"],
              [18.75, "Virtual Machines", "USD"]
            ]
          }
        }
        """#.utf8)
        let parsedGlobalCost = try AzureService.parseCostManagementResponse(globalCostJSON, fallbackCurrency: "USD")
        XCTAssertEqual(parsedGlobalCost.total, 23.0, accuracy: 0.001)
        XCTAssertEqual(parsedGlobalCost.currency, "USD")
        XCTAssertEqual(parsedGlobalCost.items.first?.serviceName, "Virtual Machines")

        let chinaCostJSON = Data(#"""
        {
          "properties": {
            "columns": [
              {"name": "PreTaxCost", "type": "Number"},
              {"name": "ServiceName", "type": "String"},
              {"name": "Currency", "type": "String"}
            ],
            "rows": [
              [128.50, "Virtual Machines", "CNY"],
              [19.50, "Bandwidth", "CNY"]
            ]
          }
        }
        """#.utf8)
        let parsedChinaCost = try AzureService.parseCostManagementResponse(chinaCostJSON, fallbackCurrency: "CNY")
        XCTAssertEqual(parsedChinaCost.total, 148.0, accuracy: 0.001)
        XCTAssertEqual(parsedChinaCost.currency, "CNY")
        XCTAssertEqual(parsedChinaCost.items.count, 2)

        // 4. ARM VM + NIC + Public IP 关联解析（国际版 Linux + 中国版 Windows 内网回退）
        let globalVMsJSON = Data(#"""
        {
          "value": [
            {
              "id": "/subscriptions/sub-1/resourceGroups/rg/providers/Microsoft.Compute/virtualMachines/az-jp-edge",
              "name": "az-jp-edge",
              "location": "japaneast",
              "properties": {
                "vmId": "vm-global-001",
                "hardwareProfile": {"vmSize": "Standard_B2s"},
                "storageProfile": {
                  "imageReference": {"offer": "ubuntu-24_04-lts", "sku": "server"},
                  "osDisk": {"osType": "Linux", "diskSizeGB": 64}
                },
                "networkProfile": {
                  "networkInterfaces": [
                    {"id": "/subscriptions/sub-1/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-1", "properties": {"primary": true}}
                  ]
                },
                "instanceView": {
                  "statuses": [{"code": "PowerState/running", "displayStatus": "VM running"}]
                }
              }
            }
          ]
        }
        """#.utf8)
        let globalNICsJSON = Data(#"""
        {
          "value": [
            {
              "id": "/subscriptions/sub-1/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-1",
              "properties": {
                "ipConfigurations": [
                  {
                    "properties": {
                      "privateIPAddress": "10.0.0.4",
                      "publicIPAddress": {"id": "/subscriptions/sub-1/resourceGroups/rg/providers/Microsoft.Network/publicIPAddresses/pip-1"}
                    }
                  }
                ]
              }
            }
          ]
        }
        """#.utf8)
        let globalPIPsJSON = Data(#"""
        {
          "value": [
            {
              "id": "/subscriptions/sub-1/resourceGroups/rg/providers/Microsoft.Network/publicIPAddresses/pip-1",
              "properties": {"ipAddress": "20.210.10.20"}
            }
          ]
        }
        """#.utf8)

        let globalNodes = try AzureService.parseVirtualMachinesResponse(
            vmData: globalVMsJSON,
            nicData: globalNICsJSON,
            publicIPData: globalPIPsJSON,
            environment: .global,
            subscriptionId: "sub-1-abcdef"
        )
        XCTAssertEqual(globalNodes.count, 1)
        XCTAssertEqual(globalNodes[0].provider, .azure)
        XCTAssertEqual(globalNodes[0].ipAddress, "20.210.10.20")
        XCTAssertEqual(globalNodes[0].port, 22)
        XCTAssertEqual(globalNodes[0].cpuCores, 2)
        XCTAssertEqual(globalNodes[0].memoryGB, 4.0)
        XCTAssertEqual(globalNodes[0].diskGB, 64)
        XCTAssertEqual(globalNodes[0].currency, .usd)
        XCTAssertEqual(globalNodes[0].regionName, "Azure 日本东部 东京")
        XCTAssertTrue(globalNodes[0].notes.contains("Azure VM #vm-global-001"))

        let chinaVMsJSON = Data(#"""
        {
          "value": [
            {
              "id": "/subscriptions/sub-cn-1/resourceGroups/rg/providers/Microsoft.Compute/virtualMachines/az-sh-win",
              "name": "az-sh-win",
              "location": "chinaeast2",
              "properties": {
                "vmId": "vm-cn-888",
                "hardwareProfile": {"vmSize": "Standard_D4s_v5"},
                "storageProfile": {
                  "osDisk": {"osType": "Windows"}
                },
                "networkProfile": {
                  "networkInterfaces": [
                    {"id": "/subscriptions/sub-cn-1/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-cn-1"}
                  ]
                }
              }
            }
          ]
        }
        """#.utf8)
        let chinaNICsJSON = Data(#"""
        {
          "value": [
            {
              "id": "/subscriptions/sub-cn-1/resourceGroups/rg/providers/Microsoft.Network/networkInterfaces/nic-cn-1",
              "properties": {
                "ipConfigurations": [{"properties": {"privateIPAddress": "10.1.0.8"}}]
              }
            }
          ]
        }
        """#.utf8)
        let emptyPIPsJSON = Data(#"{"value": []}"#.utf8)

        let chinaNodes = try AzureService.parseVirtualMachinesResponse(
            vmData: chinaVMsJSON,
            nicData: chinaNICsJSON,
            publicIPData: emptyPIPsJSON,
            environment: .china,
            subscriptionId: "sub-cn-1"
        )
        XCTAssertEqual(chinaNodes.count, 1)
        XCTAssertEqual(chinaNodes[0].ipAddress, "10.1.0.8")
        XCTAssertEqual(chinaNodes[0].port, 3389)
        XCTAssertEqual(chinaNodes[0].cpuCores, 4)
        XCTAssertEqual(chinaNodes[0].memoryGB, 16.0)
        XCTAssertEqual(chinaNodes[0].diskGB, 127)
        XCTAssertEqual(chinaNodes[0].currency, .cny)
        XCTAssertEqual(chinaNodes[0].regionName, "Azure 中国东部 2 上海")
        XCTAssertTrue(chinaNodes[0].notes.contains("Azure CN VM #vm-cn-888"))

        // 5. 区域坐标与双语转换
        L10n.currentLanguage = .english
        XCTAssertEqual(RegionPreset.localizeRegionName("Azure 中国东部 2 上海"), "Azure China East 2 Shanghai")
        XCTAssertEqual(RegionPreset.azureCoordinate(for: "China North 3", environment: .china).regionName, "Azure China North 3 Hebei")
        XCTAssertEqual(AzureService.estimateSpecs(for: "Standard_E8as_v5").cpu, 8)
        XCTAssertEqual(AzureService.estimateSpecs(for: "Standard_E8as_v5").memoryGB, 64.0)
    }

    @MainActor
    func testAzureGlobalAndChinaCoexistenceInBillingViewModel() async throws {
        final class InMemorySecrets: SecretStoring, @unchecked Sendable {
            private let lock = OSAllocatedUnfairLock(initialState: [String: String]())
            func saveSecret(_ value: String, account: String) throws { lock.withLock { $0[account] = value } }
            func readSecret(account: String) -> String? { lock.withLock { $0[account] } }
            func deleteSecret(account: String) { lock.withLock { _ = $0.removeValue(forKey: account) } }
        }

        struct MockAzureClient: AzureClient {
            func fetchCurrentMonthBilling(credentials: AzureCredentials) async throws -> AzureBillingSummary {
                switch credentials.environment {
                case .global:
                    return AzureBillingSummary(
                        environment: .global,
                        subscriptionCount: credentials.subscriptionIds.count,
                        totalCost: 25.50,
                        currency: "USD",
                        items: [AzureBillingLineItem(id: "VM", serviceName: "Virtual Machines", amount: 25.50, currency: "USD")],
                        fetchedAt: Date()
                    )
                case .china:
                    return AzureBillingSummary(
                        environment: .china,
                        subscriptionCount: credentials.subscriptionIds.count,
                        totalCost: 180.00,
                        currency: "CNY",
                        items: [AzureBillingLineItem(id: "VM", serviceName: "Virtual Machines", amount: 180.00, currency: "CNY")],
                        fetchedAt: Date()
                    )
                }
            }

            func fetchInstances(credentials: AzureCredentials) async throws -> [ServerNode] {
                switch credentials.environment {
                case .global:
                    return [
                        ServerNode(
                            name: "az-us-vm",
                            provider: .azure,
                            regionName: "Azure East US Virginia",
                            latitude: 37.3719,
                            longitude: -79.8164,
                            ipAddress: "20.1.2.3",
                            notes: "Azure VM #global-vm-1 | Region: eastus"
                        )
                    ]
                case .china:
                    return [
                        ServerNode(
                            name: "az-cn-vm",
                            provider: .azure,
                            regionName: "Azure China East 2 Shanghai",
                            latitude: 31.2304,
                            longitude: 121.4737,
                            ipAddress: "139.217.1.2",
                            currency: .cny,
                            notes: "Azure CN VM #china-vm-1 | Region: chinaeast2"
                        )
                    ]
                }
            }
        }

        struct NoopGeoLocator: IPGeoLocating {
            func locate(hostOrIP: String) async throws -> IPGeoLocationResult {
                throw IPGeoLocationError.lookupFailed("noop")
            }
        }

        let suiteName = "com.orbitnode.azure.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let secrets = InMemorySecrets()
        let billingVM = CloudBillingViewModel(
            secretStore: secrets,
            azureClient: MockAzureClient(),
            geoLocator: NoopGeoLocator(),
            userDefaults: defaults
        )

        // 同时独立保存 Azure 国际版 与 中国版 凭据
        try billingVM.saveAzureCredentials(
            environment: .global,
            tenantId: "t-global",
            clientId: "c-global-12345678",
            clientSecret: "s-global",
            subscriptionIdsCSV: "sub-g-1"
        )
        try billingVM.saveAzureCredentials(
            environment: .china,
            tenantId: "t-china",
            clientId: "c-china-87654321",
            clientSecret: "s-china",
            subscriptionIdsCSV: "sub-c-1"
        )
        XCTAssertTrue(billingVM.isAzureGlobalConfigured)
        XCTAssertTrue(billingVM.isAzureChinaConfigured)
        XCTAssertTrue(billingVM.isAzureConfigured)
        XCTAssertTrue(billingVM.hasAnyFreeRefreshBillingProvider)

        // 留空 Secret 更新订阅 ID 应保留原密钥
        try billingVM.saveAzureCredentials(
            environment: .global,
            tenantId: "t-global",
            clientId: "c-global-12345678",
            clientSecret: "",
            subscriptionIdsCSV: "sub-g-1,sub-g-2"
        )
        XCTAssertEqual(billingVM.azureGlobalSubscriptions, "sub-g-1,sub-g-2")

        // 全局免费刷新应同时拉取国际版 (USD) 与中国版 (CNY) 账单并按币种分别汇总
        await billingVM.refreshAllFreeBilling()
        XCTAssertEqual(billingVM.azureGlobalSummary?.totalCost ?? 0, 25.50, accuracy: 0.001)
        XCTAssertEqual(billingVM.azureGlobalSummary?.subscriptionCount, 2)
        XCTAssertEqual(billingVM.azureChinaSummary?.totalCost ?? 0, 180.00, accuracy: 0.001)

        let totals = Dictionary(uniqueKeysWithValues: billingVM.combinedMonthTotalsByCurrency.map { ($0.currency, $0.total) })
        XCTAssertEqual(totals["USD"] ?? 0, 25.50, accuracy: 0.001)
        XCTAssertEqual(totals["CNY"] ?? 0, 180.00, accuracy: 0.001)

        // 一键同步同时汇总国际版与中国版 VM，且实例 ID 标签可精准去重匹配
        let existingGlobal = ServerNode(
            name: "my-custom-name",
            provider: .azure,
            regionName: "East US",
            latitude: 37.37,
            longitude: -79.81,
            ipAddress: "20.1.2.3",
            port: 2222,
            notes: "Azure VM #global-vm-1"
        )
        let preview = await billingVM.fetchInstancesPreview(for: .azure, existingServers: [existingGlobal])
        XCTAssertEqual(preview?.importedNodes.count, 2)
        XCTAssertEqual(preview?.matchedExistingCount, 1)
        XCTAssertEqual(preview?.newlyAddedCount, 1)
        XCTAssertEqual(CloudBillingViewModel.extractCloudInstanceTag(from: "Azure CN VM #china-vm-1 | Region: chinaeast2"), "Azure CN VM #china-vm-1")

        // 单独清空中国版不影响国际版
        billingVM.clearAzureCredentials(environment: .china)
        XCTAssertFalse(billingVM.isAzureChinaConfigured)
        XCTAssertNil(billingVM.azureChinaSummary)
        XCTAssertTrue(billingVM.isAzureGlobalConfigured)
        XCTAssertNotNil(billingVM.azureGlobalSummary)
    }

    @MainActor
    func testSphericalCentroidOverviewCameraAndCameraPersistence() {
        let (storage, tempDir, defaults, suiteName) = makeTempStorage()
        defer {
            try? FileManager.default.removeItem(at: tempDir)
            defaults.removePersistentDomain(forName: suiteName)
        }

        // 1. 跨太平洋（东京 + 俄勒冈）应算出北太平洋球面质心（经度靠近 ±180°，而非算术平均落到欧洲）
        let tokyo = ServerNode(
            name: "Tokyo",
            provider: .vultr,
            regionName: "Tokyo",
            latitude: 35.6762,
            longitude: 139.6503,
            ipAddress: "45.76.1.1"
        )
        let oregon = ServerNode(
            name: "Oregon",
            provider: .gcp,
            regionName: "Oregon",
            latitude: 45.5946,
            longitude: -121.1787,
            ipAddress: "34.82.1.1"
        )
        let transPacificCam = OrbitViewModel.makeOverviewCamera(for: [tokyo, oregon])
        XCTAssertGreaterThan(abs(transPacificCam.centerCoordinate.longitude), 150.0)
        // 竖屏下跨太平洋双机应拉远到能同时完整容纳东西两侧节点（考虑 MapKit 纬度余弦高度上限）
        XCTAssertGreaterThan(transPacificCam.distance, 25_000_000)
        XCTAssertLessThanOrEqual(transPacificCam.distance, OrbitViewModel.fullGlobeDistance)

        // 1a. 同区域相近双机（俄勒冈 + 洛杉矶）保持区域舒适缩放，不盲目拉到最大地球距离
        let la = ServerNode(name: "LA", provider: .vultr, regionName: "LA", latitude: 34.0522, longitude: -118.2437, ipAddress: "45.76.2.2")
        let regionalCam = OrbitViewModel.makeOverviewCamera(for: [oregon, la])
        XCTAssertLessThan(regionalCam.distance, 20_000_000)
        XCTAssertGreaterThanOrEqual(regionalCam.distance, OrbitViewModel.minOverviewDistance)

        // 1b. 环太平洋多节点 + 欧洲节点（美西3台 + 香港 + 悉尼 + 法兰克福）-> 应落到低纬太平洋上空并拉远至完整地球视野（> 35,000 km）
        let sj = ServerNode(name: "SJ", provider: .gcp, regionName: "SJ", latitude: 37.4, longitude: -122.0, ipAddress: "34.1.1.1")
        let hk = ServerNode(name: "HK", provider: .aliyun, regionName: "HK", latitude: 22.3193, longitude: 114.1694, ipAddress: "1.1.1.1")
        let fra = ServerNode(name: "FRA", provider: .aws, regionName: "FRA", latitude: 50.1109, longitude: 8.6821, ipAddress: "1.1.1.2")
        let syd = ServerNode(name: "SYD", provider: .vultr, regionName: "SYD", latitude: -33.8688, longitude: 151.2093, ipAddress: "1.1.1.3")
        let pacificRimCam = OrbitViewModel.makeOverviewCamera(for: [sj, oregon, oregon, hk, fra, syd])
        XCTAssertLessThan(abs(pacificRimCam.centerCoordinate.latitude), 25.0)
        XCTAssertGreaterThan(abs(pacificRimCam.centerCoordinate.longitude), 140.0)
        XCTAssertGreaterThan(pacificRimCam.distance, 35_000_000)

        // 2. 单台节点直接聚焦该节点
        let singleCam = OrbitViewModel.makeOverviewCamera(for: [oregon])
        XCTAssertEqual(singleCam.centerCoordinate.latitude, oregon.latitude, accuracy: 0.001)
        XCTAssertEqual(singleCam.centerCoordinate.longitude, oregon.longitude, accuracy: 0.001)
        XCTAssertEqual(singleCam.distance, 10_000_000, accuracy: 1.0)

        // 3. 空列表回退默认视角
        let emptyCam = OrbitViewModel.makeOverviewCamera(for: [])
        XCTAssertEqual(emptyCam.centerCoordinate.latitude, OrbitViewModel.defaultGlobeCamera.centerCoordinate.latitude, accuracy: 0.001)
        XCTAssertEqual(emptyCam.distance, OrbitViewModel.defaultGlobeCamera.distance, accuracy: 1.0)

        // 4. 退出前记录的地球视角在下次初始化 OrbitViewModel 时准确恢复
        let cameraKey = "test.lastCamera"
        let vm1 = OrbitViewModel(storageService: storage, userDefaults: defaults, cameraStorageKey: cameraKey)
        let customCamera = MapCamera(
            centerCoordinate: CLLocationCoordinate2D(latitude: 45.5946, longitude: -121.1787),
            distance: 11_250_000,
            heading: 18.5,
            pitch: 22.0
        )
        vm1.recordObservedCamera(customCamera)
        vm1.flushObservedCamera()

        let vm2 = OrbitViewModel(storageService: storage, userDefaults: defaults, cameraStorageKey: cameraKey)
        guard let restored = vm2.cameraPosition.camera else {
            XCTFail("Expected restored MapCamera on relaunch")
            return
        }
        XCTAssertEqual(restored.centerCoordinate.latitude, 45.5946, accuracy: 0.0001)
        XCTAssertEqual(restored.centerCoordinate.longitude, -121.1787, accuracy: 0.0001)
        XCTAssertEqual(restored.distance, 11_250_000, accuracy: 1.0)
        XCTAssertEqual(restored.heading, 18.5, accuracy: 0.01)
        XCTAssertEqual(restored.pitch, 22.0, accuracy: 0.01)
    }

    // MARK: - Test ASN.1 Helpers

    private func wrapPKCS1IntoPKCS8(_ pkcs1: Data) -> Data {
        // version = INTEGER 0
        let version: [UInt8] = [0x02, 0x01, 0x00]
        // rsaEncryption OID (1.2.840.113549.1.1.1) + NULL
        let algID: [UInt8] = [
            0x30, 0x0D,
            0x06, 0x09, 0x2A, 0x86, 0x48, 0x86, 0xF7, 0x0D, 0x01, 0x01, 0x01,
            0x05, 0x00
        ]
        var octetString = Data([0x04])
        octetString.append(encodeASN1Length(pkcs1.count))
        octetString.append(pkcs1)

        var inner = Data(version)
        inner.append(Data(algID))
        inner.append(octetString)

        var outer = Data([0x30])
        outer.append(encodeASN1Length(inner.count))
        outer.append(inner)
        return outer
    }

    private func encodeASN1Length(_ length: Int) -> Data {
        if length < 0x80 {
            return Data([UInt8(length)])
        }
        var bytes: [UInt8] = []
        var value = length
        while value > 0 {
            bytes.insert(UInt8(value & 0xFF), at: 0)
            value >>= 8
        }
        return Data([0x80 | UInt8(bytes.count)] + bytes)
    }

    private func base64URLDecode(_ input: String) throws -> Data {
        var base64 = input
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: base64) else {
            throw NSError(domain: "Base64URL", code: 1)
        }
        return data
    }
}
