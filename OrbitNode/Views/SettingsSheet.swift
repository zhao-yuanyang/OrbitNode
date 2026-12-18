import SwiftUI
import UIKit

struct SettingsSheet: View {
    @ObservedObject var viewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager

    @Environment(\.dismiss) private var dismiss
    @State private var isShowingClearSampleConfirm = false
    @State private var isShowingBillingDashboard = false
    @State private var isShowingCloudCredentials = false
    @State private var isShowingAPIGuide = false

    var body: some View {
        NavigationStack {
            Form {
                OrbitFormSection(title: L10n.tr("language.section"), icon: "globe") {
                    // 让系统原地更新标题，保留分段控件正在进行的玻璃滑块动画。
                    Picker(L10n.tr("language.picker"), selection: $languageManager.language) {
                        Text("language.system").tag(AppLanguage.system)
                        Text(verbatim: AppLanguage.zhHans.displayName).tag(AppLanguage.zhHans)
                        Text(verbatim: AppLanguage.english.displayName).tag(AppLanguage.english)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityHint(L10n.tr("language.footer"))
                    .onChange(of: languageManager.language) { _, _ in HapticService.selection() }
                }

                OrbitFormSection(title: L10n.tr("location.section"), icon: "location",
                                 footer: L10n.tr("location.footer")) {
                    Picker(L10n.tr("location.mode_picker"), selection: userLocationModeBinding) {
                        Text("location.mode.off").tag(UserLocationMode.off)
                        Text("location.mode.gps").tag(UserLocationMode.deviceGPS)
                        Text("location.mode.ip").tag(UserLocationMode.localIP)
                    }
                    .pickerStyle(.segmented)

                    if let snapshot = viewModel.userLocation, viewModel.userLocationMode != .off {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Image(systemName: snapshot.source.symbolName)
                                    .foregroundStyle(UserLocationAnnotationView.beaconBlue)
                                Text(snapshot.localizedRegionName)
                                    .font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(snapshot.source.badgeText)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(UserLocationAnnotationView.beaconBlue)
                            }
                            HStack(spacing: 8) {
                                Text(snapshot.formattedCoordinate)
                                if let ip = snapshot.ipAddress, !ip.isEmpty {
                                    Text(verbatim: "·")
                                    Text(ip)
                                }
                            }
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(OrbitStyle.muted)
                        }
                        .padding(.vertical, 2)
                    }

                    if let err = viewModel.userLocationError, viewModel.userLocationMode != .off {
                        VStack(alignment: .leading, spacing: 8) {
                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote)
                                .foregroundStyle(OrbitStyle.warning)
                            if viewModel.isUserLocationPermissionDenied {
                                HStack(spacing: 12) {
                                    Button(L10n.tr("location.switch_to_ip")) {
                                        HapticService.selection()
                                        viewModel.setUserLocationMode(.localIP)
                                    }
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                    .buttonStyle(.borderless)

                                    if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                                        Button(L10n.tr("location.open_settings")) {
                                            UIApplication.shared.open(settingsURL)
                                        }
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(OrbitStyle.muted)
                                        .buttonStyle(.borderless)
                                    }
                                }
                            }
                        }
                    }

                    if viewModel.userLocationMode != .off {
                        Button {
                            HapticService.impact(.light)
                            Task { await viewModel.refreshUserLocation(focusOnGlobe: false) }
                        } label: {
                            HStack {
                                Label(
                                    L10n.tr(viewModel.isLocatingUser ? "location.locating" : "location.refresh_btn"),
                                    systemImage: "arrow.clockwise"
                                )
                                Spacer()
                                if viewModel.isLocatingUser { ProgressView().controlSize(.small) }
                            }
                        }
                        .disabled(viewModel.isLocatingUser)
                    }
                }
                OrbitFormSection(title: L10n.tr("settings.section.cloud"), icon: "cloud",
                                 footer: L10n.tr("settings.cloud_footer")) {
                    settingsLink("settings.cloud_dashboard", icon: "creditcard") {
                        isShowingBillingDashboard = true
                    }
                    settingsLink("settings.cloud_credentials", icon: "key", detail: configuredProvidersSummary) {
                        isShowingCloudCredentials = true
                    }
                    settingsLink("settings.cloud_guide", icon: "book") {
                        isShowingAPIGuide = true
                    }
                }

                OrbitFormSection(title: L10n.tr("settings.nodes"), icon: "server.rack") {
                    NavigationLink {
                        ServerBackupView(viewModel: viewModel)
                    } label: {
                        LabeledContent {
                            Text(L10n.tr("common.count_nodes", viewModel.totalCount))
                                .font(.footnote.monospacedDigit())
                        } label: {
                            Label(L10n.tr("settings.backup"), systemImage: "arrow.up.arrow.down")
                        }
                    }
                    Button {
                        HapticService.impact(.light)
                        Task { await viewModel.relocateAllServersByIP() }
                    } label: {
                        HStack {
                            Label(L10n.tr(viewModel.isRelocatingAll ? "settings.relocating_all" : "settings.relocate_all"),
                                  systemImage: "location.magnifyingglass")
                            Spacer()
                            if viewModel.isRelocatingAll { ProgressView().controlSize(.small) }
                        }
                    }
                    .disabled(viewModel.isRelocatingAll || viewModel.servers.isEmpty)
                }

                OrbitFormSection(title: L10n.tr("settings.section.sample"), icon: "square.stack.3d.up") {
                    Button(role: .destructive) {
                        isShowingClearSampleConfirm = true
                    } label: {
                        HStack {
                            Label(L10n.tr("settings.clear_sample"), systemImage: "trash")
                                .foregroundStyle(OrbitStyle.critical)
                            Spacer()
                            Text(viewModel.hasSampleServers ? L10n.tr("common.count_nodes", viewModel.sampleServerCount) : L10n.tr("settings.cleared"))
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(OrbitStyle.muted)
                        }
                    }
                    .disabled(!viewModel.hasSampleServers)

                    Button {
                        viewModel.restoreSampleServers()
                    } label: {
                        Label(L10n.tr("settings.restore_sample"), systemImage: "globe.americas.fill")
                            .foregroundStyle(Color.accentColor)
                    }
                }

                OrbitFormSection(title: L10n.tr("settings.section.about"), icon: "info.circle") {
                    HStack {
                        OrbitMark(size: 30)
                        Text(L10n.tr("settings.version"))
                        Spacer()
                        Text("\(appMarketingVersion) · Perigee")
                            .font(.system(.body, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text(L10n.tr("settings.probe_method"))
                        Spacer()
                        Text(L10n.tr("settings.probe_method_value"))
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text(L10n.tr("settings.storage_method"))
                        Spacer()
                        Text(L10n.tr("settings.storage_method_value"))
                            .font(.system(size: 13))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .orbitForm()
            .overlay(alignment: .top) {
                if let toast = viewModel.toastItem {
                    ToastBannerView(item: toast).padding(.horizontal, 18)
                }
            }
            .navigationTitle(L10n.tr("settings.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done")) {
                        dismiss()
                    }
                }
            }
            .alert(L10n.tr("settings.confirm_clear_sample_title"), isPresented: $isShowingClearSampleConfirm) {
                Button(L10n.tr("common.cancel"), role: .cancel) {}
                Button(L10n.tr("common.clear"), role: .destructive) {
                    viewModel.clearSampleServers()
                }
            } message: {
                Text(L10n.tr("settings.confirm_clear_sample_msg"))
            }
            .sheet(isPresented: $isShowingBillingDashboard) {
                BillingDashboardSheet(
                    orbitViewModel: viewModel,
                    billingViewModel: billingViewModel
                )
            }
            .sheet(isPresented: $isShowingCloudCredentials) {
                CloudCredentialsSheet(billingViewModel: billingViewModel)
            }
            .sheet(isPresented: $isShowingAPIGuide) {
                CloudAPIGuideSheet()
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    private var userLocationModeBinding: Binding<UserLocationMode> {
        Binding(
            get: { viewModel.userLocationMode },
            set: { newMode in
                guard newMode != viewModel.userLocationMode else { return }
                HapticService.selection()
                viewModel.setUserLocationMode(newMode)
            }
        )
    }

    private var configuredProvidersSummary: String {
        let names = billingViewModel.configuredProviderNames
        return names.isEmpty ? L10n.tr("common.unconfigured") : names.joined(separator: " · ")
    }

    private var appMarketingVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.1.1"
    }

    private func settingsLink(_ key: String, icon: String, detail: String? = nil, action: @escaping () -> Void) -> some View {
        Button {
            HapticService.impact(.light)
            action()
        } label: {
            HStack(spacing: 10) {
                Label(L10n.tr(key), systemImage: icon)
                    .foregroundStyle(.white)
                Spacer(minLength: 0)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(OrbitStyle.muted)
                }
                Image(systemName: "chevron.right").font(.caption.bold()).foregroundStyle(OrbitStyle.muted)
            }
        }
    }
}

private struct ServerBackupView: View {
    @ObservedObject var viewModel: OrbitViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var importJSONText = ""
    @State private var importMode: ImportMode = .append
    @State private var importErrorMessage: String?
    @State private var pendingImportNodes: [ServerNode] = []
    @State private var isShowingImportConfirm = false
    @State private var isPreviewExpanded = false

    private var exportedJSON: String { viewModel.exportServersJSON() }

    var body: some View {
        Form {
            OrbitFormSection(title: L10n.tr("settings.section.export"), icon: "square.and.arrow.up",
                             footer: L10n.tr("settings.export_footer")) {
                HStack {
                    Label(L10n.tr("settings.saved_nodes"), systemImage: "server.rack")
                    Spacer()
                    Text(L10n.tr("common.count_nodes", viewModel.totalCount))
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }

                Button {
                    viewModel.copyExportedJSON()
                } label: {
                    Label(L10n.tr("settings.copy_all_json"), systemImage: "doc.on.doc.fill")
                        .foregroundStyle(Color.accentColor)
                }

                ShareLink(
                    item: exportedJSON,
                    subject: Text(L10n.tr("settings.share_subject")),
                    message: Text(L10n.tr("settings.share_message"))
                ) {
                    Label(L10n.tr("settings.share_json"), systemImage: "square.and.arrow.up")
                        .foregroundStyle(.white)
                }

                DisclosureGroup(L10n.tr("settings.preview_json"), isExpanded: $isPreviewExpanded) {
                    ScrollView([.horizontal, .vertical], showsIndicators: true) {
                        Text(exportedJSON)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.82))
                            .textSelection(.enabled)
                            .padding(.vertical, 6)
                    }
                    .frame(maxHeight: 200)
                }
            }

            OrbitFormSection(title: L10n.tr("settings.section.import"), icon: "square.and.arrow.down",
                             footer: L10n.tr("settings.import_footer")) {
                Picker(L10n.tr("settings.import_mode"), selection: $importMode) {
                    Text(L10n.tr("settings.import_append")).tag(ImportMode.append)
                    Text(L10n.tr("settings.import_replace")).tag(ImportMode.replace)
                }
                .pickerStyle(.segmented)
                .id("import-mode-\(languageManager.effectiveLocale.identifier)")

                HStack(spacing: 10) {
                    Button {
                        if let clipboard = UIPasteboard.general.string, !clipboard.isEmpty {
                            importJSONText = clipboard
                            importErrorMessage = nil
                            HapticService.impact(.light)
                            viewModel.showToast(L10n.tr("toast.pasted_clipboard"), icon: "clipboard.fill", tint: Color.accentColor)
                        } else {
                            HapticService.notification(.warning)
                            viewModel.showToast(L10n.tr("creds.toast.clipboard_empty"), icon: "exclamationmark.circle.fill", tint: .orange)
                        }
                    } label: {
                        Label(L10n.tr("settings.paste_clipboard"), systemImage: "doc.on.clipboard")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.accentColor)

                    Button {
                        UIPasteboard.general.string = Self.aiTemplateJSON
                        HapticService.notification(.success)
                        viewModel.showToast(L10n.tr("toast.copied_ai_template"), icon: "sparkles", tint: Color.accentColor)
                    } label: {
                        Label(L10n.tr("settings.copy_ai_template"), systemImage: "sparkles")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(OrbitStyle.muted)

                    Spacer()

                    if !importJSONText.isEmpty {
                        Button(L10n.tr("common.clear"), role: .destructive) {
                            importJSONText = ""
                            importErrorMessage = nil
                        }
                        .font(.system(size: 12, weight: .medium))
                    }
                }

                ZStack(alignment: .topLeading) {
                    if importJSONText.isEmpty {
                        Text(L10n.tr("settings.import_placeholder"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.32))
                            .padding(.top, 8)
                            .padding(.leading, 4)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: $importJSONText)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minHeight: 130)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                if let importErrorMessage {
                    Label(importErrorMessage, systemImage: "xmark.octagon.fill")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(OrbitStyle.critical)
                }

                Button {
                    validateAndPrepareImport()
                } label: {
                    HStack {
                        Spacer()
                        Label(L10n.tr("settings.validate_import"), systemImage: "square.and.arrow.down.fill")
                            .font(.system(size: 14, weight: .bold))
                        Spacer()
                    }
                }
                .buttonStyle(OrbitButtonStyle())
                .disabled(importJSONText.isEmpty)
            }

        }
        .orbitForm()
        .navigationTitle(L10n.tr("settings.backup"))
        .overlay(alignment: .top) {
            if let toast = viewModel.toastItem {
                ToastBannerView(item: toast).padding(.horizontal, 18)
            }
        }
        .alert(L10n.tr("settings.confirm_import_title", pendingImportNodes.count), isPresented: $isShowingImportConfirm) {
            Button(L10n.tr("common.cancel"), role: .cancel) {}
            Button(importMode == .replace ? L10n.tr("settings.confirm_import_replace") : L10n.tr("settings.confirm_import_append")) {
                viewModel.applyImportedServers(pendingImportNodes, mode: importMode)
                importJSONText = ""
                importErrorMessage = nil
                pendingImportNodes = []
            }
        } message: {
            let separator = L10n.isEnglish ? ", " : "、"
            let previewNames = pendingImportNodes.prefix(4).map(\.name).joined(separator: separator)
            let suffix = pendingImportNodes.count > 4 ? L10n.tr("settings.confirm_import_more", pendingImportNodes.count) : ""
            let modeTip = importMode == .replace ? L10n.tr("settings.confirm_import_replace_tip") : L10n.tr("settings.confirm_import_append_tip")
            Text(L10n.tr("settings.confirm_import_body", modeTip, previewNames, suffix))
        }
    }

    private func validateAndPrepareImport() {
        switch viewModel.previewImportJSON(importJSONText) {
        case .success(let nodes):
            importErrorMessage = nil
            pendingImportNodes = nodes
            HapticService.impact(.light)
            isShowingImportConfirm = true
        case .failure(let error):
            HapticService.notification(.error)
            importErrorMessage = error.localizedDescription
        }
    }

    private static let aiTemplateJSON = """
    [
      {
        "name": "Tokyo Edge",
        "provider": "Vultr",
        "regionName": "Tokyo, Japan",
        "latitude": 35.6762,
        "longitude": 139.6503,
        "ipAddress": "203.0.113.10",
        "port": 22,
        "cpuCores": 2,
        "memoryGB": 2,
        "diskGB": 55,
        "monthlyTrafficGB": 2000,
        "price": 6,
        "currency": "USD",
        "billingCycle": "monthly",
        "renewalDate": "2027-01-15",
        "notes": "Personal blog and Docker services"
      }
    ]
    """
}
