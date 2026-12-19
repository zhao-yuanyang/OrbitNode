package com.orbitnode.app.ui.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.MenuBook
import androidx.compose.material.icons.rounded.ChevronRight
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.Lock
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.VerifiedUser
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.AWSRegionConfig
import com.orbitnode.app.models.AliyunRegionConfig
import com.orbitnode.app.models.AzureCloudEnvironment
import com.orbitnode.app.models.CloudProvider
import com.orbitnode.app.services.DigitalOceanException
import com.orbitnode.app.services.GCPBillingService
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.LanguageManager
import com.orbitnode.app.services.VultrException
import com.orbitnode.app.ui.components.ProviderIcon
import com.orbitnode.app.ui.components.ProviderPicker
import com.orbitnode.app.ui.components.ToastBannerHost
import com.orbitnode.app.ui.theme.OrbitActionButton
import com.orbitnode.app.ui.theme.OrbitPanel
import com.orbitnode.app.ui.theme.OrbitSegmentedControl
import com.orbitnode.app.ui.theme.OrbitStyle
import com.orbitnode.app.ui.theme.OrbitTextField
import com.orbitnode.app.viewmodels.CloudBillingViewModel
import com.orbitnode.app.viewmodels.ToastIcon
import com.orbitnode.app.viewmodels.ToastItem
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

@Composable
fun CloudCredentialsScreen(
    billingViewModel: CloudBillingViewModel,
    languageManager: LanguageManager,
    initialProvider: CloudProvider = CloudProvider.AWS,
    onOpenGuide: (CloudProvider) -> Unit,
    onDismiss: () -> Unit
) {
    @Suppress("UNUSED_VARIABLE")
    val lang = languageManager.language
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()

    var selectedProvider by remember {
        mutableStateOf(if (initialProvider == CloudProvider.OTHER) CloudProvider.AWS else initialProvider)
    }

    var gcpSAInput by remember { mutableStateOf("") }
    var gcpComputeProjectsInput by remember { mutableStateOf(billingViewModel.gcpConfig.computeProjectIds) }
    var gcpTableInput by remember { mutableStateOf(billingViewModel.gcpConfig.billingTableFQN) }
    var gcpQueryProjectInput by remember { mutableStateOf(billingViewModel.gcpConfig.queryProjectId) }

    var doTokenInput by remember { mutableStateOf("") }
    var vultrKeyInput by remember { mutableStateOf("") }

    var awsAKInput by remember { mutableStateOf("") }
    var awsSKInput by remember { mutableStateOf("") }
    var awsRegionsInput by remember { mutableStateOf(billingViewModel.awsRegionConfig.syncRegionsCSV) }

    var aliyunAKInput by remember { mutableStateOf("") }
    var aliyunSKInput by remember { mutableStateOf("") }
    var aliyunRegionsInput by remember { mutableStateOf(billingViewModel.aliyunRegionConfig.syncRegionsCSV) }

    var azureEnv by remember { mutableStateOf(AzureCloudEnvironment.GLOBAL) }
    var azureTenantInput by remember { mutableStateOf("") }
    var azureClientIdInput by remember { mutableStateOf("") }
    var azureSecretInput by remember { mutableStateOf("") }
    var azureSubsInput by remember { mutableStateOf("") }

    var banner by remember { mutableStateOf<ToastItem?>(null) }
    var bannerJob by remember { mutableStateOf<Job?>(null) }

    fun showBanner(message: String, icon: ToastIcon = ToastIcon.CHECK, tint: Color = OrbitStyle.accent) {
        bannerJob?.cancel()
        banner = ToastItem(message = message, icon = icon, tint = tint)
        bannerJob = scope.launch {
            delay(2_200)
            banner = null
        }
    }

    fun syncAzureInputs(env: AzureCloudEnvironment) {
        azureSecretInput = ""
        if (env == AzureCloudEnvironment.GLOBAL) {
            azureTenantInput = billingViewModel.azureGlobalTenantId
            azureClientIdInput = billingViewModel.azureGlobalClientId
            azureSubsInput = billingViewModel.azureGlobalSubscriptions
        } else {
            azureTenantInput = billingViewModel.azureChinaTenantId
            azureClientIdInput = billingViewModel.azureChinaClientId
            azureSubsInput = billingViewModel.azureChinaSubscriptions
        }
    }

    LaunchedEffect(azureEnv) {
        syncAzureInputs(azureEnv)
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(OrbitStyle.ink)
            .statusBarsPadding()
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            // Top bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Spacer(Modifier.width(64.dp))
                Text(
                    text = L10n.tr("creds.title"),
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
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                when (selectedProvider) {
                    CloudProvider.GCP -> {
                        Text(L10n.tr("creds.gcp.header"), color = OrbitStyle.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        OrbitPanel {
                            CredentialStatusRow(CloudProvider.GCP, billingViewModel.isGCPComputeConfigured, billingViewModel.gcpClientEmail)
                            Spacer(Modifier.height(12.dp))
                            Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                Text(L10n.tr("creds.gcp.sa_label"), color = OrbitStyle.muted, fontSize = 12.sp, modifier = Modifier.weight(1f))
                                TextButton(onClick = {
                                    val clip = readTextFromClipboard(context)
                                    if (!clip.isNullOrEmpty()) {
                                        gcpSAInput = clip
                                        runCatching { GCPBillingService.parseServiceAccountJSON(clip) }.onSuccess { parsed ->
                                            if (gcpQueryProjectInput.isEmpty()) gcpQueryProjectInput = parsed.projectId
                                            if (gcpComputeProjectsInput.isEmpty()) gcpComputeProjectsInput = parsed.projectId
                                        }
                                        showBanner(L10n.tr("creds.toast.pasted_sa"), ToastIcon.CLIPBOARD)
                                    } else {
                                        showBanner(L10n.tr("creds.toast.clipboard_empty"), ToastIcon.WARNING, OrbitStyle.warning)
                                    }
                                }) {
                                    Icon(Icons.Rounded.ContentPaste, null, tint = OrbitStyle.accent, modifier = Modifier.size(14.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text(L10n.tr("creds.gcp.paste_json"), color = OrbitStyle.accent, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                }
                            }
                            OrbitTextField(
                                value = gcpSAInput,
                                onValueChange = { gcpSAInput = it },
                                placeholder = if (billingViewModel.gcpClientEmail != null) L10n.tr("creds.gcp.sa_saved_placeholder")
                                else L10n.tr("creds.gcp.sa_empty_placeholder"),
                                monospace = true,
                                singleLine = false,
                                minLines = 4
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = gcpComputeProjectsInput,
                                onValueChange = { gcpComputeProjectsInput = it },
                                label = L10n.tr("creds.gcp.compute_projects_label"),
                                placeholder = L10n.tr("creds.gcp.compute_projects_placeholder"),
                                monospace = true
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = gcpTableInput,
                                onValueChange = { gcpTableInput = it },
                                label = L10n.tr("creds.gcp.table_label"),
                                placeholder = "project.dataset.gcp_billing_export_v1_XXXXXX",
                                monospace = true
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = gcpQueryProjectInput,
                                onValueChange = { gcpQueryProjectInput = it },
                                label = L10n.tr("creds.gcp.query_project_label"),
                                placeholder = "my-gcp-project-id",
                                monospace = true
                            )
                            Spacer(Modifier.height(14.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                OrbitActionButton(
                                    onClick = {
                                        runCatching {
                                            billingViewModel.saveGCPCredentials(
                                                serviceAccountJSON = gcpSAInput.ifEmpty { null },
                                                billingTableFQN = gcpTableInput,
                                                queryProjectId = gcpQueryProjectInput,
                                                computeProjectIds = gcpComputeProjectsInput
                                            )
                                        }.onSuccess {
                                            gcpSAInput = ""
                                            if (billingViewModel.isGCPBillingConfigured) {
                                                scope.launch {
                                                    billingViewModel.refreshGCPBilling()
                                                    if (billingViewModel.gcpErrorMessage == null) {
                                                        showBanner(L10n.tr("creds.toast.gcp_saved_billing"))
                                                    }
                                                }
                                            } else {
                                                showBanner(L10n.tr("creds.toast.gcp_saved_vm"))
                                            }
                                        }.onFailure { err ->
                                            HapticService.error(view)
                                            billingViewModel.gcpErrorMessage = err.message
                                        }
                                    },
                                    enabled = !billingViewModel.isLoadingGCP,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    if (billingViewModel.isLoadingGCP) {
                                        CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.ink)
                                        Spacer(Modifier.width(6.dp))
                                    }
                                    Text(
                                        text = L10n.tr(if (gcpTableInput.trim().isEmpty()) "creds.save_creds" else "creds.save_and_test"),
                                        fontWeight = FontWeight.SemiBold,
                                        fontSize = 14.sp
                                    )
                                }
                                if (billingViewModel.isGCPComputeConfigured) {
                                    TextButton(onClick = {
                                        billingViewModel.clearGCPCredentials()
                                        gcpSAInput = ""; gcpComputeProjectsInput = ""; gcpTableInput = ""; gcpQueryProjectInput = ""
                                        showBanner(L10n.tr("creds.toast.cleared_provider", "GCP"), ToastIcon.TRASH, OrbitStyle.warning)
                                    }) {
                                        Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontWeight = FontWeight.SemiBold)
                                    }
                                }
                            }
                            billingViewModel.gcpErrorMessage?.let {
                                Spacer(Modifier.height(10.dp))
                                CredErrorRow(it)
                            }
                        }
                        Text(L10n.tr("creds.gcp.footer"), color = OrbitStyle.muted, fontSize = 12.sp, lineHeight = 17.sp)
                    }

                    CloudProvider.DIGITAL_OCEAN -> {
                        Text(L10n.tr("creds.do.header"), color = OrbitStyle.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        OrbitPanel {
                            CredentialStatusRow(CloudProvider.DIGITAL_OCEAN, billingViewModel.isDigitalOceanConfigured, null)
                            Spacer(Modifier.height(12.dp))
                            OrbitTextField(
                                value = doTokenInput,
                                onValueChange = { doTokenInput = it },
                                placeholder = if (billingViewModel.isDigitalOceanConfigured) L10n.tr("creds.do.saved_placeholder")
                                else L10n.tr("creds.do.empty_placeholder"),
                                monospace = true,
                                visualTransformation = PasswordVisualTransformation()
                            )
                            Spacer(Modifier.height(12.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OrbitActionButton(
                                    onClick = {
                                        val clip = readTextFromClipboard(context)?.trim()
                                        if (!clip.isNullOrEmpty()) {
                                            doTokenInput = clip
                                            showBanner(L10n.tr("creds.toast.pasted_do"), ToastIcon.CLIPBOARD)
                                        } else {
                                            showBanner(L10n.tr("creds.toast.clipboard_empty"), ToastIcon.WARNING, OrbitStyle.warning)
                                        }
                                    },
                                    primary = false,
                                    compact = true
                                ) {
                                    Icon(Icons.Rounded.ContentPaste, null, modifier = Modifier.size(15.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text(L10n.tr("common.paste"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                }
                                OrbitActionButton(
                                    onClick = {
                                        runCatching {
                                            if (doTokenInput.trim().isNotEmpty()) {
                                                billingViewModel.saveDigitalOceanToken(doTokenInput)
                                                doTokenInput = ""
                                            } else if (!billingViewModel.isDigitalOceanConfigured) {
                                                throw DigitalOceanException.MissingToken()
                                            }
                                        }.onSuccess {
                                            scope.launch {
                                                billingViewModel.refreshDigitalOceanBilling()
                                                if (billingViewModel.doErrorMessage == null) {
                                                    showBanner(L10n.tr("creds.toast.verified_billing", "DigitalOcean"))
                                                }
                                            }
                                        }.onFailure { err ->
                                            HapticService.error(view)
                                            billingViewModel.doErrorMessage = err.message
                                        }
                                    },
                                    enabled = !billingViewModel.isLoadingDO,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    if (billingViewModel.isLoadingDO) {
                                        CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.ink)
                                        Spacer(Modifier.width(6.dp))
                                    }
                                    Text(L10n.tr("creds.save_and_test"), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                                }
                                if (billingViewModel.isDigitalOceanConfigured) {
                                    TextButton(onClick = {
                                        billingViewModel.clearDigitalOceanToken()
                                        doTokenInput = ""
                                        showBanner(L10n.tr("creds.toast.cleared_provider", "DigitalOcean"), ToastIcon.TRASH, OrbitStyle.warning)
                                    }) {
                                        Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontWeight = FontWeight.SemiBold)
                                    }
                                }
                            }
                            billingViewModel.doErrorMessage?.let {
                                Spacer(Modifier.height(10.dp))
                                CredErrorRow(it)
                            }
                        }
                        Text(L10n.tr("creds.do.footer"), color = OrbitStyle.muted, fontSize = 12.sp, lineHeight = 17.sp)
                    }

                    CloudProvider.VULTR -> {
                        Text(L10n.tr("creds.vultr.header"), color = OrbitStyle.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        OrbitPanel {
                            CredentialStatusRow(CloudProvider.VULTR, billingViewModel.isVultrConfigured, null)
                            Spacer(Modifier.height(12.dp))
                            OrbitTextField(
                                value = vultrKeyInput,
                                onValueChange = { vultrKeyInput = it },
                                placeholder = if (billingViewModel.isVultrConfigured) L10n.tr("creds.vultr.saved_placeholder")
                                else L10n.tr("creds.vultr.empty_placeholder"),
                                monospace = true,
                                visualTransformation = PasswordVisualTransformation()
                            )
                            Spacer(Modifier.height(12.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OrbitActionButton(
                                    onClick = {
                                        val clip = readTextFromClipboard(context)?.trim()
                                        if (!clip.isNullOrEmpty()) {
                                            vultrKeyInput = clip
                                            showBanner(L10n.tr("creds.toast.pasted_vultr"), ToastIcon.CLIPBOARD)
                                        } else {
                                            showBanner(L10n.tr("creds.toast.clipboard_empty"), ToastIcon.WARNING, OrbitStyle.warning)
                                        }
                                    },
                                    primary = false,
                                    compact = true
                                ) {
                                    Icon(Icons.Rounded.ContentPaste, null, modifier = Modifier.size(15.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text(L10n.tr("common.paste"), fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                                }
                                OrbitActionButton(
                                    onClick = {
                                        runCatching {
                                            if (vultrKeyInput.trim().isNotEmpty()) {
                                                billingViewModel.saveVultrAPIKey(vultrKeyInput)
                                                vultrKeyInput = ""
                                            } else if (!billingViewModel.isVultrConfigured) {
                                                throw VultrException.MissingAPIKey()
                                            }
                                        }.onSuccess {
                                            scope.launch {
                                                billingViewModel.refreshVultrBilling()
                                                if (billingViewModel.vultrErrorMessage == null) {
                                                    showBanner(L10n.tr("creds.toast.verified_billing", "Vultr"))
                                                }
                                            }
                                        }.onFailure { err ->
                                            HapticService.error(view)
                                            billingViewModel.vultrErrorMessage = err.message
                                        }
                                    },
                                    enabled = !billingViewModel.isLoadingVultr,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    if (billingViewModel.isLoadingVultr) {
                                        CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.ink)
                                        Spacer(Modifier.width(6.dp))
                                    }
                                    Text(L10n.tr("creds.save_and_test"), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
                                }
                                if (billingViewModel.isVultrConfigured) {
                                    TextButton(onClick = {
                                        billingViewModel.clearVultrAPIKey()
                                        vultrKeyInput = ""
                                        showBanner(L10n.tr("creds.toast.cleared_provider", "Vultr"), ToastIcon.TRASH, OrbitStyle.warning)
                                    }) {
                                        Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontWeight = FontWeight.SemiBold)
                                    }
                                }
                            }
                            billingViewModel.vultrErrorMessage?.let {
                                Spacer(Modifier.height(10.dp))
                                CredErrorRow(it)
                            }
                        }
                        Text(L10n.tr("creds.vultr.footer"), color = OrbitStyle.muted, fontSize = 12.sp, lineHeight = 17.sp)
                    }

                    CloudProvider.AWS -> {
                        Text(L10n.tr("creds.aws.header"), color = OrbitStyle.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        OrbitPanel {
                            CredentialStatusRow(CloudProvider.AWS, billingViewModel.isAWSConfigured, billingViewModel.awsAccessKeyHint)
                            Spacer(Modifier.height(12.dp))
                            OrbitTextField(
                                value = awsAKInput,
                                onValueChange = { awsAKInput = it },
                                placeholder = if (billingViewModel.isAWSConfigured) L10n.tr("creds.aws.ak_saved") else L10n.tr("creds.aws.ak_empty"),
                                monospace = true
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = awsSKInput,
                                onValueChange = { awsSKInput = it },
                                placeholder = if (billingViewModel.isAWSConfigured) L10n.tr("creds.aws.sk_saved") else L10n.tr("creds.aws.sk_empty"),
                                monospace = true,
                                visualTransformation = PasswordVisualTransformation()
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = awsRegionsInput,
                                onValueChange = { awsRegionsInput = it },
                                label = L10n.tr("creds.regions_label"),
                                placeholder = AWSRegionConfig.DEFAULT_REGIONS,
                                monospace = true
                            )
                            Spacer(Modifier.height(14.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                OrbitActionButton(
                                    onClick = {
                                        runCatching {
                                            billingViewModel.saveAWSCredentials(awsAKInput, awsSKInput, awsRegionsInput)
                                        }.onSuccess {
                                            awsAKInput = ""; awsSKInput = ""
                                            showBanner(L10n.tr("creds.toast.aws_saved"))
                                        }.onFailure { err ->
                                            HapticService.error(view)
                                            billingViewModel.awsErrorMessage = err.message
                                        }
                                    },
                                    modifier = Modifier.weight(1f)
                                ) {
                                    Text(L10n.tr("creds.save_creds"), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                }
                                if (billingViewModel.isAWSConfigured) {
                                    TextButton(onClick = {
                                        billingViewModel.clearAWSCredentials()
                                        awsAKInput = ""; awsSKInput = ""
                                        showBanner(L10n.tr("creds.toast.cleared_provider", "AWS"), ToastIcon.TRASH, OrbitStyle.warning)
                                    }) {
                                        Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontWeight = FontWeight.SemiBold)
                                    }
                                }
                            }
                            billingViewModel.awsErrorMessage?.let {
                                Spacer(Modifier.height(10.dp))
                                CredErrorRow(it)
                            }
                        }
                        Text(L10n.tr("creds.aws.footer"), color = OrbitStyle.muted, fontSize = 12.sp, lineHeight = 17.sp)
                    }

                    CloudProvider.ALIYUN -> {
                        Text(L10n.tr("creds.aliyun.header"), color = OrbitStyle.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        OrbitPanel {
                            CredentialStatusRow(CloudProvider.ALIYUN, billingViewModel.isAliyunConfigured, billingViewModel.aliyunAccessKeyHint)
                            Spacer(Modifier.height(12.dp))
                            OrbitTextField(
                                value = aliyunAKInput,
                                onValueChange = { aliyunAKInput = it },
                                placeholder = if (billingViewModel.isAliyunConfigured) L10n.tr("creds.aliyun.ak_saved") else L10n.tr("creds.aliyun.ak_empty"),
                                monospace = true
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = aliyunSKInput,
                                onValueChange = { aliyunSKInput = it },
                                placeholder = if (billingViewModel.isAliyunConfigured) L10n.tr("creds.aliyun.sk_saved") else L10n.tr("creds.aliyun.sk_empty"),
                                monospace = true,
                                visualTransformation = PasswordVisualTransformation()
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = aliyunRegionsInput,
                                onValueChange = { aliyunRegionsInput = it },
                                label = L10n.tr("creds.regions_label"),
                                placeholder = AliyunRegionConfig.DEFAULT_REGIONS,
                                monospace = true
                            )
                            Spacer(Modifier.height(14.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                OrbitActionButton(
                                    onClick = {
                                        runCatching {
                                            billingViewModel.saveAliyunCredentials(aliyunAKInput, aliyunSKInput, aliyunRegionsInput)
                                        }.onSuccess {
                                            aliyunAKInput = ""; aliyunSKInput = ""
                                            scope.launch {
                                                billingViewModel.refreshAliyunBilling()
                                                if (billingViewModel.aliyunErrorMessage == null) {
                                                    showBanner(L10n.tr("creds.toast.verified_billing", CloudProvider.ALIYUN.displayName))
                                                }
                                            }
                                        }.onFailure { err ->
                                            HapticService.error(view)
                                            billingViewModel.aliyunErrorMessage = err.message
                                        }
                                    },
                                    enabled = !billingViewModel.isLoadingAliyun,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    if (billingViewModel.isLoadingAliyun) {
                                        CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.ink)
                                        Spacer(Modifier.width(6.dp))
                                    }
                                    Text(L10n.tr("creds.save_and_test"), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                }
                                if (billingViewModel.isAliyunConfigured) {
                                    TextButton(onClick = {
                                        billingViewModel.clearAliyunCredentials()
                                        aliyunAKInput = ""; aliyunSKInput = ""
                                        showBanner(L10n.tr("creds.toast.cleared_provider", CloudProvider.ALIYUN.displayName), ToastIcon.TRASH, OrbitStyle.warning)
                                    }) {
                                        Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontWeight = FontWeight.SemiBold)
                                    }
                                }
                            }
                            billingViewModel.aliyunErrorMessage?.let {
                                Spacer(Modifier.height(10.dp))
                                CredErrorRow(it)
                            }
                        }
                        Text(L10n.tr("creds.aliyun.footer"), color = OrbitStyle.muted, fontSize = 12.sp, lineHeight = 17.sp)
                    }

                    CloudProvider.AZURE -> {
                        val isConfigured = if (azureEnv == AzureCloudEnvironment.GLOBAL) billingViewModel.isAzureGlobalConfigured else billingViewModel.isAzureChinaConfigured
                        val clientHint = if (azureEnv == AzureCloudEnvironment.GLOBAL) billingViewModel.azureGlobalClientHint else billingViewModel.azureChinaClientHint
                        val isLoading = if (azureEnv == AzureCloudEnvironment.GLOBAL) billingViewModel.isLoadingAzureGlobal else billingViewModel.isLoadingAzureChina
                        val errorMsg = if (azureEnv == AzureCloudEnvironment.GLOBAL) billingViewModel.azureGlobalErrorMessage else billingViewModel.azureChinaErrorMessage

                        Text(L10n.tr("creds.azure.header"), color = OrbitStyle.muted, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                        OrbitPanel {
                            OrbitSegmentedControl(
                                options = listOf(
                                    AzureCloudEnvironment.GLOBAL to L10n.tr("azure.env.global_short"),
                                    AzureCloudEnvironment.CHINA to L10n.tr("azure.env.china_short")
                                ),
                                selected = azureEnv,
                                onSelect = {
                                    HapticService.selection(view)
                                    azureEnv = it
                                },
                                activeColor = CloudProvider.AZURE.tintColor
                            )
                            Spacer(Modifier.height(12.dp))
                            CredentialStatusRow(
                                provider = CloudProvider.AZURE,
                                configured = isConfigured,
                                detail = clientHint?.let { "${azureEnv.portalHost} · $it" } ?: azureEnv.portalHost
                            )
                            Spacer(Modifier.height(12.dp))
                            OrbitTextField(
                                value = azureTenantInput,
                                onValueChange = { azureTenantInput = it },
                                placeholder = L10n.tr("creds.azure.tenant_placeholder"),
                                monospace = true
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = azureClientIdInput,
                                onValueChange = { azureClientIdInput = it },
                                placeholder = L10n.tr("creds.azure.client_id_placeholder"),
                                monospace = true
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = azureSecretInput,
                                onValueChange = { azureSecretInput = it },
                                placeholder = if (isConfigured) L10n.tr("creds.azure.secret_saved") else L10n.tr("creds.azure.secret_empty"),
                                monospace = true,
                                visualTransformation = PasswordVisualTransformation()
                            )
                            Spacer(Modifier.height(10.dp))
                            OrbitTextField(
                                value = azureSubsInput,
                                onValueChange = { azureSubsInput = it },
                                label = L10n.tr("creds.azure.subs_label"),
                                placeholder = L10n.tr("creds.azure.subs_placeholder"),
                                monospace = true
                            )
                            Spacer(Modifier.height(14.dp))
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                OrbitActionButton(
                                    onClick = {
                                        val targetEnv = azureEnv
                                        runCatching {
                                            billingViewModel.saveAzureCredentials(
                                                environment = targetEnv,
                                                tenantId = azureTenantInput,
                                                clientId = azureClientIdInput,
                                                clientSecret = azureSecretInput,
                                                subscriptionIdsCSV = azureSubsInput
                                            )
                                        }.onSuccess {
                                            azureSecretInput = ""
                                            scope.launch {
                                                billingViewModel.refreshAzureBilling(targetEnv)
                                                val err = if (targetEnv == AzureCloudEnvironment.GLOBAL) billingViewModel.azureGlobalErrorMessage
                                                else billingViewModel.azureChinaErrorMessage
                                                if (err == null) {
                                                    showBanner(L10n.tr("creds.toast.verified_billing", "Azure ${targetEnv.shortLabel}"))
                                                }
                                            }
                                        }.onFailure { err ->
                                            HapticService.error(view)
                                            if (targetEnv == AzureCloudEnvironment.GLOBAL) billingViewModel.azureGlobalErrorMessage = err.message
                                            else billingViewModel.azureChinaErrorMessage = err.message
                                        }
                                    },
                                    enabled = !isLoading,
                                    modifier = Modifier.weight(1f)
                                ) {
                                    if (isLoading) {
                                        CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp, color = OrbitStyle.ink)
                                        Spacer(Modifier.width(6.dp))
                                    }
                                    Text(L10n.tr("creds.save_and_test"), fontSize = 14.sp, fontWeight = FontWeight.SemiBold)
                                }
                                if (isConfigured) {
                                    TextButton(onClick = {
                                        billingViewModel.clearAzureCredentials(azureEnv)
                                        syncAzureInputs(azureEnv)
                                        showBanner(L10n.tr("creds.toast.cleared_provider", "Azure ${azureEnv.shortLabel}"), ToastIcon.TRASH, OrbitStyle.warning)
                                    }) {
                                        Text(L10n.tr("common.clear"), color = OrbitStyle.critical, fontWeight = FontWeight.SemiBold)
                                    }
                                }
                            }
                            errorMsg?.let {
                                Spacer(Modifier.height(10.dp))
                                CredErrorRow(it)
                            }
                        }
                        Text(
                            text = L10n.tr(if (azureEnv == AzureCloudEnvironment.GLOBAL) "creds.azure.footer_global" else "creds.azure.footer_china"),
                            color = OrbitStyle.muted,
                            fontSize = 12.sp,
                            lineHeight = 17.sp
                        )
                    }

                    CloudProvider.OTHER -> Unit
                }

                // Inline link to API Guide
                OrbitPanel(
                    modifier = Modifier.clickable {
                        HapticService.light(view)
                        onOpenGuide(selectedProvider)
                    }
                ) {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        Icon(Icons.AutoMirrored.Rounded.MenuBook, null, tint = OrbitStyle.accent, modifier = Modifier.size(19.dp))
                        Text(
                            text = L10n.tr("creds.view_provider_guide", selectedProvider.displayName),
                            color = Color.White,
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.weight(1f)
                        )
                        Icon(Icons.Rounded.ChevronRight, null, tint = OrbitStyle.muted, modifier = Modifier.size(18.dp))
                    }
                }

                Row(
                    verticalAlignment = Alignment.Top,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                    modifier = Modifier.padding(horizontal = 4.dp, vertical = 4.dp)
                ) {
                    Icon(Icons.Rounded.Lock, null, tint = OrbitStyle.muted, modifier = Modifier.size(15.dp))
                    Text(L10n.tr("creds.keychain_footer"), color = OrbitStyle.muted, fontSize = 12.sp, lineHeight = 17.sp)
                }

                Spacer(Modifier.height(24.dp))
            }
        }

        ToastBannerHost(
            item = banner,
            modifier = Modifier
                .align(Alignment.TopCenter)
                .padding(top = 56.dp, start = 18.dp, end = 18.dp)
        )
    }
}

@Composable
private fun CredentialStatusRow(
    provider: CloudProvider,
    configured: Boolean,
    detail: String?
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            ProviderIcon(provider = provider, size = 36.dp)
            Text(provider.displayName, color = Color.White, fontSize = 16.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                Icon(
                    imageVector = if (configured) Icons.Rounded.VerifiedUser else Icons.Rounded.RadioButtonUnchecked,
                    contentDescription = null,
                    tint = if (configured) OrbitStyle.accent else OrbitStyle.muted,
                    modifier = Modifier.size(15.dp)
                )
                Text(
                    text = L10n.tr(if (configured) "common.configured_keychain" else "common.unconfigured"),
                    color = if (configured) OrbitStyle.accent else OrbitStyle.muted,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold
                )
            }
        }
        if (!detail.isNullOrEmpty()) {
            Text(
                text = detail,
                color = Color.White.copy(alpha = 0.65f),
                fontSize = 12.sp,
                fontFamily = FontFamily.Monospace,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

@Composable
private fun CredErrorRow(message: String) {
    Row(verticalAlignment = Alignment.Top, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Icon(Icons.Rounded.Warning, null, tint = OrbitStyle.critical, modifier = Modifier.size(15.dp))
        Text(message, color = OrbitStyle.critical, fontSize = 12.sp, lineHeight = 17.sp)
    }
}
