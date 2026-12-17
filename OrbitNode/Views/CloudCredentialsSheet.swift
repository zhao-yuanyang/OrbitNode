import SwiftUI
import UIKit

struct CloudCredentialsSheet: View {
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager

    @Environment(\.dismiss) private var dismiss
    @State private var selectedProvider: CloudProvider

    @State private var gcpServiceAccountInput = ""
    @State private var gcpComputeProjectsInput = ""
    @State private var gcpTableInput = ""
    @State private var gcpQueryProjectInput = ""

    @State private var doTokenInput = ""
    @State private var vultrKeyInput = ""

    @State private var awsAKInput = ""
    @State private var awsSKInput = ""
    @State private var awsRegionsInput = ""

    @State private var aliyunAKInput = ""
    @State private var aliyunSKInput = ""
    @State private var aliyunRegionsInput = ""

    @State private var azureEnv: AzureCloudEnvironment = .global
    @State private var azureTenantInput = ""
    @State private var azureClientIdInput = ""
    @State private var azureClientSecretInput = ""
    @State private var azureSubsInput = ""

    @State private var statusBanner: ToastItem?
    @State private var bannerTask: Task<Void, Never>?
    @State private var isShowingAPIGuide = false

    init(billingViewModel: CloudBillingViewModel, initialProvider: CloudProvider = .aws) {
        self.billingViewModel = billingViewModel
        _selectedProvider = State(initialValue: initialProvider == .other ? .aws : initialProvider)
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    ProviderPicker(selection: $selectedProvider)
                        .padding(.vertical, 10)
                    Form {
                        switch selectedProvider {
                        case .gcp: gcpFormSections
                        case .azure: azureFormSections
                        case .digitalOcean: digitalOceanFormSections
                        case .vultr: vultrFormSections
                        case .aws: awsFormSections
                        case .aliyun: aliyunFormSections
                        case .other: EmptyView()
                        }

                        Section {
                            Button {
                                HapticService.impact(.light)
                                isShowingAPIGuide = true
                            } label: {
                                HStack {
                                    Label(L10n.tr("creds.view_provider_guide", selectedProvider.displayName), systemImage: "book")
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption.bold())
                                }
                            }
                        } footer: {
                            Label(L10n.tr("creds.keychain_footer"), systemImage: "lock.shield")
                                .font(.footnote)
                                .foregroundStyle(OrbitStyle.muted)
                        }
                        .listRowBackground(OrbitStyle.panel)
                    }
                    .orbitForm()
                    .id(selectedProvider)
                }
                .background(OrbitStyle.ink.ignoresSafeArea())

                if let statusBanner {
                    ToastBannerView(item: statusBanner)
                        .padding(.top, 10)
                        .padding(.horizontal, 18)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(10)
                }
            }
            .navigationTitle(L10n.tr("creds.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done")) { dismiss() }
                }
            }
            .onAppear {
                gcpTableInput = billingViewModel.gcpConfig.billingTableFQN
                gcpQueryProjectInput = billingViewModel.gcpConfig.queryProjectId
                gcpComputeProjectsInput = billingViewModel.gcpConfig.computeProjectIds
                awsRegionsInput = billingViewModel.awsRegionConfig.syncRegionsCSV
                aliyunRegionsInput = billingViewModel.aliyunRegionConfig.syncRegionsCSV
                syncAzureInputs(for: azureEnv)
            }
            .onChange(of: azureEnv) { _, newEnv in
                HapticService.selection()
                syncAzureInputs(for: newEnv)
            }
            .sheet(isPresented: $isShowingAPIGuide) {
                CloudAPIGuideSheet(initialProvider: selectedProvider)
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    // MARK: - 1. GCP

    @ViewBuilder
    private var gcpFormSections: some View {
        Section {
            credentialStatusRow(
                provider: .gcp,
                configured: billingViewModel.isGCPComputeConfigured,
                detail: billingViewModel.gcpClientEmail
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(L10n.tr("creds.gcp.sa_label"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        if let text = UIPasteboard.general.string, !text.isEmpty {
                            gcpServiceAccountInput = text
                            if let parsed = try? GCPBillingService.parseServiceAccountJSON(text) {
                                if gcpQueryProjectInput.isEmpty { gcpQueryProjectInput = parsed.projectId }
                                if gcpComputeProjectsInput.isEmpty { gcpComputeProjectsInput = parsed.projectId }
                            }
                            showBanner(L10n.tr("creds.toast.pasted_sa"), icon: "doc.on.clipboard", tint: Color.accentColor)
                        } else {
                            showBanner(L10n.tr("creds.toast.clipboard_empty"), icon: "exclamationmark.circle.fill", tint: .orange)
                        }
                    } label: {
                        Label(L10n.tr("creds.gcp.paste_json"), systemImage: "doc.on.clipboard")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }

                ZStack(alignment: .topLeading) {
                    if gcpServiceAccountInput.isEmpty {
                        Text(
                            billingViewModel.gcpClientEmail != nil
                                ? L10n.tr("creds.gcp.sa_saved_placeholder")
                                : L10n.tr("creds.gcp.sa_empty_placeholder")
                        )
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.32))
                        .padding(.top, 8)
                        .padding(.leading, 4)
                        .allowsHitTesting(false)
                    }
                    TextEditor(text: $gcpServiceAccountInput)
                        .scrollContentBackground(.hidden)
                        .font(.system(.caption, design: .monospaced))
                        .frame(minHeight: 92)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("creds.gcp.compute_projects_label"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(L10n.tr("creds.gcp.compute_projects_placeholder"), text: $gcpComputeProjectsInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("creds.gcp.table_label"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("project.dataset.gcp_billing_export_v1_XXXXXX", text: $gcpTableInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("creds.gcp.query_project_label"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField("my-gcp-project-id", text: $gcpQueryProjectInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13, design: .monospaced))
            }

            HStack(spacing: 10) {
                Button {
                    saveGCP()
                } label: {
                    HStack(spacing: 6) {
                        if billingViewModel.isLoadingGCP { ProgressView().scaleEffect(0.75) }
                        Text(gcpTableInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? L10n.tr("creds.save_creds") : L10n.tr("creds.save_and_test"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(billingViewModel.isLoadingGCP)

                if billingViewModel.isGCPComputeConfigured {
                    Button(L10n.tr("common.clear"), role: .destructive) {
                        billingViewModel.clearGCPCredentials()
                        gcpServiceAccountInput = ""
                        gcpComputeProjectsInput = ""
                        gcpTableInput = ""
                        gcpQueryProjectInput = ""
                        showBanner(L10n.tr("creds.toast.cleared_provider", "GCP"), icon: "trash.fill", tint: .orange)
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 5)

            if let err = billingViewModel.gcpErrorMessage { errorText(err) }
        } header: {
            Text(L10n.tr("creds.gcp.header"))
                .font(.footnote.weight(.medium))
                .textCase(nil)
                .foregroundStyle(OrbitStyle.muted)
        } footer: {
            Text(L10n.tr("creds.gcp.footer"))
                .lineSpacing(3)
                .foregroundStyle(OrbitStyle.muted)
        }
        .listRowBackground(OrbitStyle.panel)
    }

    // MARK: - 2. DigitalOcean

    @ViewBuilder
    private var digitalOceanFormSections: some View {
        Section {
            credentialStatusRow(provider: .digitalOcean, configured: billingViewModel.isDigitalOceanConfigured, detail: nil)

            SecureField(
                billingViewModel.isDigitalOceanConfigured ? L10n.tr("creds.do.saved_placeholder") : L10n.tr("creds.do.empty_placeholder"),
                text: $doTokenInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            HStack(spacing: 10) {
                pasteButton { text in
                    doTokenInput = text
                    showBanner(L10n.tr("creds.toast.pasted_do"), icon: "doc.on.clipboard", tint: Color.accentColor)
                }

                Button {
                    saveDigitalOcean()
                } label: {
                    HStack(spacing: 6) {
                        if billingViewModel.isLoadingDO { ProgressView().scaleEffect(0.75) }
                        Text(L10n.tr("creds.save_and_test"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(billingViewModel.isLoadingDO)

                if billingViewModel.isDigitalOceanConfigured {
                    Button(L10n.tr("common.clear"), role: .destructive) {
                        billingViewModel.clearDigitalOceanToken()
                        doTokenInput = ""
                        showBanner(L10n.tr("creds.toast.cleared_provider", "DigitalOcean"), icon: "trash.fill", tint: .orange)
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 5)

            if let err = billingViewModel.doErrorMessage { errorText(err) }
        } header: {
            Text(L10n.tr("creds.do.header"))
                .font(.footnote.weight(.medium))
                .textCase(nil)
                .foregroundStyle(OrbitStyle.muted)
        } footer: {
            Text(L10n.tr("creds.do.footer"))
                .lineSpacing(3)
                .foregroundStyle(OrbitStyle.muted)
        }
        .listRowBackground(OrbitStyle.panel)
    }

    // MARK: - 3. Vultr

    @ViewBuilder
    private var vultrFormSections: some View {
        Section {
            credentialStatusRow(provider: .vultr, configured: billingViewModel.isVultrConfigured, detail: nil)

            SecureField(
                billingViewModel.isVultrConfigured ? L10n.tr("creds.vultr.saved_placeholder") : L10n.tr("creds.vultr.empty_placeholder"),
                text: $vultrKeyInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            HStack(spacing: 10) {
                pasteButton { text in
                    vultrKeyInput = text
                    showBanner(L10n.tr("creds.toast.pasted_vultr"), icon: "doc.on.clipboard", tint: Color.accentColor)
                }

                Button {
                    saveVultr()
                } label: {
                    HStack(spacing: 6) {
                        if billingViewModel.isLoadingVultr { ProgressView().scaleEffect(0.75) }
                        Text(L10n.tr("creds.save_and_test"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(billingViewModel.isLoadingVultr)

                if billingViewModel.isVultrConfigured {
                    Button(L10n.tr("common.clear"), role: .destructive) {
                        billingViewModel.clearVultrAPIKey()
                        vultrKeyInput = ""
                        showBanner(L10n.tr("creds.toast.cleared_provider", "Vultr"), icon: "trash.fill", tint: .orange)
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 5)

            if let err = billingViewModel.vultrErrorMessage { errorText(err) }
        } header: {
            Text(L10n.tr("creds.vultr.header"))
                .font(.footnote.weight(.medium))
                .textCase(nil)
                .foregroundStyle(OrbitStyle.muted)
        } footer: {
            Text(L10n.tr("creds.vultr.footer"))
                .lineSpacing(3)
                .foregroundStyle(OrbitStyle.muted)
        }
        .listRowBackground(OrbitStyle.panel)
    }

    // MARK: - 4. AWS

    @ViewBuilder
    private var awsFormSections: some View {
        Section {
            credentialStatusRow(
                provider: .aws,
                configured: billingViewModel.isAWSConfigured,
                detail: billingViewModel.awsAccessKeyHint
            )

            TextField(
                billingViewModel.isAWSConfigured ? L10n.tr("creds.aws.ak_saved") : L10n.tr("creds.aws.ak_empty"),
                text: $awsAKInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            SecureField(
                billingViewModel.isAWSConfigured ? L10n.tr("creds.aws.sk_saved") : L10n.tr("creds.aws.sk_empty"),
                text: $awsSKInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("creds.regions_label"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(AWSRegionConfig.defaultRegions, text: $awsRegionsInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 12, design: .monospaced))
            }

            HStack(spacing: 10) {
                Button {
                    saveAWS()
                } label: {
                    Text(L10n.tr("creds.save_creds"))
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(OrbitButtonStyle())

                if billingViewModel.isAWSConfigured {
                    Button(L10n.tr("common.clear"), role: .destructive) {
                        billingViewModel.clearAWSCredentials()
                        awsAKInput = ""
                        awsSKInput = ""
                        showBanner(L10n.tr("creds.toast.cleared_provider", "AWS"), icon: "trash.fill", tint: .orange)
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 5)

            if let err = billingViewModel.awsErrorMessage { errorText(err) }
        } header: {
            Text(L10n.tr("creds.aws.header"))
                .font(.footnote.weight(.medium))
                .textCase(nil)
                .foregroundStyle(OrbitStyle.muted)
        } footer: {
            Text(L10n.tr("creds.aws.footer"))
                .lineSpacing(3)
                .foregroundStyle(OrbitStyle.muted)
        }
        .listRowBackground(OrbitStyle.panel)
    }

    // MARK: - 5. Alibaba Cloud

    @ViewBuilder
    private var aliyunFormSections: some View {
        Section {
            credentialStatusRow(
                provider: .aliyun,
                configured: billingViewModel.isAliyunConfigured,
                detail: billingViewModel.aliyunAccessKeyHint
            )

            TextField(
                billingViewModel.isAliyunConfigured ? L10n.tr("creds.aliyun.ak_saved") : L10n.tr("creds.aliyun.ak_empty"),
                text: $aliyunAKInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            SecureField(
                billingViewModel.isAliyunConfigured ? L10n.tr("creds.aliyun.sk_saved") : L10n.tr("creds.aliyun.sk_empty"),
                text: $aliyunSKInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("creds.regions_label"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(AliyunRegionConfig.defaultRegions, text: $aliyunRegionsInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 12, design: .monospaced))
            }

            HStack(spacing: 10) {
                Button {
                    saveAliyun()
                } label: {
                    HStack(spacing: 6) {
                        if billingViewModel.isLoadingAliyun { ProgressView().scaleEffect(0.75) }
                        Text(L10n.tr("creds.save_and_test"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(billingViewModel.isLoadingAliyun)

                if billingViewModel.isAliyunConfigured {
                    Button(L10n.tr("common.clear"), role: .destructive) {
                        billingViewModel.clearAliyunCredentials()
                        aliyunAKInput = ""
                        aliyunSKInput = ""
                        showBanner(L10n.tr("creds.toast.cleared_provider", CloudProvider.aliyun.displayName), icon: "trash.fill", tint: .orange)
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 5)

            if let err = billingViewModel.aliyunErrorMessage { errorText(err) }
        } header: {
            Text(L10n.tr("creds.aliyun.header"))
                .font(.footnote.weight(.medium))
                .textCase(nil)
                .foregroundStyle(OrbitStyle.muted)
        } footer: {
            Text(L10n.tr("creds.aliyun.footer"))
                .lineSpacing(3)
                .foregroundStyle(OrbitStyle.muted)
        }
        .listRowBackground(OrbitStyle.panel)
    }

    // MARK: - 6. Microsoft Azure（国际版 Global & 中国版 世纪互联 21Vianet）

    @ViewBuilder
    private var azureFormSections: some View {
        let isConfigured = azureEnv == .global ? billingViewModel.isAzureGlobalConfigured : billingViewModel.isAzureChinaConfigured
        let clientHint = azureEnv == .global ? billingViewModel.azureGlobalClientHint : billingViewModel.azureChinaClientHint
        let isLoading = azureEnv == .global ? billingViewModel.isLoadingAzureGlobal : billingViewModel.isLoadingAzureChina
        let errorMsg = azureEnv == .global ? billingViewModel.azureGlobalErrorMessage : billingViewModel.azureChinaErrorMessage

        Section {
            Picker(L10n.tr("creds.azure.env_picker"), selection: $azureEnv) {
                Text("azure.env.global_short").tag(AzureCloudEnvironment.global)
                Text("azure.env.china_short").tag(AzureCloudEnvironment.china)
            }
            .pickerStyle(.segmented)

            credentialStatusRow(
                provider: .azure,
                configured: isConfigured,
                detail: clientHint.map { "\(azureEnv.portalHost) · \($0)" } ?? azureEnv.portalHost
            )

            TextField(L10n.tr("creds.azure.tenant_placeholder"), text: $azureTenantInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))

            TextField(L10n.tr("creds.azure.client_id_placeholder"), text: $azureClientIdInput)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.system(.body, design: .monospaced))

            SecureField(
                isConfigured ? L10n.tr("creds.azure.secret_saved") : L10n.tr("creds.azure.secret_empty"),
                text: $azureClientSecretInput
            )
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled()
            .font(.system(.body, design: .monospaced))

            VStack(alignment: .leading, spacing: 6) {
                Text(L10n.tr("creds.azure.subs_label"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                TextField(L10n.tr("creds.azure.subs_placeholder"), text: $azureSubsInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 12, design: .monospaced))
            }

            HStack(spacing: 10) {
                Button {
                    saveAzure()
                } label: {
                    HStack(spacing: 6) {
                        if isLoading { ProgressView().scaleEffect(0.75) }
                        Text(L10n.tr("creds.save_and_test"))
                            .font(.subheadline.weight(.semibold))
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(isLoading)

                if isConfigured {
                    Button(L10n.tr("common.clear"), role: .destructive) {
                        billingViewModel.clearAzureCredentials(environment: azureEnv)
                        syncAzureInputs(for: azureEnv)
                        showBanner(
                            L10n.tr("creds.toast.cleared_provider", "Azure \(azureEnv.shortLabel)"),
                            icon: "trash.fill",
                            tint: .orange
                        )
                    }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.vertical, 5)

            if let errorMsg { errorText(errorMsg) }
        } header: {
            Text(L10n.tr("creds.azure.header"))
                .font(.footnote.weight(.medium))
                .textCase(nil)
                .foregroundStyle(OrbitStyle.muted)
        } footer: {
            Text(L10n.tr(azureEnv == .global ? "creds.azure.footer_global" : "creds.azure.footer_china"))
                .lineSpacing(3)
                .foregroundStyle(OrbitStyle.muted)
        }
        .listRowBackground(OrbitStyle.panel)
    }

    // MARK: - 保存动作

    private func saveGCP() {
        do {
            try billingViewModel.saveGCPCredentials(
                serviceAccountJSON: gcpServiceAccountInput.isEmpty ? nil : gcpServiceAccountInput,
                billingTableFQN: gcpTableInput,
                queryProjectId: gcpQueryProjectInput,
                computeProjectIds: gcpComputeProjectsInput
            )
            gcpServiceAccountInput = ""
            if billingViewModel.isGCPBillingConfigured {
                Task {
                    await billingViewModel.refreshGCPBilling()
                    if billingViewModel.gcpErrorMessage == nil {
                        showBanner(L10n.tr("creds.toast.gcp_saved_billing"), icon: "checkmark.circle.fill", tint: Color.accentColor)
                    }
                }
            } else {
                showBanner(L10n.tr("creds.toast.gcp_saved_vm"), icon: "checkmark.circle.fill", tint: Color.accentColor)
            }
        } catch {
            HapticService.notification(.error)
            billingViewModel.gcpErrorMessage = error.localizedDescription
        }
    }

    private func saveDigitalOcean() {
        do {
            if !doTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try billingViewModel.saveDigitalOceanToken(doTokenInput)
                doTokenInput = ""
            } else if !billingViewModel.isDigitalOceanConfigured {
                throw DigitalOceanError.missingToken
            }
            Task {
                await billingViewModel.refreshDigitalOceanBilling()
                if billingViewModel.doErrorMessage == nil {
                    showBanner(L10n.tr("creds.toast.verified_billing", "DigitalOcean"), icon: "checkmark.circle.fill", tint: Color.accentColor)
                }
            }
        } catch {
            HapticService.notification(.error)
            billingViewModel.doErrorMessage = error.localizedDescription
        }
    }

    private func saveVultr() {
        do {
            if !vultrKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                try billingViewModel.saveVultrAPIKey(vultrKeyInput)
                vultrKeyInput = ""
            } else if !billingViewModel.isVultrConfigured {
                throw VultrError.missingAPIKey
            }
            Task {
                await billingViewModel.refreshVultrBilling()
                if billingViewModel.vultrErrorMessage == nil {
                    showBanner(L10n.tr("creds.toast.verified_billing", "Vultr"), icon: "checkmark.circle.fill", tint: Color.accentColor)
                }
            }
        } catch {
            HapticService.notification(.error)
            billingViewModel.vultrErrorMessage = error.localizedDescription
        }
    }

    private func saveAWS() {
        do {
            try billingViewModel.saveAWSCredentials(
                accessKeyId: awsAKInput,
                secretAccessKey: awsSKInput,
                regionsCSV: awsRegionsInput
            )
            awsAKInput = ""
            awsSKInput = ""
            showBanner(L10n.tr("creds.toast.aws_saved"), icon: "checkmark.circle.fill", tint: Color.accentColor)
        } catch {
            HapticService.notification(.error)
            billingViewModel.awsErrorMessage = error.localizedDescription
        }
    }

    private func saveAliyun() {
        do {
            try billingViewModel.saveAliyunCredentials(
                accessKeyId: aliyunAKInput,
                accessKeySecret: aliyunSKInput,
                regionsCSV: aliyunRegionsInput
            )
            aliyunAKInput = ""
            aliyunSKInput = ""
            Task {
                await billingViewModel.refreshAliyunBilling()
                if billingViewModel.aliyunErrorMessage == nil {
                    showBanner(L10n.tr("creds.toast.verified_billing", CloudProvider.aliyun.displayName), icon: "checkmark.circle.fill", tint: Color.accentColor)
                }
            }
        } catch {
            HapticService.notification(.error)
            billingViewModel.aliyunErrorMessage = error.localizedDescription
        }
    }

    private func syncAzureInputs(for env: AzureCloudEnvironment) {
        azureClientSecretInput = ""
        switch env {
        case .global:
            azureTenantInput = billingViewModel.azureGlobalTenantId
            azureClientIdInput = billingViewModel.azureGlobalClientId
            azureSubsInput = billingViewModel.azureGlobalSubscriptions
        case .china:
            azureTenantInput = billingViewModel.azureChinaTenantId
            azureClientIdInput = billingViewModel.azureChinaClientId
            azureSubsInput = billingViewModel.azureChinaSubscriptions
        }
    }

    private func saveAzure() {
        let targetEnv = azureEnv
        do {
            try billingViewModel.saveAzureCredentials(
                environment: targetEnv,
                tenantId: azureTenantInput,
                clientId: azureClientIdInput,
                clientSecret: azureClientSecretInput,
                subscriptionIdsCSV: azureSubsInput
            )
            azureClientSecretInput = ""
            Task {
                await billingViewModel.refreshAzureBilling(environment: targetEnv)
                let err = targetEnv == .global ? billingViewModel.azureGlobalErrorMessage : billingViewModel.azureChinaErrorMessage
                if err == nil {
                    showBanner(
                        L10n.tr("creds.toast.verified_billing", "Azure \(targetEnv.shortLabel)"),
                        icon: "checkmark.circle.fill",
                        tint: Color.accentColor
                    )
                }
            }
        } catch {
            HapticService.notification(.error)
            switch targetEnv {
            case .global: billingViewModel.azureGlobalErrorMessage = error.localizedDescription
            case .china: billingViewModel.azureChinaErrorMessage = error.localizedDescription
            }
        }
    }

    // MARK: - 复用行组件

    private func credentialStatusRow(provider: CloudProvider, configured: Bool, detail: String?) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                ProviderIcon(provider: provider, size: 36)
                Text(provider.displayName).font(.headline)
                Spacer()
                Label(
                    configured ? L10n.tr("common.configured_keychain") : L10n.tr("common.unconfigured"),
                    systemImage: configured ? "checkmark.shield.fill" : "circle.dashed"
                )
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(configured ? Color.accentColor : .secondary)
            }
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
        }
    }

    private func pasteButton(_ onPaste: @escaping (String) -> Void) -> some View {
        Button {
            if let text = UIPasteboard.general.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                onPaste(text)
            } else {
                showBanner(L10n.tr("creds.toast.clipboard_empty"), icon: "exclamationmark.circle.fill", tint: .orange)
            }
        } label: {
            Label(L10n.tr("common.paste"), systemImage: "doc.on.clipboard")
                .font(.system(size: 12, weight: .semibold))
        }
        .buttonStyle(.bordered)
        .fixedSize(horizontal: true, vertical: false)
        .tint(Color.accentColor)
    }

    private func errorText(_ err: String) -> some View {
        Label(err, systemImage: "exclamationmark.triangle.fill")
            .font(.system(size: 12))
            .foregroundStyle(OrbitStyle.critical)
    }

    private func showBanner(_ message: String, icon: String, tint: Color) {
        bannerTask?.cancel()
        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            statusBanner = ToastItem(message: message, icon: icon, tint: tint)
        }
        bannerTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            if Task.isCancelled { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.25)) {
                    statusBanner = nil
                }
            }
        }
    }
}
