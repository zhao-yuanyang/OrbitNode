import SwiftUI

struct BillingDashboardSheet: View {
    @ObservedObject var orbitViewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager

    @Environment(\.dismiss) private var dismiss
    @State private var credentialsProvider: CloudProvider?
    @State private var guideProvider: CloudProvider?
    @State private var expandedProvider: CloudProvider?
    @State private var isDOHistoryExpanded = false
    @State private var isVultrHistoryExpanded = false
    @State private var pendingSyncPreview: CloudNodeSyncPreview?
    @State private var isShowingSyncConfirm = false

    private var providers: [CloudProvider] { CloudProvider.integratedProviders }

    private func isConfigured(_ provider: CloudProvider) -> Bool {
        switch provider {
        case .gcp: return billingViewModel.isGCPComputeConfigured
        case .azure: return billingViewModel.isAzureConfigured
        case .digitalOcean: return billingViewModel.isDigitalOceanConfigured
        case .vultr: return billingViewModel.isVultrConfigured
        case .aws: return billingViewModel.isAWSConfigured
        case .aliyun: return billingViewModel.isAliyunConfigured
        case .other: return false
        }
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 16) {
                        spendingOverview
                        ForEach(providers.filter(isConfigured)) { provider in
                            providerCard(for: provider)
                        }
                        if providers.contains(where: { !isConfigured($0) }) {
                            availableProviders
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .padding(.bottom, 32)
                }

                if let toast = orbitViewModel.toastItem {
                    ToastBannerView(item: toast)
                        .padding(.top, 10)
                        .padding(.horizontal, 18)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(10)
                }
            }
            .background(OrbitStyle.ink.ignoresSafeArea())
            .navigationTitle(L10n.tr("billing.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        HapticService.impact(.light)
                        guideProvider = .aws
                    } label: {
                        Label(L10n.tr("billing.api_guide_btn"), systemImage: "book.pages")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        HapticService.impact(.light)
                        credentialsProvider = .aws
                    } label: {
                        Image(systemName: "key.fill")
                    }
                    .accessibilityLabel(L10n.tr("billing.manage_keys_a11y"))

                    Button(L10n.tr("common.done")) {
                        dismiss()
                    }
                }
            }
            .sheet(item: $credentialsProvider) { provider in
                CloudCredentialsSheet(billingViewModel: billingViewModel, initialProvider: provider)
            }
            .sheet(item: $guideProvider) { provider in
                CloudAPIGuideSheet(initialProvider: provider)
            }
            .alert(
                L10n.tr(
                    "billing.sync_confirm_title",
                    pendingSyncPreview?.importedNodes.count ?? 0,
                    pendingSyncPreview?.provider.displayName ?? ""
                ),
                isPresented: $isShowingSyncConfirm
            ) {
                Button(L10n.tr("common.cancel"), role: .cancel) {
                    pendingSyncPreview = nil
                }
                Button(L10n.tr("billing.sync_confirm_action")) {
                    if let sync = pendingSyncPreview {
                        orbitViewModel.mergeSyncedServers(sync.importedNodes, provider: sync.provider)
                        pendingSyncPreview = nil
                    }
                }
            } message: {
                if let sync = pendingSyncPreview {
                    let separator = L10n.isEnglish ? ", " : "、"
                    let names = sync.importedNodes.prefix(4).map(\.name).joined(separator: separator)
                    let suffix = sync.importedNodes.count > 4 ? L10n.tr("billing.sync_confirm_more") : ""
                    Text(L10n.tr(
                        "billing.sync_confirm_msg",
                        sync.newlyAddedCount,
                        sync.matchedExistingCount,
                        names,
                        suffix
                    ))
                }
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    private var spendingOverview: some View {
        let totals = billingViewModel.combinedMonthTotalsByCurrency
        let estimates = orbitViewModel.estimatedLocalMonthlySpendByCurrency
        return VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 8) {
                Text(L10n.tr("billing.hero_title"))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.8))
                if totals.isEmpty {
                    Text(L10n.tr(billingViewModel.hasAnyConfiguredProvider ? "billing.hero_ready_hint" : "billing.hero_empty_hint"))
                        .font(.title3.bold())
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(totals, id: \.currency) { item in
                        Text(CurrencyFormatting.format(amount: item.total, currencyCode: item.currency))
                            .font(.system(.largeTitle, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .minimumScaleFactor(0.7)
                    }
                }
            }
            .padding(.trailing, 50)

            if billingViewModel.hasAnyFreeRefreshBillingProvider {
                Button {
                    HapticService.impact(.medium)
                    Task { await billingViewModel.refreshAllFreeBilling() }
                } label: {
                    HStack(spacing: 6) {
                        if billingViewModel.isRefreshingAny {
                            ProgressView().controlSize(.small).tint(OrbitStyle.ink)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                        Text(L10n.tr(billingViewModel.isRefreshingAny ? "billing.syncing" : "billing.refresh_btn"))
                    }
                }
                .buttonStyle(OrbitButtonStyle(compact: true))
                .disabled(billingViewModel.isRefreshingAny)
            }
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(L10n.tr("billing.local_estimate_title"))
                    Spacer()
                    Text(L10n.tr("common.count_nodes", orbitViewModel.totalCount))
                        .monospacedDigit()
                }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.white.opacity(0.75))
                if estimates.isEmpty {
                    Text(L10n.tr(orbitViewModel.servers.isEmpty ? "drawer.empty_all" : "billing.local_estimate_empty"))
                        .font(.footnote)
                        .foregroundStyle(OrbitStyle.muted)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 127), alignment: .leading)], spacing: 10) {
                        ForEach(estimates, id: \.currency) { item in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.currency.rawValue)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(OrbitStyle.muted)
                                Text(String(format: "%@%.2f%@", item.currency.symbol, item.total, BillingCycle.monthly.unitSuffix))
                                    .font(.system(.title3, design: .rounded, weight: .bold))
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.7)
                            }
                        }
                    }
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .topTrailing) {
            ZStack {
                ForEach(0..<5) { index in
                    Ellipse()
                        .stroke(Color.accentColor.opacity(0.45 - Double(index) * 0.072), lineWidth: 1)
                        .frame(width: 105 + CGFloat(index * 22), height: 57 + CGFloat(index * 14))
                        .rotationEffect(.degrees(-38))
                }
                Circle().fill(Color.accentColor).frame(width: 8, height: 8)
                    .offset(x: -51, y: 36)
            }
            .frame(width: 72, height: 66)
            .accessibilityHidden(true)
        }
        .background(LinearGradient(colors: [Color(red: 0.06, green: 0.27, blue: 0.27), OrbitStyle.panel],
                                   startPoint: .topTrailing, endPoint: .bottomLeading))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var availableProviders: some View {
        VStack(alignment: .leading, spacing: 12) {
            OrbitHeading(title: L10n.tr("billing.connect"), icon: "cloud")
            VStack(spacing: 0) {
                ForEach(providers.filter { !isConfigured($0) }) { provider in
                    let expanded = provider == expandedProvider
                    Button {
                        HapticService.selection()
                        withAnimation(.easeInOut(duration: 0.2)) {
                            expandedProvider = expanded ? nil : provider
                        }
                    } label: {
                        HStack(spacing: 12) {
                            ProviderIcon(provider: provider, size: 38)
                                .accessibilityHidden(true)
                            Text(provider.displayName).font(.body.weight(.medium))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.footnote.bold())
                                .foregroundStyle(OrbitStyle.muted)
                                .rotationEffect(.degrees(expanded ? 90 : 0))
                        }
                        .frame(minHeight: 68)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint(L10n.tr(expanded ? "drawer.collapse" : "drawer.expand"))
                    if expanded {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(connectionHint(provider))
                                .font(.subheadline)
                                .foregroundStyle(OrbitStyle.muted)
                                .lineSpacing(3)
                            HStack(spacing: 14) {
                                Button(L10n.tr("billing.connect_action")) {
                                    HapticService.impact(.light)
                                    credentialsProvider = provider
                                }
                                .buttonStyle(OrbitButtonStyle(compact: true))
                                Button(L10n.tr("billing.view_guide")) {
                                    HapticService.impact(.light)
                                    guideProvider = provider
                                }
                                .font(.subheadline.weight(.semibold))
                            }
                        }
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(.horizontal, 16)
            .orbitPanel(padding: 0)
        }
    }

    private func connectionHint(_ provider: CloudProvider) -> String {
        switch provider {
        case .aws: return L10n.tr("billing.aws_unconfigured")
        case .gcp: return L10n.tr("billing.gcp_unconfigured")
        case .azure: return L10n.tr("billing.azure_unconfigured")
        case .aliyun: return L10n.tr("billing.aliyun_unconfigured")
        case .digitalOcean: return L10n.tr("billing.do_unconfigured")
        case .vultr: return L10n.tr("billing.vultr_unconfigured")
        case .other: return ""
        }
    }

    @ViewBuilder
    private func providerCard(for provider: CloudProvider) -> some View {
        switch provider {
        case .gcp: gcpSection
        case .azure: azureSection
        case .digitalOcean: digitalOceanSection
        case .vultr: vultrSection
        case .aws: awsSection
        case .aliyun: aliyunSection
        case .other: EmptyView()
        }
    }

    // MARK: - 1. GCP

    private var gcpSection: some View {
        CloudProviderCardShell(
            provider: .gcp,
            isLoading: billingViewModel.isLoadingGCP,
            canRefreshBilling: billingViewModel.isGCPBillingConfigured,
            onRefreshBilling: { Task { await billingViewModel.refreshGCPBilling() } }
        ) {
            if let err = billingViewModel.gcpErrorMessage { errorBanner(err) }

            if billingViewModel.isGCPBillingConfigured {
                if let summary = billingViewModel.gcpSummary {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        BillingStatTile(label: L10n.tr("billing.gcp_net_payable"), value: CurrencyFormatting.format(amount: summary.netCost, currencyCode: summary.currency), accent: CloudProvider.gcp.tintColor)
                        BillingStatTile(label: L10n.tr("billing.gcp_gross"), value: CurrencyFormatting.format(amount: summary.grossCost, currencyCode: summary.currency), accent: .white)
                        BillingStatTile(label: L10n.tr("billing.gcp_credits"), value: CurrencyFormatting.format(amount: summary.creditsTotal, currencyCode: summary.currency), accent: Color.accentColor)
                    }

                    if !summary.items.isEmpty {
                        let maxBasis = max(summary.items.map { max($0.grossCost, abs($0.netCost)) }.max() ?? 1, 0.01)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.tr("billing.gcp_breakdown"))
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.55))
                            ForEach(summary.items.prefix(10)) { item in
                                breakdownRow(
                                    title: item.serviceName,
                                    subtitle: item.region,
                                    primaryValue: CurrencyFormatting.format(amount: item.netCost, currencyCode: item.currency),
                                    secondaryValue: abs(item.credits) > 0.0001 ? L10n.tr("billing.gcp_original_price", CurrencyFormatting.format(amount: item.grossCost, currencyCode: item.currency)) : nil,
                                    ratio: max(item.grossCost, abs(item.netCost)) / maxBasis,
                                    tint: CloudProvider.gcp.tintColor
                                )
                            }
                        }
                    }

                    Text(L10n.tr("billing.gcp_updated", summary.projectId, Self.timeFormatter.string(from: summary.fetchedAt)))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(OrbitStyle.muted)
                } else if billingViewModel.gcpErrorMessage == nil {
                    Text(L10n.tr("billing.gcp_tap_refresh"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
            } else {
                Text(L10n.tr("billing.gcp_vm_only_hint"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.62))
            }

            Divider().overlay(Color.white.opacity(0.08))

            syncButton(provider: .gcp, title: L10n.tr("billing.gcp_sync_btn"))
        }
    }

    // MARK: - 2. DigitalOcean

    private var digitalOceanSection: some View {
        CloudProviderCardShell(
            provider: .digitalOcean,
            isLoading: billingViewModel.isLoadingDO,
            canRefreshBilling: billingViewModel.isDigitalOceanConfigured,
            onRefreshBilling: { Task { await billingViewModel.refreshDigitalOceanBilling() } }
        ) {
            if let err = billingViewModel.doErrorMessage { errorBanner(err) }

            if let summary = billingViewModel.doSummary {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    BillingStatTile(
                        label: L10n.tr("billing.do_mtd_usage"),
                        value: CurrencyFormatting.format(amount: summary.monthToDateUsage, currencyCode: "USD"),
                        accent: CloudProvider.digitalOcean.tintColor
                    )
                    BillingStatTile(
                        label: summary.accountBalance < 0 ? L10n.tr("billing.do_credit_balance") : L10n.tr("billing.do_due_balance"),
                        value: CurrencyFormatting.format(amount: abs(summary.accountBalance), currencyCode: "USD"),
                        accent: summary.accountBalance < 0 ? Color.accentColor : .white
                    )
                }

                if !summary.recentHistory.isEmpty {
                    DisclosureGroup(isExpanded: $isDOHistoryExpanded) {
                        VStack(spacing: 6) {
                            ForEach(summary.recentHistory.prefix(6)) { item in
                                historyRow(description: item.description, date: item.date, amount: item.amount, currency: "USD")
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        Text(L10n.tr("billing.recent_history", summary.recentHistory.count))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .tint(.white.opacity(0.6))
                }

                Text(L10n.tr("billing.updated_at", Self.timeFormatter.string(from: summary.fetchedAt)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
            } else if billingViewModel.doErrorMessage == nil {
                Text(L10n.tr("billing.do_tap_refresh"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }

            Divider().overlay(Color.white.opacity(0.08))

            syncButton(provider: .digitalOcean, title: L10n.tr("billing.do_sync_btn"))
        }
    }

    // MARK: - 3. Vultr

    private var vultrSection: some View {
        CloudProviderCardShell(
            provider: .vultr,
            isLoading: billingViewModel.isLoadingVultr,
            canRefreshBilling: billingViewModel.isVultrConfigured,
            onRefreshBilling: { Task { await billingViewModel.refreshVultrBilling() } }
        ) {
            if let err = billingViewModel.vultrErrorMessage { errorBanner(err) }

            if let summary = billingViewModel.vultrSummary {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    BillingStatTile(
                        label: L10n.tr("billing.vultr_pending"),
                        value: CurrencyFormatting.format(amount: summary.pendingCharges, currencyCode: "USD"),
                        accent: CloudProvider.vultr.tintColor
                    )
                    BillingStatTile(
                        label: summary.balance < 0 ? L10n.tr("billing.do_credit_balance") : L10n.tr("billing.vultr_balance"),
                        value: CurrencyFormatting.format(amount: abs(summary.balance), currencyCode: "USD"),
                        accent: summary.balance < 0 ? Color.accentColor : .white
                    )
                }

                if !summary.recentHistory.isEmpty {
                    DisclosureGroup(isExpanded: $isVultrHistoryExpanded) {
                        VStack(spacing: 6) {
                            ForEach(summary.recentHistory.prefix(6)) { item in
                                historyRow(description: item.description, date: item.date, amount: item.amount, currency: "USD")
                            }
                        }
                        .padding(.top, 6)
                    } label: {
                        Text(L10n.tr("billing.recent_history", summary.recentHistory.count))
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .tint(.white.opacity(0.6))
                }

                Text(L10n.tr("billing.updated_at", Self.timeFormatter.string(from: summary.fetchedAt)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
            } else if billingViewModel.vultrErrorMessage == nil {
                Text(L10n.tr("billing.vultr_tap_refresh"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }

            Divider().overlay(Color.white.opacity(0.08))

            syncButton(provider: .vultr, title: L10n.tr("billing.vultr_sync_btn"))
        }
    }

    // MARK: - 4. AWS

    private var awsSection: some View {
        CloudProviderCardShell(
            provider: .aws,
            isLoading: billingViewModel.isLoadingAWS,
            canRefreshBilling: false,
            onRefreshBilling: {}
        ) {
            if let err = billingViewModel.awsErrorMessage { errorBanner(err) }

            if let summary = billingViewModel.awsSummary {
                BillingStatTile(
                    label: L10n.tr("billing.aws_period_label", summary.periodStart, summary.periodEnd),
                    value: CurrencyFormatting.format(amount: summary.totalCost, currencyCode: summary.currency),
                    accent: CloudProvider.aws.tintColor
                )

                if !summary.items.isEmpty {
                    let maxVal = max(summary.items.map(\.amount).max() ?? 1, 0.01)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("billing.aws_breakdown"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(OrbitStyle.muted)
                        ForEach(summary.items.prefix(8)) { item in
                            breakdownRow(
                                title: item.serviceName,
                                subtitle: nil,
                                primaryValue: CurrencyFormatting.format(amount: item.amount, currencyCode: item.currency),
                                secondaryValue: nil,
                                ratio: item.amount / maxVal,
                                tint: CloudProvider.aws.tintColor
                            )
                        }
                    }
                }

                Text(L10n.tr("billing.updated_at", Self.timeFormatter.string(from: summary.fetchedAt)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
            }

            Button {
                HapticService.impact(.light)
                Task { await billingViewModel.refreshAWSBilling() }
            } label: {
                HStack(spacing: 6) {
                    if billingViewModel.isLoadingAWS {
                        ProgressView().scaleEffect(0.75)
                    } else {
                        Image(systemName: "chart.bar.doc.horizontal")
                            .font(.system(size: 13, weight: .semibold))
                    }
                    Text(billingViewModel.isLoadingAWS ? L10n.tr("billing.aws_querying") : L10n.tr("billing.aws_manual_query"))
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                }
                .foregroundStyle(OrbitStyle.warning)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .frame(minHeight: 44)
                .background(OrbitStyle.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(billingViewModel.isLoadingAWS)

            Divider().overlay(Color.white.opacity(0.08))

            syncButton(provider: .aws, title: L10n.tr("billing.aws_sync_btn"))
        }
    }

    // MARK: - 5. Alibaba Cloud

    private var aliyunSection: some View {
        CloudProviderCardShell(
            provider: .aliyun,
            isLoading: billingViewModel.isLoadingAliyun,
            canRefreshBilling: billingViewModel.isAliyunConfigured,
            onRefreshBilling: { Task { await billingViewModel.refreshAliyunBilling() } }
        ) {
            if let err = billingViewModel.aliyunErrorMessage { errorBanner(err) }

            if let summary = billingViewModel.aliyunSummary {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    BillingStatTile(label: L10n.tr("billing.aliyun_payable"), value: CurrencyFormatting.format(amount: summary.monthTotalPretax, currencyCode: summary.currency), accent: CloudProvider.aliyun.tintColor)
                    BillingStatTile(label: L10n.tr("billing.aliyun_available"), value: CurrencyFormatting.format(amount: summary.availableBalance, currencyCode: summary.currency), accent: Color.accentColor)
                    BillingStatTile(label: L10n.tr("billing.aliyun_discount"), value: CurrencyFormatting.format(amount: summary.monthTotalDiscount, currencyCode: summary.currency), accent: .white)
                }

                if !summary.items.isEmpty {
                    let maxVal = max(summary.items.map(\.pretaxAmount).max() ?? 1, 0.01)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("billing.aliyun_breakdown", summary.billingCycle))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(OrbitStyle.muted)
                        ForEach(summary.items.prefix(8)) { item in
                            breakdownRow(
                                title: item.productName,
                                subtitle: nil,
                                primaryValue: CurrencyFormatting.format(amount: item.pretaxAmount, currencyCode: item.currency),
                                secondaryValue: item.discountAmount > 0.001 ? L10n.tr("billing.aliyun_discount_prefix", CurrencyFormatting.format(amount: item.discountAmount, currencyCode: item.currency)) : nil,
                                ratio: item.pretaxAmount / maxVal,
                                tint: CloudProvider.aliyun.tintColor
                            )
                        }
                    }
                }

                Text(L10n.tr("billing.updated_at", Self.timeFormatter.string(from: summary.fetchedAt)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
            } else if billingViewModel.aliyunErrorMessage == nil {
                Text(L10n.tr("billing.aliyun_tap_refresh"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }

            Divider().overlay(Color.white.opacity(0.08))

            syncButton(provider: .aliyun, title: L10n.tr("billing.aliyun_sync_btn"))
        }
    }

    // MARK: - 6. Microsoft Azure (Global & China / 21Vianet)

    private var azureSection: some View {
        CloudProviderCardShell(
            provider: .azure,
            isLoading: billingViewModel.isLoadingAzure,
            canRefreshBilling: billingViewModel.isAzureConfigured,
            onRefreshBilling: { Task { await billingViewModel.refreshAllAzureBilling() } }
        ) {
            if billingViewModel.isAzureGlobalConfigured {
                azureEnvironmentBlock(
                    environment: .global,
                    summary: billingViewModel.azureGlobalSummary,
                    errorMessage: billingViewModel.azureGlobalErrorMessage
                )
            }

            if billingViewModel.isAzureGlobalConfigured && billingViewModel.isAzureChinaConfigured {
                Divider().overlay(Color.white.opacity(0.08))
            }

            if billingViewModel.isAzureChinaConfigured {
                azureEnvironmentBlock(
                    environment: .china,
                    summary: billingViewModel.azureChinaSummary,
                    errorMessage: billingViewModel.azureChinaErrorMessage
                )
            }

            Divider().overlay(Color.white.opacity(0.08))

            syncButton(provider: .azure, title: L10n.tr("billing.azure_sync_btn"))
        }
    }

    @ViewBuilder
    private func azureEnvironmentBlock(
        environment: AzureCloudEnvironment,
        summary: AzureBillingSummary?,
        errorMessage: String?
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(environment.displayName)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(CloudProvider.azure.tintColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(CloudProvider.azure.tintColor.opacity(0.14), in: Capsule())
                Spacer()
                Text(environment.portalHost)
                    .font(.system(.caption2, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
            }

            if let err = errorMessage { errorBanner(err) }

            if let summary {
                BillingStatTile(
                    label: L10n.tr("billing.azure_mtd_label", summary.subscriptionCount),
                    value: CurrencyFormatting.format(amount: summary.totalCost, currencyCode: summary.currency),
                    accent: CloudProvider.azure.tintColor
                )

                if !summary.items.isEmpty {
                    let maxVal = max(summary.items.map(\.amount).max() ?? 1, 0.01)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L10n.tr("billing.azure_breakdown"))
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(OrbitStyle.muted)
                        ForEach(summary.items.prefix(8)) { item in
                            breakdownRow(
                                title: item.serviceName,
                                subtitle: nil,
                                primaryValue: CurrencyFormatting.format(amount: item.amount, currencyCode: item.currency),
                                secondaryValue: nil,
                                ratio: item.amount / maxVal,
                                tint: CloudProvider.azure.tintColor
                            )
                        }
                    }
                }

                Text(L10n.tr("billing.updated_at", Self.timeFormatter.string(from: summary.fetchedAt)))
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
            } else if errorMessage == nil {
                Text(L10n.tr("billing.azure_tap_refresh"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    // MARK: - 通用子视图

    private func syncButton(provider: CloudProvider, title: String) -> some View {
        let isThisSyncing = billingViewModel.syncingProvider == provider
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                Task {
                    if let preview = await billingViewModel.fetchInstancesPreview(
                        for: provider,
                        existingServers: orbitViewModel.servers
                    ) {
                        pendingSyncPreview = preview
                        isShowingSyncConfirm = true
                    }
                }
            } label: {
                HStack(spacing: 8) {
                    if isThisSyncing {
                        ProgressView().scaleEffect(0.78).tint(.white)
                    } else {
                        Image(systemName: "arrow.down.circle.fill")
                            .font(.system(size: 15, weight: .semibold))
                    }
                    Text(isThisSyncing ? L10n.tr("billing.syncing_provider", provider.displayName) : title)
                        .font(.system(size: 13, weight: .bold))
                    Spacer()
                }
            }
            .buttonStyle(OrbitButtonStyle(primary: false))
            .disabled(billingViewModel.syncingProvider != nil)

            if let syncErr = billingViewModel.syncErrorByProvider[provider] {
                errorBanner(syncErr)
            }
        }
    }

    private func breakdownRow(
        title: String,
        subtitle: String?,
        primaryValue: String,
        secondaryValue: String?,
        ratio: Double,
        tint: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    if let subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.5))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 1) {
                    Text(primaryValue)
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                    if let secondaryValue {
                        Text(secondaryValue)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            GeometryReader { proxy in
                let clamped = min(max(ratio, 0.04), 1.0)
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule().fill(tint.opacity(0.85)).frame(width: proxy.size.width * clamped)
                }
            }
            .frame(height: 4)
        }
        .padding(.vertical, 2)
    }

    private func historyRow(description: String, date: Date?, amount: Double, currency: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(description)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineLimit(1)
                if let date {
                    Text(Self.dateFormatter.string(from: date))
                        .font(.system(.caption, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            Spacer()
            Text(CurrencyFormatting.format(amount: amount, currencyCode: currency))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(amount < 0 ? Color.accentColor : .white)
        }
        .padding(.vertical, 2)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(OrbitStyle.critical)
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.98, green: 0.55, blue: 0.55))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(OrbitStyle.critical.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private static let dateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()
}

private struct CloudProviderCardShell<Content: View>: View {
    let provider: CloudProvider
    let isLoading: Bool
    let canRefreshBilling: Bool
    let onRefreshBilling: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                ProviderIcon(provider: provider, size: 40)
                Text(provider.displayName).font(.headline)
                Spacer()
                if canRefreshBilling {
                    Button {
                        HapticService.impact(.light)
                        onRefreshBilling()
                    } label: {
                        Group {
                            if isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .disabled(isLoading)
                    .accessibilityLabel(L10n.tr("common.refresh"))
                }
            }

            content
        }
        .orbitPanel()
    }
}

private struct BillingStatTile: View {
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.caption.weight(.medium))
                .foregroundStyle(OrbitStyle.muted)
                .fixedSize(horizontal: false, vertical: true)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
