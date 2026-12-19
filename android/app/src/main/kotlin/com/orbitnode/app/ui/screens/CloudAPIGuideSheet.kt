package com.orbitnode.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.FormatListNumbered
import androidx.compose.material.icons.rounded.Info
import androidx.compose.material.icons.rounded.Key
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.services.GCPBillingService
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.ui.components.ProviderIcon
import com.orbitnode.app.ui.components.ProviderPicker
import com.orbitnode.app.ui.components.ToastBannerHost
import com.orbitnode.app.ui.theme.OrbitHeading
import com.orbitnode.app.ui.theme.OrbitPanel
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.viewmodels.ToastIcon
import com.orbitnode.app.viewmodels.ToastItem
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

private data class GuideSpec(
    val provider: CloudProvider,
    val statusText: String,
    val authSummary: String,
    val endpoints: List<String>,
    val steps: List<String>,
    val notes: String,
    val snippetTitle: String,
    val snippetText: String,
    val copiedToastLabel: String
)

@Composable
fun CloudAPIGuideScreen(
    languageManager: LanguageManager,
    initialProvider: CloudProvider = CloudProvider.AWS,
    onDismiss: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    var selectedProvider by remember {
        mutableStateOf(
            if (initialProvider in CloudProvider.integratedProviders) initialProvider else CloudProvider.AWS
        )
    }
    var toast by remember { mutableStateOf<ToastItem?>(null) }
    var toastJob by remember { mutableStateOf<Job?>(null) }

    fun copySnippet(text: String, label: String) {
        copyTextToClipboard(context, "OrbitNode Snippet", text)
        HapticService.success(view)
        toastJob?.cancel()
        toast = ToastItem(message = label, icon = ToastIcon.COPY, tint = OrbitStyle.accent)
        toastJob = scope.launch {
            delay(2_000)
            toast = null
        }
    }

    val spec = buildGuideSpec(selectedProvider, L10n.isEnglish)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Spacer(Modifier.width(64.dp))
                Text(
                    text = L10n.tr("guide.title"),
                    color = Color.White,
                    fontSize = 17.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f),
                    textAlign = TextAlign.Center
                )
                TextButton(onClick = onDismiss) {
                    Text(L10n.tr("common.done"), color = OrbitStyle.accent, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                }
            }
            HorizontalDivider(color = OrbitStyle.line)

            ProviderPicker(
                selected = selectedProvider,
                onSelect = {
                    HapticService.selection(view)
                    selectedProvider = it
                },
                modifier = Modifier.padding(vertical = 10.dp)
            )

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(18.dp)
            ) {
                // Security notice
                OrbitPanel {
                    OrbitHeading(title = L10n.tr("guide.security_title"), icon = Icons.Rounded.Lock)
                    Spacer(Modifier.height(8.dp))
                    Text(L10n.tr("guide.security_body"), color = OrbitStyle.muted, fontSize = 13.sp, lineHeight = 19.sp)
                }

                // Provider header
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    ProviderIcon(provider = spec.provider, size = 48.dp)
                    Column(verticalArrangement = Arrangement.spacedBy(3.dp)) {
                        Text(spec.provider.displayName, color = Color.White, fontSize = 21.sp, fontWeight = FontWeight.Bold)
                        Text(spec.statusText, color = OrbitStyle.accent, fontSize = 12.sp, fontWeight = FontWeight.Medium)
                    }
                }

                // Auth
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    OrbitHeading(title = L10n.tr("guide.auth_label"), icon = Icons.Rounded.Key)
                    Text(spec.authSummary, color = OrbitStyle.muted, fontSize = 13.sp, lineHeight = 19.sp)
                }

                // Steps
                OrbitPanel {
                    OrbitHeading(title = L10n.tr("guide.steps_label"), icon = Icons.Rounded.FormatListNumbered)
                    Spacer(Modifier.height(14.dp))
                    spec.steps.forEachIndexed { idx, step ->
                        Row(
                            verticalAlignment = Alignment.Top,
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            modifier = Modifier.padding(bottom = 12.dp)
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(24.dp)
                                    .clip(CircleShape)
                                    .background(OrbitStyle.accent.copy(alpha = 0.14f)),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    text = "${idx + 1}",
                                    color = OrbitStyle.accent,
                                    fontSize = 12.sp,
                                    fontWeight = FontWeight.Bold,
                                    fontFamily = FontFamily.Monospace
                                )
                            }
                            SelectionContainer {
                                Text(step, color = Color.White, fontSize = 14.sp, lineHeight = 20.sp)
                            }
                        }
                    }
                    Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Icon(Icons.Rounded.Info, null, tint = OrbitStyle.warning, modifier = Modifier.size(16.dp))
                        Text(spec.notes, color = OrbitStyle.warning, fontSize = 12.sp, lineHeight = 18.sp)
                    }
                }

                // Endpoints
                Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    OrbitHeading(title = L10n.tr("guide.endpoints_label"), icon = Icons.Rounded.Public)
                    SelectionContainer {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            spec.endpoints.forEach { ep ->
                                Text(ep, color = OrbitStyle.muted, fontSize = 12.sp, fontFamily = FontFamily.Monospace)
                            }
                        }
                    }
                }

                // Copyable snippet
                OrbitPanel {
                    Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                        Text(spec.snippetTitle, color = Color.White, fontSize = 14.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                        TextButton(onClick = { copySnippet(spec.snippetText, spec.copiedToastLabel) }) {
                            Icon(Icons.Rounded.ContentCopy, null, tint = OrbitStyle.accent, modifier = Modifier.size(15.dp))
                            Spacer(Modifier.width(4.dp))
                            Text(L10n.tr("common.copy"), color = OrbitStyle.accent, fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                        }
                    }
                    Spacer(Modifier.height(6.dp))
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(OrbitStyle.ink.copy(alpha = 0.65f))
                            .horizontalScroll(rememberScrollState())
                            .padding(12.dp)
                    ) {
                        SelectionContainer {
                            Text(
                                text = spec.snippetText,
                                color = Color.White.copy(alpha = 0.88f),
                                fontSize = 12.sp,
                                fontFamily = FontFamily.Monospace,
                                lineHeight = 18.sp
                            )
                        }
                    }
                }

                Spacer(Modifier.height(24.dp))
            }
        }

        ToastBannerHost(
            item = toast,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 56.dp, start = 18.dp, end = 18.dp)
        )
    }
}

private fun buildGuideSpec(provider: CloudProvider, isEN: Boolean): GuideSpec = when (provider) {
    CloudProvider.GCP -> GuideSpec(
        provider = CloudProvider.GCP,
        statusText = if (isEN) "Native Integration (Compute Engine VM Sync + BigQuery Net Billing)"
        else "已内置原生接入（Compute Engine 一键同步 + BigQuery 实时净账单）",
        authSummary = if (isEN) "Service Account RS256 JWT (native JCA RSA) -> Google OAuth2"
        else "Service Account RS256 JWT（本地原生 RSA 签发）-> Google OAuth2",
        endpoints = listOf(
            "GET https://compute.googleapis.com/compute/v1/projects/{projectId}/aggregated/instances",
            "POST https://bigquery.googleapis.com/bigquery/v2/projects/{projectId}/queries"
        ),
        steps = if (isEN) listOf(
            "In GCP Console go to IAM & Admin -> Service Accounts, create a read-only account, and download a JSON key under Keys -> Add Key.",
            "VM Sync (free, no BigQuery needed): grant Compute Viewer (roles/compute.viewer) and ensure Compute Engine API is enabled.",
            "Live Billing (optional, 1 TB/mo free tier): create a BigQuery dataset, enable Billing -> Billing export -> BigQuery export (Standard usage cost), copy Table ID (project.dataset.gcp_billing_export_v1_XXXXXX), and grant BigQuery Job User + dataset-level BigQuery Data Viewer.",
            "Paste the Service Account JSON into OrbitNode Credentials (separate multiple Project IDs with commas if needed)."
        ) else listOf(
            "进入 GCP 控制台 IAM & Admin -> Service Accounts，创建一个专用只读服务账号，点击 Keys -> Add Key -> JSON 下载密钥文件。",
            "一键同步服务器（免费，无需开通 BigQuery）：在 IAM 中给该服务账号授予「Compute Viewer」（roles/compute.viewer），并确认目标项目已启用 Compute Engine API。",
            "实时账单（可选，免费额度内 0 费用）：在 Billing -> Billing export -> BigQuery export 开启 Standard usage cost 导出，复制表全名（project.dataset.gcp_billing_export_v1_XXXXXX），并追加授予「BigQuery Job User」与数据集级「BigQuery Data Viewer」。",
            "在 OrbitNode「云厂商凭据管理」粘贴 Service Account JSON 即可（若有多个 GCP 项目，可在同步项目 ID 栏用逗号分隔填入）。"
        ),
        notes = if (isEN) "Compute Engine aggregated listing is free and fetches all zones in one request. BigQuery includes 1 TB free queries per month."
        else "Compute Engine 聚合接口免费且一次拉全全球所有可用区实例；BigQuery 每月含 1 TB 免费查询额度，个人账单查询基本为 $0。",
        snippetTitle = if (isEN) "Monthly Net Billing SQL (incl. Free Tier & Credits)" else "标准当月净账单 SQL（含免费额度/赠金抵扣）",
        snippetText = GCPBillingService.buildCurrentMonthSQL("your-project.billing_export.gcp_billing_export_v1_XXXXXX"),
        copiedToastLabel = if (isEN) "Copied GCP BigQuery SQL" else "已复制 GCP BigQuery 账单 SQL"
    )

    CloudProvider.AZURE -> GuideSpec(
        provider = CloudProvider.AZURE,
        statusText = if (isEN) "Native Integration (Global & China 21Vianet · Billing + VM Sync)"
        else "已内置原生接入（国际版 & 中国版世纪互联 · 免费账单 + VM 同步）",
        authSummary = if (isEN) "Microsoft Entra ID Service Principal OAuth2 Client Credentials (Global & AzureChinaCloud)"
        else "Microsoft Entra ID 服务主体 OAuth2（分别支持国际版与世纪互联中国版认证端点）",
        endpoints = listOf(
            "Global Auth: POST https://login.microsoftonline.com/{tenantId}/oauth2/v2.0/token",
            "Global ARM:  https://management.azure.com/subscriptions/{subId}/...",
            "China Auth:  POST https://login.chinacloudapi.cn/{tenantId}/oauth2/v2.0/token",
            "China ARM:   https://management.chinacloudapi.cn/subscriptions/{subId}/..."
        ),
        steps = if (isEN) listOf(
            "Sign in to Azure Portal (Global: portal.azure.com · China 21Vianet: portal.azure.cn) -> Microsoft Entra ID -> App registrations -> New registration.",
            "Record Application (client) ID and Directory (tenant) ID, then create a secret under Certificates & secrets -> Client secrets.",
            "Open your Subscription(s) -> Access control (IAM) -> Add role assignment, and grant this app only: Reader (VM & Public IP sync) + Cost Management Reader (monthly cost).",
            "In OrbitNode Credentials -> Azure, pick Global or China (21Vianet) — both can be saved independently — and enter Tenant ID, Client ID, Client Secret, and Subscription ID(s)."
        ) else listOf(
            "登录 Azure 门户（国际版 portal.azure.com；中国版世纪互联 portal.azure.cn），进入「Microsoft Entra ID -> 应用注册 -> 新注册」创建一个专用只读应用。",
            "记录「应用程序(客户端) ID (Client ID)」与「目录(租户) ID (Tenant ID)」，并在「证书和密码」中生成一个客户端密码（Client Secret）。",
            "进入目标「订阅 -> 访问控制 (IAM) -> 添加角色分配」，仅向该应用授予两个最小只读角色：Reader（读取虚拟机与公网 IP）和 Cost Management Reader（读取当月成本）。",
            "在 OrbitNode「云厂商凭据 -> Azure」中切换「国际版」或「中国版 (世纪互联)」（两套环境可同时独立配置），填入 Tenant ID、Client ID、Secret 与 Subscription ID 即可。"
        ),
        notes = if (isEN) "Cost Management Query & ARM Compute/Network read calls are free. For Azure China via CLI, run `az cloud set --name AzureChinaCloud` first."
        else "Azure Cost Management 查询与 ARM 虚拟机/公网 IP 只读接口均免费。若使用 Azure CLI 操作中国版，请先执行 `az cloud set --name AzureChinaCloud`。",
        snippetTitle = if (isEN) "Least-Privilege Azure CLI Setup (Global / China)" else "最小只读权限 Azure CLI 创建命令（国际版 / 中国版通用）",
        snippetText = if (isEN) """
# Uncomment for Azure China (21Vianet):
# az cloud set --name AzureChinaCloud
SUB_ID="<YOUR_SUBSCRIPTION_ID>"
az ad sp create-for-rbac --name "orbitnode-readonly" \
  --role "Reader" --scopes "/subscriptions/${'$'}SUB_ID"
az role assignment create --assignee "<APP_ID_FROM_ABOVE>" \
  --role "Cost Management Reader" --scope "/subscriptions/${'$'}SUB_ID"
        """.trimIndent() else """
# 接入中国版（世纪互联）请先取消下行注释：
# az cloud set --name AzureChinaCloud
SUB_ID="<你的订阅 ID>"
az ad sp create-for-rbac --name "orbitnode-readonly" \
  --role "Reader" --scopes "/subscriptions/${'$'}SUB_ID"
az role assignment create --assignee "<上方输出的 appId>" \
  --role "Cost Management Reader" --scope "/subscriptions/${'$'}SUB_ID"
        """.trimIndent(),
        copiedToastLabel = if (isEN) "Copied Azure CLI setup commands" else "已复制 Azure 只读服务主体创建命令"
    )

    CloudProvider.DIGITAL_OCEAN -> GuideSpec(
        provider = CloudProvider.DIGITAL_OCEAN,
        statusText = if (isEN) "Native Integration (Live Billing + Droplet Sync)" else "已内置原生接入（实时账单 + Droplet 一键同步）",
        authSummary = if (isEN) "Fine-grained Personal Access Token (Bearer, free)" else "Bearer Token（Fine-grained Personal Access Token，完全免费）",
        endpoints = listOf(
            "GET https://api.digitalocean.com/v2/customers/my/balance",
            "GET https://api.digitalocean.com/v2/customers/my/billing_history",
            "GET https://api.digitalocean.com/v2/droplets?per_page=200"
        ),
        steps = if (isEN) listOf(
            "Sign in to DigitalOcean Console -> API -> Tokens -> Generate New Token.",
            "Choose Custom Scopes and check only: billing:read (billing & balance) and droplet:read (sync Droplets to the globe).",
            "Copy the dop_v1_... token and save it in OrbitNode Cloud Credentials -> DigitalOcean."
        ) else listOf(
            "登录 DigitalOcean 控制台，进入 API -> Tokens -> Generate New Token。",
            "选择 Custom Scopes（细粒度权限），仅勾选：billing:read（账单与余额）和 droplet:read（一键同步主机到地球仪）。",
            "复制 dop_v1_... Token，粘贴到 OrbitNode「云厂商凭据管理 -> DigitalOcean」保存即可。"
        ),
        notes = if (isEN) "Completely free API calls. Never enable write or delete scopes." else "API 完全免费无调用费。请勿勾选 write / delete 写权限，确保纯只读安全。",
        snippetTitle = if (isEN) "Quick Verification Command (curl)" else "终端验证命令（curl）",
        snippetText = "curl -s -H \"Authorization: Bearer \$DO_TOKEN\" https://api.digitalocean.com/v2/customers/my/balance",
        copiedToastLabel = if (isEN) "Copied DigitalOcean curl command" else "已复制 DigitalOcean 验证命令"
    )

    CloudProvider.VULTR -> GuideSpec(
        provider = CloudProvider.VULTR,
        statusText = if (isEN) "Native Integration (Pending Charges + Instance & Plan Sync)" else "已内置原生接入（待出账账单 + 实例与套餐月费同步）",
        authSummary = if (isEN) "Account API Key (Bearer Token, free)" else "Bearer Token（Account API Key，完全免费）",
        endpoints = listOf(
            "GET https://api.vultr.com/v2/account",
            "GET https://api.vultr.com/v2/billing/history",
            "GET https://api.vultr.com/v2/instances?per_page=500"
        ),
        steps = if (isEN) listOf(
            "Open Vultr Console -> Account -> API -> Enable API and copy your API Key.",
            "Configure Access Control (IP allowlist) on the same page so your current network IP is permitted.",
            "Paste the key in OrbitNode Cloud Credentials -> Vultr to view bills and sync instances with plan pricing."
        ) else listOf(
            "登录 Vultr 控制台，进入 Account -> API，点击 Enable API 并复制 API Key。",
            "在同页 Access Control 中配置允许访问的 IP 网段（手机直连时若遇到 403，请检查当前出口 IP 是否在白名单内）。",
            "回到 OrbitNode「云厂商凭据管理 -> Vultr」粘贴并保存，即可同时查看账单与一键同步所有实例及套餐月费。"
        ),
        notes = if (isEN) "Vultr keys are account-wide; keep a strict IP allowlist and store the key only in device Keystore."
        else "Vultr API Key 目前为账号级权限，请注意开启合理的 IP 白名单策略并仅在本机 Keystore 加密保存。",
        snippetTitle = if (isEN) "Quick Verification Command (curl)" else "终端验证命令（curl）",
        snippetText = "curl -s -H \"Authorization: Bearer \$VULTR_API_KEY\" https://api.vultr.com/v2/account",
        copiedToastLabel = if (isEN) "Copied Vultr curl command" else "已复制 Vultr 验证命令"
    )

    CloudProvider.AWS -> GuideSpec(
        provider = CloudProvider.AWS,
        statusText = if (isEN) "Native Integration (SigV4 · EC2/Lightsail Sync + Cost Explorer)" else "已内置原生接入（SigV4 签名 · EC2/Lightsail 同步 + Cost Explorer）",
        authSummary = if (isEN) "IAM AccessKey + Native HMAC-SHA256 AWS Signature Version 4" else "IAM AccessKey + 原生 HMAC-SHA256 AWS Signature Version 4",
        endpoints = listOf(
            "POST https://ec2.{region}.amazonaws.com/ (DescribeInstances · Free)",
            "POST https://lightsail.{region}.amazonaws.com/ (GetInstances · Free)",
            "POST https://ce.us-east-1.amazonaws.com/ (GetCostAndUsage · ~$0.01/call)"
        ),
        steps = if (isEN) listOf(
            "Create a dedicated read-only IAM user and attach the minimal inline JSON policy below.",
            "Generate an Access Key for that user and copy the Access Key ID and Secret Access Key.",
            "Save them in OrbitNode Cloud Credentials -> AWS along with your region list (e.g. us-east-1,ap-northeast-1) for free EC2 & Lightsail sync.",
            "Ensure Cost Explorer is enabled in AWS Billing, then tap the manual query button on the AWS card whenever you want a live cost check."
        ) else listOf(
            "在 AWS IAM 控制台创建独立只读用户，为其附加最小内联 JSON 策略（可点击下方按钮复制）。",
            "为该用户创建 Access Key（选择 Third-party service / Application），复制 Access Key ID 与 Secret Access Key。",
            "在 OrbitNode「云厂商凭据管理 -> AWS」填入密钥与你常用的区域列表（如 us-east-1,ap-northeast-1），保存即可免费一键同步 EC2 与 Lightsail。",
            "如需拉取账单，请确保已在 AWS Billing 控制台启用 Cost Explorer，在账单看板手动点击 AWS 查询按钮。"
        ),
        notes = if (isEN) "To avoid unexpected charges (~$0.01/call), global Refresh skips AWS Cost Explorer; it only runs when you tap the manual AWS button."
        else "为避免额外费用，OrbitNode 全局「刷新账单」不会自动调用收费的 Cost Explorer（约 $0.01/次），仅在你手动点击 AWS 卡片查询按钮时触发。",
        snippetTitle = if (isEN) "Minimal Read-Only IAM Policy JSON" else "AWS IAM 最小只读策略 JSON",
        snippetText = """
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
        """.trimIndent(),
        copiedToastLabel = if (isEN) "Copied minimal AWS IAM policy" else "已复制 AWS 最小只读 IAM 策略"
    )

    CloudProvider.ALIYUN, CloudProvider.OTHER -> GuideSpec(
        provider = CloudProvider.ALIYUN,
        statusText = if (isEN) "Native Integration (ACS3 · BSS Billing + ECS/SWAS Sync)" else "已内置原生接入（ACS3 签名 · BSS 免费账单 + ECS/轻量同步）",
        authSummary = if (isEN) "Read-only RAM AccessKey + Native HMAC-SHA256 ACS3-HMAC-SHA256" else "RAM 只读子账号 AccessKey + 原生 HMAC-SHA256 ACS3-HMAC-SHA256",
        endpoints = listOf(
            "GET https://business.aliyuncs.com (QueryAccountBalance / QueryBillOverview)",
            "GET https://ecs.{region}.aliyuncs.com (DescribeInstances · incl. expiry)",
            "GET https://swas.{region}.aliyuncs.com (ListInstances · Lightweight Server)"
        ),
        steps = if (isEN) listOf(
            "In Alibaba Cloud RAM Console -> Identities -> Users, create a read-only RAM user with OpenAPI AccessKey enabled.",
            "Attach read-only policies: AliyunBSSReadOnlyAccess (billing), AliyunECSReadOnlyAccess (ECS), and AliyunSWASReadOnlyAccess (SWAS).",
            "Save the AccessKey ID, Secret, and region IDs (e.g. cn-hongkong,ap-southeast-1) in OrbitNode Cloud Credentials.",
            "Synced instances automatically populate expiry dates to power the 7-day renewal alert."
        ) else listOf(
            "登录阿里云控制台，进入 RAM 访问控制 -> 身份管理 -> 用户 -> 创建用户，勾选「使用永久 AccessKey 访问」。",
            "为该子账号添加只读权限策略：AliyunBSSReadOnlyAccess（查账单余额）、AliyunECSReadOnlyAccess（同步 ECS）、AliyunSWASReadOnlyAccess（同步轻量应用服务器）。",
            "复制 AccessKey ID 与 Secret，粘贴到 OrbitNode「云厂商凭据管理 -> 阿里云」并配置你使用的地域代码（如 cn-hongkong,ap-southeast-1,cn-hangzhou）。",
            "同步后不仅自动填充规格与公网 IP，还会自动带出实例到期时间，配合 ≤ 7 天续费提醒使用。"
        ),
        notes = if (isEN) "All endpoints are free to query. Never use root account AccessKeys." else "全部接口免费调用。切勿使用主账号 AccessKey，仅授予上述 ReadOnly 策略即可。",
        snippetTitle = if (isEN) "Common Alibaba Cloud Region IDs" else "推荐的阿里云常用地域代码",
        snippetText = "cn-hongkong,ap-southeast-1,cn-hangzhou,cn-shanghai,cn-beijing,cn-shenzhen,us-west-1",
        copiedToastLabel = if (isEN) "Copied Alibaba Cloud region IDs" else "已复制阿里云地域代码列表"
    )
}
