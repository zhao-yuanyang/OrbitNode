import SwiftUI
import UIKit

struct CloudAPIGuideSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var selectedProvider: CloudProvider
    @State private var copiedToast: ToastItem?
    @State private var toastTask: Task<Void, Never>?

    init(initialProvider: CloudProvider = .gcp) {
        let supported: [CloudProvider] = [.gcp, .digitalOcean, .vultr, .aws, .aliyun]
        let resolved = supported.contains(initialProvider) ? initialProvider : .gcp
        _selectedProvider = State(initialValue: resolved)
    }

    private var supportedProviders: [CloudProvider] {
        [.gcp, .digitalOcean, .vultr, .aws, .aliyun]
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color(red: 0.13, green: 0.80, blue: 0.45))

                            VStack(alignment: .leading, spacing: 4) {
                                Text(L10n.tr("guide.security_title"))
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundStyle(.white)
                                Text(L10n.tr("guide.security_body"))
                                    .font(.system(size: 12))
                                    .foregroundStyle(.white.opacity(0.72))
                                    .lineSpacing(3)
                            }
                        }
                        .padding(13)
                        .background(Color(red: 0.13, green: 0.80, blue: 0.45).opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(Color(red: 0.13, green: 0.80, blue: 0.45).opacity(0.35), lineWidth: 0.85)
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(supportedProviders) { provider in
                                    Button {
                                        HapticService.selection()
                                        withAnimation(.easeInOut(duration: 0.2)) {
                                            selectedProvider = provider
                                        }
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: provider.symbolName)
                                                .font(.system(size: 11, weight: .semibold))
                                            Text(provider.displayName)
                                                .font(.system(size: 13, weight: .semibold))
                                        }
                                        .foregroundStyle(selectedProvider == provider ? Color(red: 0.04, green: 0.07, blue: 0.12) : .white.opacity(0.85))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(
                                            Capsule()
                                                .fill(selectedProvider == provider ? provider.tintColor : Color.white.opacity(0.08))
                                        )
                                        .overlay(
                                            Capsule()
                                                .strokeBorder(selectedProvider == provider ? provider.tintColor : Color.white.opacity(0.14), lineWidth: 0.8)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        guideContent(for: selectedProvider)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 32)
                }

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
                statusTint: Color(red: 0.13, green: 0.80, blue: 0.45),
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

        case .digitalOcean:
            GuideProviderCard(
                provider: .digitalOcean,
                statusText: isEN
                    ? "Native Integration (Live Billing + Droplet Sync)"
                    : "已内置原生接入（实时账单 + Droplet 一键同步）",
                statusTint: Color(red: 0.13, green: 0.80, blue: 0.45),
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
                statusTint: Color(red: 0.13, green: 0.80, blue: 0.45),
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
                statusTint: Color(red: 0.13, green: 0.80, blue: 0.45),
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
                statusTint: Color(red: 0.13, green: 0.80, blue: 0.45),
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
            copiedToast = ToastItem(message: label, icon: "doc.on.doc.fill", tint: Color(red: 0.22, green: 0.74, blue: 0.97))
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
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                ProviderBadgeView(provider: provider)
                Spacer()
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(statusTint)
                    .frame(width: 7, height: 7)
                Text(statusText)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(statusTint)
            }

            Divider().overlay(Color.white.opacity(0.10))

            VStack(alignment: .leading, spacing: 4) {
                Text(L10n.tr("guide.auth_label"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                Text(authSummary)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("guide.endpoints_label"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))
                ForEach(endpoints, id: \.self) { endpoint in
                    Text(endpoint)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                        .textSelection(.enabled)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.black.opacity(0.32), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tr("guide.steps_label"))
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.white.opacity(0.55))

                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(provider.tintColor)
                            .frame(width: 20, height: 20)
                            .background(provider.tintColor.opacity(0.18), in: Circle())

                        Text(step)
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.88))
                            .lineSpacing(3)
                    }
                }
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(red: 0.98, green: 0.65, blue: 0.14))
                Text(notes)
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineSpacing(3)
            }
            .padding(10)
            .background(Color(red: 0.98, green: 0.65, blue: 0.14).opacity(0.10), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(snippetTitle)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Button {
                        onCopySnippet(snippetText)
                    } label: {
                        Label(L10n.tr("common.copy"), systemImage: "doc.on.doc")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                    }
                    .buttonStyle(.plain)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    Text(snippetText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.85))
                        .textSelection(.enabled)
                        .padding(10)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.black.opacity(0.42), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
        }
        .padding(15)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.9)
        )
    }
}
