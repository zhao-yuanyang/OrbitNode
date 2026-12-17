import SwiftUI
import UIKit

struct CloudAPIGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var selectedProvider: CloudProvider
    @State private var copiedToast: ToastItem?
    @State private var toastTask: Task<Void, Never>?

    init(initialProvider: CloudProvider = .aws) {
        let supported = CloudProvider.integratedProviders
        let resolved = supported.contains(initialProvider) ? initialProvider : .aws
        _selectedProvider = State(initialValue: resolved)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ProviderPicker(selection: $selectedProvider)
                        .padding(.vertical, 10)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            VStack(alignment: .leading, spacing: 8) {
                                OrbitHeading(title: L10n.tr("guide.security_title"), icon: "lock.shield")
                                Text(L10n.tr("guide.security_body"))
                                    .font(.subheadline)
                                    .foregroundStyle(OrbitStyle.muted)
                                    .lineSpacing(3)
                            }
                            .orbitPanel()
                            guideContent(for: selectedProvider)
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                    }
                    .id(selectedProvider)
                }
                .background(OrbitStyle.ink.ignoresSafeArea())

                if let copiedToast {
                    ToastBannerView(item: copiedToast)
                        .padding(.top, 10)
                        .padding(.horizontal, 18)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(10)
                }
            }
            .navigationTitle(L10n.tr("guide.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done")) { dismiss() }
                }
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func guideContent(for provider: CloudProvider) -> some View {
        let isEN = L10n.isEnglish
        switch provider {
        case .gcp:
            GuideProviderCard(
                provider: .gcp,
                statusText: isEN
                    ? "Native Integration (Compute Engine VM Sync + BigQuery Net Billing)"
                    : "已内置原生接入（Compute Engine 一键同步 + BigQuery 实时净账单）",
                statusTint: Color.accentColor,
                authSummary: isEN
                    ? "Service Account RS256 JWT (local Security.framework) -> Google OAuth2"
                    : "Service Account RS256 JWT（本地 Security.framework 签发）-> Google OAuth2",
                endpoints: [
                    "GET https://compute.googleapis.com/compute/v1/projects/{projectId}/aggregated/instances",
                    "POST https://bigquery.googleapis.com/bigquery/v2/projects/{projectId}/queries"
                ],
                steps: isEN ? [
                    "In GCP Console go to IAM & Admin -> Service Accounts, create a read-only account, and download a JSON key under Keys -> Add Key.",
                    "VM Sync (free, no BigQuery needed): grant Compute Viewer (roles/compute.viewer) and ensure Compute Engine API is enabled.",
                    "Live Billing (optional, 1 TB/mo free tier): create a BigQuery dataset, enable Billing -> Billing export -> BigQuery export (Standard usage cost), copy Table ID (project.dataset.gcp_billing_export_v1_XXXXXX), and grant BigQuery Job User + dataset-level BigQuery Data Viewer.",
                    "Paste the Service Account JSON into OrbitNode Credentials (separate multiple Project IDs with commas if needed)."
                ] : [
                    "进入 GCP 控制台 IAM & Admin -> Service Accounts，创建一个专用只读服务账号，点击 Keys -> Add Key -> JSON 下载密钥文件。",
                    "一键同步服务器（免费，无需开通 BigQuery）：在 IAM 中给该服务账号授予「Compute Viewer」（roles/compute.viewer），并确认目标项目已启用 Compute Engine API。",
                    "实时账单（可选，免费额度内 0 费用）：在 Billing -> Billing export -> BigQuery export 开启 Standard usage cost 导出，复制表全名（project.dataset.gcp_billing_export_v1_XXXXXX），并追加授予「BigQuery Job User」与数据集级「BigQuery Data Viewer」。",
                    "在 OrbitNode「云厂商凭据管理」粘贴 Service Account JSON 即可（若有多个 GCP 项目，可在同步项目 ID 栏用逗号分隔填入）。"
                ],
                notes: isEN
                    ? "Compute Engine aggregated listing is free and fetches all zones in one request. BigQuery includes 1 TB free queries per month."
                    : "Compute Engine 聚合接口免费且一次拉全全球所有可用区实例；BigQuery 每月含 1 TB 免费查询额度，个人账单查询基本为 $0。",
                snippetTitle: isEN ? "Monthly Net Billing SQL (incl. Free Tier & Credits)" : "标准当月净账单 SQL（含免费额度/赠金抵扣）",
                snippetText: GCPBillingService.buildCurrentMonthSQL(tableFQN: "your-project.billing_export.gcp_billing_export_v1_XXXXXX"),
                onCopySnippet: { copySnippet($0, label: isEN ? "Copied GCP BigQuery SQL" : "已复制 GCP BigQuery 账单 SQL") }
            )

        case .azure:
            GuideProviderCard(
                provider: .azure,
                statusText: isEN
                    ? "Native Integration (Global & China 21Vianet · Billing + VM Sync)"
                    : "已内置原生接入（国际版 & 中国版世纪互联 · 免费账单 + VM 同步）",
                statusTint: Color.accentColor,
                authSummary: isEN
                    ? "Microsoft Entra ID Service Principal OAuth2 Client Credentials (Global & AzureChinaCloud)"
                    : "Microsoft Entra ID 服务主体 OAuth2（分别支持国际版与世纪互联中国版认证端点）",
                endpoints: [
                    "Global Auth: POST https://login.microsoftonline.com/{tenantId}/oauth2/v2.0/token",
                    "Global ARM:  https://management.azure.com/subscriptions/{subId}/...",
                    "China Auth:  POST https://login.chinacloudapi.cn/{tenantId}/oauth2/v2.0/token",
                    "China ARM:   https://management.chinacloudapi.cn/subscriptions/{subId}/..."
                ],
                steps: isEN ? [
                    "Sign in to Azure Portal (Global: portal.azure.com · China 21Vianet: portal.azure.cn) -> Microsoft Entra ID -> App registrations -> New registration.",
                    "Record Application (client) ID and Directory (tenant) ID, then create a secret under Certificates & secrets -> Client secrets.",
                    "Open your Subscription(s) -> Access control (IAM) -> Add role assignment, and grant this app only: Reader (VM & Public IP sync) + Cost Management Reader (monthly cost).",
                    "In OrbitNode Credentials -> Azure, pick Global or China (21Vianet) — both can be saved independently — and enter Tenant ID, Client ID, Client Secret, and Subscription ID(s)."
                ] : [
                    "登录 Azure 门户（国际版 portal.azure.com；中国版世纪互联 portal.azure.cn），进入「Microsoft Entra ID -> 应用注册 -> 新注册」创建一个专用只读应用。",
                    "记录「应用程序(客户端) ID (Client ID)」与「目录(租户) ID (Tenant ID)」，并在「证书和密码」中生成一个客户端密码（Client Secret）。",
                    "进入目标「订阅 -> 访问控制 (IAM) -> 添加角色分配」，仅向该应用授予两个最小只读角色：Reader（读取虚拟机与公网 IP）和 Cost Management Reader（读取当月成本）。",
                    "在 OrbitNode「云厂商凭据 -> Azure」中切换「国际版」或「中国版 (世纪互联)」（两套环境可同时独立配置），填入 Tenant ID、Client ID、Secret 与 Subscription ID 即可。"
                ],
                notes: isEN
                    ? "Cost Management Query & ARM Compute/Network read calls are free. For Azure China via CLI, run `az cloud set --name AzureChinaCloud` first."
                    : "Azure Cost Management 查询与 ARM 虚拟机/公网 IP 只读接口均免费。若使用 Azure CLI 操作中国版，请先执行 `az cloud set --name AzureChinaCloud`。",
                snippetTitle: isEN ? "Least-Privilege Azure CLI Setup (Global / China)" : "最小只读权限 Azure CLI 创建命令（国际版 / 中国版通用）",
                snippetText: isEN ? """
                # Uncomment for Azure China (21Vianet):
                # az cloud set --name AzureChinaCloud
                SUB_ID="<YOUR_SUBSCRIPTION_ID>"
                az ad sp create-for-rbac --name "orbitnode-readonly" \\
                  --role "Reader" --scopes "/subscriptions/$SUB_ID"
                az role assignment create --assignee "<APP_ID_FROM_ABOVE>" \\
                  --role "Cost Management Reader" --scope "/subscriptions/$SUB_ID"
                """ : """
                # 接入中国版（世纪互联）请先取消下行注释：
                # az cloud set --name AzureChinaCloud
                SUB_ID="<你的订阅 ID>"
                az ad sp create-for-rbac --name "orbitnode-readonly" \\
                  --role "Reader" --scopes "/subscriptions/$SUB_ID"
                az role assignment create --assignee "<上方输出的 appId>" \\
                  --role "Cost Management Reader" --scope "/subscriptions/$SUB_ID"
                """,
                onCopySnippet: { copySnippet($0, label: isEN ? "Copied Azure CLI setup commands" : "已复制 Azure 只读服务主体创建命令") }
            )

        case .digitalOcean:
            GuideProviderCard(
                provider: .digitalOcean,
                statusText: isEN
                    ? "Native Integration (Live Billing + Droplet Sync)"
                    : "已内置原生接入（实时账单 + Droplet 一键同步）",
                statusTint: Color.accentColor,
                authSummary: isEN
                    ? "Fine-grained Personal Access Token (Bearer, free)"
                    : "Bearer Token（Fine-grained Personal Access Token，完全免费）",
                endpoints: [
                    "GET https://api.digitalocean.com/v2/customers/my/balance",
                    "GET https://api.digitalocean.com/v2/customers/my/billing_history",
                    "GET https://api.digitalocean.com/v2/droplets?per_page=200"
                ],
                steps: isEN ? [
                    "Sign in to DigitalOcean Console -> API -> Tokens -> Generate New Token.",
                    "Choose Custom Scopes and check only: billing:read (billing & balance) and droplet:read (sync Droplets to the globe).",
                    "Copy the dop_v1_... token and save it in OrbitNode Cloud Credentials -> DigitalOcean."
                ] : [
                    "登录 DigitalOcean 控制台，进入 API -> Tokens -> Generate New Token。",
                    "选择 Custom Scopes（细粒度权限），仅勾选：billing:read（账单与余额）和 droplet:read（一键同步主机到地球仪）。",
                    "复制 dop_v1_... Token，粘贴到 OrbitNode「云厂商凭据管理 -> DigitalOcean」保存即可。"
                ],
                notes: isEN
                    ? "Completely free API calls. Never enable write or delete scopes."
                    : "API 完全免费无调用费。请勿勾选 write / delete 写权限，确保纯只读安全。",
                snippetTitle: isEN ? "Quick Verification Command (curl)" : "终端验证命令（curl）",
                snippetText: "curl -s -H \"Authorization: Bearer $DO_TOKEN\" https://api.digitalocean.com/v2/customers/my/balance",
                onCopySnippet: { copySnippet($0, label: isEN ? "Copied DigitalOcean curl command" : "已复制 DigitalOcean 验证命令") }
            )

        case .vultr:
            GuideProviderCard(
                provider: .vultr,
                statusText: isEN
                    ? "Native Integration (Pending Charges + Instance & Plan Sync)"
                    : "已内置原生接入（待出账账单 + 实例与套餐月费同步）",
                statusTint: Color.accentColor,
                authSummary: isEN
                    ? "Account API Key (Bearer Token, free)"
                    : "Bearer Token（Account API Key，完全免费）",
                endpoints: [
                    "GET https://api.vultr.com/v2/account",
                    "GET https://api.vultr.com/v2/billing/history",
                    "GET https://api.vultr.com/v2/instances?per_page=500"
                ],
                steps: isEN ? [
                    "Open Vultr Console -> Account -> API -> Enable API and copy your API Key.",
                    "Configure Access Control (IP allowlist) on the same page so your current network IP is permitted.",
                    "Paste the key in OrbitNode Cloud Credentials -> Vultr to view bills and sync instances with plan pricing."
                ] : [
                    "登录 Vultr 控制台，进入 Account -> API，点击 Enable API 并复制 API Key。",
                    "在同页 Access Control 中配置允许访问的 IP 网段（手机直连时若遇到 403，请检查当前出口 IP 是否在白名单内）。",
                    "回到 OrbitNode「云厂商凭据管理 -> Vultr」粘贴并保存，即可同时查看账单与一键同步所有实例及套餐月费。"
                ],
                notes: isEN
                    ? "Vultr keys are account-wide; keep a strict IP allowlist and store the key only in device Keychain."
                    : "Vultr API Key 目前为账号级权限，请注意开启合理的 IP 白名单策略并仅在本机 Keychain 保存。",
                snippetTitle: isEN ? "Quick Verification Command (curl)" : "终端验证命令（curl）",
                snippetText: "curl -s -H \"Authorization: Bearer $VULTR_API_KEY\" https://api.vultr.com/v2/account",
                onCopySnippet: { copySnippet($0, label: isEN ? "Copied Vultr curl command" : "已复制 Vultr 验证命令") }
            )

        case .aws:
            GuideProviderCard(
                provider: .aws,
                statusText: isEN
                    ? "Native Integration (SigV4 · EC2/Lightsail Sync + Cost Explorer)"
                    : "已内置原生接入（SigV4 签名 · EC2/Lightsail 同步 + Cost Explorer）",
                statusTint: Color.accentColor,
                authSummary: isEN
                    ? "IAM AccessKey + Native CryptoKit AWS Signature Version 4"
                    : "IAM AccessKey + 原生 CryptoKit AWS Signature Version 4",
                endpoints: [
                    "POST https://ec2.{region}.amazonaws.com/ (DescribeInstances · Free)",
                    "POST https://lightsail.{region}.amazonaws.com/ (GetInstances · Free)",
                    "POST https://ce.us-east-1.amazonaws.com/ (GetCostAndUsage · ~$0.01/call)"
                ],
                steps: isEN ? [
                    "Create a dedicated read-only IAM user and attach the minimal inline JSON policy below.",
                    "Generate an Access Key for that user and copy the Access Key ID and Secret Access Key.",
                    "Save them in OrbitNode Cloud Credentials -> AWS along with your region list (e.g. us-east-1,ap-northeast-1) for free EC2 & Lightsail sync.",
                    "Ensure Cost Explorer is enabled in AWS Billing, then tap the manual query button on the AWS card whenever you want a live cost check."
                ] : [
                    "在 AWS IAM 控制台创建独立只读用户，为其附加最小内联 JSON 策略（可点击下方按钮复制）。",
                    "为该用户创建 Access Key（选择 Third-party service / Application），复制 Access Key ID 与 Secret Access Key。",
                    "在 OrbitNode「云厂商凭据管理 -> AWS」填入密钥与你常用的区域列表（如 us-east-1,ap-northeast-1），保存即可免费一键同步 EC2 与 Lightsail。",
                    "如需拉取账单，请确保已在 AWS Billing 控制台启用 Cost Explorer，在账单看板手动点击 AWS 查询按钮。"
                ],
                notes: isEN
                    ? "To avoid unexpected charges (~$0.01/call), global Refresh skips AWS Cost Explorer; it only runs when you tap the manual AWS button."
                    : "为避免额外费用，OrbitNode 全局「刷新账单」不会自动调用收费的 Cost Explorer（约 $0.01/次），仅在你手动点击 AWS 卡片查询按钮时触发。",
                snippetTitle: isEN ? "Minimal Read-Only IAM Policy JSON" : "AWS IAM 最小只读策略 JSON",
                snippetText: """
                {
                  "Version": "2012-10-17",
                  "Statement": [
                    {
                      "Effect": "Allow",
                      "Action": [
                        "ce:GetCostAndUsage",
                        "ec2:DescribeInstances",
                        "lightsail:GetInstances"
                      ],
                      "Resource": "*"
                    }
                  ]
                }
                """,
                onCopySnippet: { copySnippet($0, label: isEN ? "Copied minimal AWS IAM policy" : "已复制 AWS 最小只读 IAM 策略") }
            )

        case .aliyun, .other:
            GuideProviderCard(
                provider: .aliyun,
                statusText: isEN
                    ? "Native Integration (ACS3 · BSS Billing + ECS/SWAS Sync)"
                    : "已内置原生接入（ACS3 签名 · BSS 免费账单 + ECS/轻量同步）",
                statusTint: Color.accentColor,
                authSummary: isEN
                    ? "Read-only RAM AccessKey + Native CryptoKit ACS3-HMAC-SHA256"
                    : "RAM 只读子账号 AccessKey + 原生 CryptoKit ACS3-HMAC-SHA256",
                endpoints: [
                    "GET https://business.aliyuncs.com (QueryAccountBalance / QueryBillOverview)",
                    "GET https://ecs.{region}.aliyuncs.com (DescribeInstances · incl. expiry)",
                    "GET https://swas.{region}.aliyuncs.com (ListInstances · Lightweight Server)"
                ],
                steps: isEN ? [
                    "In Alibaba Cloud RAM Console -> Identities -> Users, create a read-only RAM user with OpenAPI AccessKey enabled.",
                    "Attach read-only policies: AliyunBSSReadOnlyAccess (billing), AliyunECSReadOnlyAccess (ECS), and AliyunSWASReadOnlyAccess (SWAS).",
                    "Save the AccessKey ID, Secret, and region IDs (e.g. cn-hongkong,ap-southeast-1) in OrbitNode Cloud Credentials.",
                    "Synced instances automatically populate expiry dates to power the 7-day renewal alert."
                ] : [
                    "登录阿里云控制台，进入 RAM 访问控制 -> 身份管理 -> 用户 -> 创建用户，勾选「使用永久 AccessKey 访问」。",
                    "为该子账号添加只读权限策略：AliyunBSSReadOnlyAccess（查账单余额）、AliyunECSReadOnlyAccess（同步 ECS）、AliyunSWASReadOnlyAccess（同步轻量应用服务器）。",
                    "复制 AccessKey ID 与 Secret，粘贴到 OrbitNode「云厂商凭据管理 -> 阿里云」并配置你使用的地域代码（如 cn-hongkong,ap-southeast-1,cn-hangzhou）。",
                    "同步后不仅自动填充规格与公网 IP，还会自动带出实例到期时间，配合 ≤ 7 天续费提醒使用。"
                ],
                notes: isEN
                    ? "All endpoints are free to query. Never use root account AccessKeys."
                    : "全部接口免费调用。切勿使用主账号 AccessKey，仅授予上述 ReadOnly 策略即可。",
                snippetTitle: isEN ? "Common Alibaba Cloud Region IDs" : "推荐的阿里云常用地域代码",
                snippetText: "cn-hongkong,ap-southeast-1,cn-hangzhou,cn-shanghai,cn-beijing,cn-shenzhen,us-west-1",
                onCopySnippet: { copySnippet($0, label: isEN ? "Copied Alibaba Cloud region IDs" : "已复制阿里云地域代码列表") }
            )
        }
    }

    private func copySnippet(_ text: String, label: String) {
        UIPasteboard.general.string = text
        HapticService.notification(.success)
        toastTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            copiedToast = ToastItem(message: label, icon: "doc.on.doc.fill", tint: Color.accentColor)
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.0))
            if Task.isCancelled { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.25)) {
                    copiedToast = nil
                }
            }
        }
    }
}

private struct GuideProviderCard: View {
    let provider: CloudProvider
    let statusText: String
    let statusTint: Color
    let authSummary: String
    let endpoints: [String]
    let steps: [String]
    let notes: String
    let snippetTitle: String
    let snippetText: String
    let onCopySnippet: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                ProviderIcon(provider: provider, size: 48)
                VStack(alignment: .leading, spacing: 4) {
                    Text(provider.displayName)
                        .font(.title2.bold())
                    Text(statusText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(statusTint)
                }
            }
            VStack(alignment: .leading, spacing: 8) {
                OrbitHeading(title: L10n.tr("guide.auth_label"), icon: "key")
                Text(authSummary).font(.subheadline).foregroundStyle(OrbitStyle.muted)
            }
            VStack(alignment: .leading, spacing: 14) {
                OrbitHeading(title: L10n.tr("guide.steps_label"), icon: "list.number")
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text(index + 1, format: .number)
                            .font(.caption.monospacedDigit().bold())
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24, height: 24)
                            .background(Color.accentColor.opacity(0.12), in: Circle())
                        Text(step)
                            .font(.subheadline)
                            .lineSpacing(4)
                            .textSelection(.enabled)
                    }
                }
                Label(notes, systemImage: "info.circle")
                    .font(.footnote)
                    .lineSpacing(3)
                    .foregroundStyle(OrbitStyle.warning)
            }
            .orbitPanel()
            VStack(alignment: .leading, spacing: 10) {
                OrbitHeading(title: L10n.tr("guide.endpoints_label"), icon: "network")
                ForEach(endpoints, id: \.self) { endpoint in
                    Text(endpoint)
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(OrbitStyle.muted)
                        .textSelection(.enabled)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(snippetTitle)
                        .font(.subheadline.bold())
                    Spacer()
                    Button {
                        onCopySnippet(snippetText)
                    } label: {
                        Label(L10n.tr("common.copy"), systemImage: "doc.on.doc")
                            .font(.footnote.weight(.semibold))
                            .frame(minHeight: 44)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                ScrollView(.horizontal) {
                    Text(snippetText)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                        .padding(.bottom, 6)
                }
            }
            .orbitPanel()
        }
        .padding(.bottom, 18)
    }
}
