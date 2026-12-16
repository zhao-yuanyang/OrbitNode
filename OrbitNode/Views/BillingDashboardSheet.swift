import SwiftUI

struct BillingDashboardSheet: View {
    @ObservedObject var orbitViewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager

    @Environment(\.dismiss) private var dismiss
    @State private var isShowingCredentials = false
    @State private var isShowingAPIGuide = false
    @State private var isDOHistoryExpanded = false
    @State private var isVultrHistoryExpanded = false
    @State private var pendingSyncPreview: CloudNodeSyncPreview?
    @State private var isShowingSyncConfirm = false

    private var accentCyan: Color {
        Color(red: 0.22, green: 0.74, blue: 0.97)
    }

    private var orderedProviders: [CloudProvider] {
        let all: [CloudProvider] = [.gcp, .digitalOcean, .vultr, .aws, .aliyun]
        return all.sorted { lhs, rhs in
            let lReady = isConfigured(lhs)
            let rReady = isConfigured(rhs)
            if lReady != rReady { return lReady }
            return (all.firstIndex(of: lhs) ?? 0) < (all.firstIndex(of: rhs) ?? 0)
        }
    }

    private func isConfigured(_ provider: CloudProvider) -> Bool {
        switch provider {
        case .gcp: return billingViewModel.isGCPComputeConfigured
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
                        combinedHeroCard

                        ForEach(orderedProviders) { provider in
                            providerCard(for: provider)
                        }

                        localEstimateSection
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
            .navigationTitle(L10n.tr("billing.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        HapticService.impact(.light)
                        isShowingAPIGuide = true
                    } label: {
                        Label(L10n.tr("billing.api_guide_btn"), systemImage: "book.pages")
                            .font(.system(size: 13, weight: .semibold))
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button {
                        HapticService.impact(.light)
                        isShowingCredentials = true
                    } label: {
                        Image(systemName: "key.fill")
                    }
                    .accessibilityLabel(L10n.tr("billing.manage_keys_a11y"))

                    Button(L10n.tr("common.done")) {
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $isShowingCredentials) {
                CloudCredentialsSheet(billingViewModel: billingViewModel)
            }
            .sheet(isPresented: $isShowingAPIGuide) {
                CloudAPIGuideSheet()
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

    // MARK: - 顶部合并总览卡

    private var combinedHeroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.tr("billing.hero_title"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.65))

                    if billingViewModel.combinedMonthTotalsByCurrency.isEmpty {
                        Text(billingViewModel.hasAnyConfiguredProvider ? L10n.tr("billing.hero_ready_hint") : L10n.tr("billing.hero_empty_hint"))
                            .font(.system(size: 19, weight: .bold))
                            .foregroundStyle(.white.opacity(0.88))
                    } else {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(billingViewModel.combinedMonthTotalsByCurrency, id: \.currency) { item in
                                Text(CurrencyFormatting.format(amount: item.total, currencyCode: item.currency))
                                    .font(.system(size: 28, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                                    .foregroundStyle(.white)
                            }
                        }
                    }
                }

                Spacer()

                Button {
                    HapticService.impact(.medium)
                    Task { await billingViewModel.refreshAllFreeBilling() }
                } label: {
                    HStack(spacing: 5) {
                        if billingViewModel.isRefreshingAny {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(Color(red: 0.04, green: 0.07, blue: 0.12))
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 12, weight: .bold))
                        }
                        Text(billingViewModel.isRefreshingAny ? L10n.tr("billing.syncing") : L10n.tr("billing.refresh_btn"))
                            .font(.system(size: 12, weight: .bold))
                    }
                    .foregroundStyle(Color(red: 0.04, green: 0.07, blue: 0.12))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(accentCyan, in: Capsule())
                }
                .disabled(billingViewModel.isRefreshingAny || !billingViewModel.hasAnyFreeRefreshBillingProvider)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    statusPill("GCP", isReady: billingViewModel.isGCPComputeConfigured, color: CloudProvider.gcp.tintColor)
                    statusPill("DO", isReady: billingViewModel.isDigitalOceanConfigured, color: CloudProvider.digitalOcean.tintColor)
                    statusPill("Vultr", isReady: billingViewModel.isVultrConfigured, color: CloudProvider.vultr.tintColor)
                    statusPill("AWS", isReady: billingViewModel.isAWSConfigured, color: CloudProvider.aws.tintColor)
                    statusPill(CloudProvider.aliyun.shortCode, isReady: billingViewModel.isAliyunConfigured, color: CloudProvider.aliyun.tintColor)
                }
            }

            HStack {
                Text(L10n.tr("billing.hero_subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(.white.opacity(0.5))
                Spacer()
                Button(L10n.tr("billing.manage_keys")) {
                    HapticService.impact(.light)
                    isShowingCredentials = true
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accentCyan)
            }
        }
        .padding(16)
        .background(
            LinearGradient(
                colors: [
                    Color(red: 0.06, green: 0.14, blue: 0.26).opacity(0.92),
                    Color(red: 0.05, green: 0.08, blue: 0.14).opacity(0.95)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(accentCyan.opacity(0.32), lineWidth: 1)
        )
    }

    private func statusPill(_ title: String, isReady: Bool, color: Color) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(isReady ? color : Color.white.opacity(0.28))
                .frame(width: 6, height: 6)
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isReady ? .white : .white.opacity(0.45))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Color.white.opacity(0.08), in: Capsule())
    }

    @ViewBuilder
    private func providerCard(for provider: CloudProvider) -> some View {
        switch provider {
        case .gcp: gcpSection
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
            if !billingViewModel.isGCPComputeConfigured {
                unconfiguredPrompt(
                    message: L10n.tr("billing.gcp_unconfigured"),
                    buttonTitle: L10n.tr("billing.gcp_connect")
                )
            } else {
                if let err = billingViewModel.gcpErrorMessage { errorBanner(err) }

                if billingViewModel.isGCPBillingConfigured {
                    if let summary = billingViewModel.gcpSummary {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            BillingStatTile(label: L10n.tr("billing.gcp_net_payable"), value: CurrencyFormatting.format(amount: summary.netCost, currencyCode: summary.currency), accent: CloudProvider.gcp.tintColor)
                            BillingStatTile(label: L10n.tr("billing.gcp_gross"), value: CurrencyFormatting.format(amount: summary.grossCost, currencyCode: summary.currency), accent: .white)
                            BillingStatTile(label: L10n.tr("billing.gcp_credits"), value: CurrencyFormatting.format(amount: summary.creditsTotal, currencyCode: summary.currency), accent: Color(red: 0.13, green: 0.80, blue: 0.45))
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
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.4))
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
    }

    // MARK: - 2. DigitalOcean

    private var digitalOceanSection: some View {
        CloudProviderCardShell(
            provider: .digitalOcean,
            isLoading: billingViewModel.isLoadingDO,
            canRefreshBilling: billingViewModel.isDigitalOceanConfigured,
            onRefreshBilling: { Task { await billingViewModel.refreshDigitalOceanBilling() } }
        ) {
            if !billingViewModel.isDigitalOceanConfigured {
                unconfiguredPrompt(
                    message: L10n.tr("billing.do_unconfigured"),
                    buttonTitle: L10n.tr("billing.do_connect")
                )
            } else {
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
                            accent: summary.accountBalance < 0 ? Color(red: 0.13, green: 0.80, blue: 0.45) : .white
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
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                } else if billingViewModel.doErrorMessage == nil {
                    Text(L10n.tr("billing.do_tap_refresh"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Divider().overlay(Color.white.opacity(0.08))

                syncButton(provider: .digitalOcean, title: L10n.tr("billing.do_sync_btn"))
            }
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
            if !billingViewModel.isVultrConfigured {
                unconfiguredPrompt(
                    message: L10n.tr("billing.vultr_unconfigured"),
                    buttonTitle: L10n.tr("billing.vultr_connect")
                )
            } else {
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
                            accent: summary.balance < 0 ? Color(red: 0.13, green: 0.80, blue: 0.45) : .white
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
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                } else if billingViewModel.vultrErrorMessage == nil {
                    Text(L10n.tr("billing.vultr_tap_refresh"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Divider().overlay(Color.white.opacity(0.08))

                syncButton(provider: .vultr, title: L10n.tr("billing.vultr_sync_btn"))
            }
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
            if !billingViewModel.isAWSConfigured {
                unconfiguredPrompt(
                    message: L10n.tr("billing.aws_unconfigured"),
                    buttonTitle: L10n.tr("billing.aws_connect")
                )
            } else {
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
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.55))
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
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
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
                    .foregroundStyle(Color(red: 0.98, green: 0.68, blue: 0.18))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color(red: 0.98, green: 0.68, blue: 0.18).opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(billingViewModel.isLoadingAWS)

                Divider().overlay(Color.white.opacity(0.08))

                syncButton(provider: .aws, title: L10n.tr("billing.aws_sync_btn"))
            }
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
            if !billingViewModel.isAliyunConfigured {
                unconfiguredPrompt(
                    message: L10n.tr("billing.aliyun_unconfigured"),
                    buttonTitle: L10n.tr("billing.aliyun_connect")
                )
            } else {
                if let err = billingViewModel.aliyunErrorMessage { errorBanner(err) }

                if let summary = billingViewModel.aliyunSummary {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                        BillingStatTile(label: L10n.tr("billing.aliyun_payable"), value: CurrencyFormatting.format(amount: summary.monthTotalPretax, currencyCode: summary.currency), accent: CloudProvider.aliyun.tintColor)
                        BillingStatTile(label: L10n.tr("billing.aliyun_available"), value: CurrencyFormatting.format(amount: summary.availableBalance, currencyCode: summary.currency), accent: Color(red: 0.13, green: 0.80, blue: 0.45))
                        BillingStatTile(label: L10n.tr("billing.aliyun_discount"), value: CurrencyFormatting.format(amount: summary.monthTotalDiscount, currencyCode: summary.currency), accent: .white)
                    }

                    if !summary.items.isEmpty {
                        let maxVal = max(summary.items.map(\.pretaxAmount).max() ?? 1, 0.01)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(L10n.tr("billing.aliyun_breakdown", summary.billingCycle))
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.55))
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
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.4))
                } else if billingViewModel.aliyunErrorMessage == nil {
                    Text(L10n.tr("billing.aliyun_tap_refresh"))
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }

                Divider().overlay(Color.white.opacity(0.08))

                syncButton(provider: .aliyun, title: L10n.tr("billing.aliyun_sync_btn"))
            }
        }
    }

    // MARK: - 本地估算对照卡

    private var localEstimateSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(L10n.tr("billing.local_estimate_title"), systemImage: "globe.americas.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.7))
                Spacer()
                Text(L10n.tr("common.count_nodes", orbitViewModel.totalCount))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }

            if orbitViewModel.estimatedLocalMonthlySpendByCurrency.isEmpty {
                Text(L10n.tr("billing.local_estimate_empty"))
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            } else {
                HStack(spacing: 10) {
                    ForEach(orbitViewModel.estimatedLocalMonthlySpendByCurrency, id: \.currency) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.currency.rawValue)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(.white.opacity(0.5))
                            Text(String(format: "%@%.2f%@", item.currency.symbol, item.total, BillingCycle.monthly.unitSuffix))
                                .font(.system(size: 15, weight: .bold, design: .monospaced))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    Spacer()
                }
            }
        }
        .padding(14)
        .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.09), lineWidth: 0.8)
        )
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
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(provider.tintColor.opacity(0.22), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(provider.tintColor.opacity(0.52), lineWidth: 0.9)
                )
            }
            .buttonStyle(.plain)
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
                            .font(.system(size: 10, design: .monospaced))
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
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(Color(red: 0.13, green: 0.80, blue: 0.45))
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
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }
            }
            Spacer()
            Text(CurrencyFormatting.format(amount: amount, currencyCode: currency))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(amount < 0 ? Color(red: 0.13, green: 0.80, blue: 0.45) : .white)
        }
        .padding(.vertical, 2)
    }

    private func unconfiguredPrompt(message: String, buttonTitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.68))
                .lineSpacing(3)

            HStack(spacing: 10) {
                Button(buttonTitle) {
                    HapticService.impact(.light)
                    isShowingCredentials = true
                }
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(Color(red: 0.04, green: 0.07, blue: 0.12))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(accentCyan, in: Capsule())

                Button(L10n.tr("billing.view_guide")) {
                    HapticService.impact(.light)
                    isShowingAPIGuide = true
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accentCyan)
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.96, green: 0.35, blue: 0.38))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Color(red: 0.98, green: 0.55, blue: 0.55))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(red: 0.96, green: 0.35, blue: 0.38).opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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
                ProviderBadgeView(provider: provider)
                Spacer()
                if canRefreshBilling {
                    Button {
                        HapticService.impact(.light)
                        onRefreshBilling()
                    } label: {
                        if isLoading {
                            ProgressView().scaleEffect(0.75)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .disabled(isLoading)
                }
            }

            content
        }
        .padding(15)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.85)
        )
    }
}

private struct BillingStatTile: View {
    let label: String
    let value: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1)
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .foregroundStyle(accent)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
