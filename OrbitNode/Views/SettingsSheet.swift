import SwiftUI
import UIKit

struct SettingsSheet: View {
    @ObservedObject var viewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager

    @Environment(\.dismiss) private var dismiss
    @State private var importJSONText = ""
    @State private var importMode: ImportMode = .append
    @State private var importErrorMessage: String?
    @State private var pendingImportNodes: [ServerNode] = []
    @State private var isShowingImportConfirm = false
    @State private var isShowingClearSampleConfirm = false
    @State private var isPreviewExpanded = false
    @State private var isShowingBillingDashboard = false
    @State private var isShowingCloudCredentials = false
    @State private var isShowingAPIGuide = false

    private var accentCyan: Color {
        Color(red: 0.22, green: 0.74, blue: 0.97)
    }

    private var exportedJSON: String {
        viewModel.exportServersJSON()
    }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                Form {
                    // 0. 界面语言（支持跟随系统 / 简体中文 / English 即时切换）
                    Section {
                        Picker(L10n.tr("language.picker"), selection: $languageManager.language) {
                            Text("language.system").tag(AppLanguage.system)
                            Text(verbatim: "简体中文").tag(AppLanguage.zhHans)
                            Text(verbatim: "English").tag(AppLanguage.english)
                        }
                        .pickerStyle(.segmented)
                        .onChange(of: languageManager.language) { _, _ in
                            HapticService.selection()
                        }
                    } header: {
                        Text(L10n.tr("language.section"))
                    } footer: {
                        Text(L10n.tr("language.footer"))
                    }

                    // 1. 云账单与 API 接入
                    Section {
                        Button {
                            HapticService.impact(.light)
                            isShowingBillingDashboard = true
                        } label: {
                            HStack {
                                Label(L10n.tr("settings.cloud_dashboard"), systemImage: "creditcard.fill")
                                    .foregroundStyle(accentCyan)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            HapticService.impact(.light)
                            isShowingCloudCredentials = true
                        } label: {
                            HStack {
                                Label(L10n.tr("settings.cloud_credentials"), systemImage: "key.fill")
                                    .foregroundStyle(.white)
                                Spacer()
                                Text(configuredProvidersSummary)
                                    .font(.system(size: 12))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            HapticService.impact(.light)
                            isShowingAPIGuide = true
                        } label: {
                            HStack {
                                Label(L10n.tr("settings.cloud_guide"), systemImage: "book.pages.fill")
                                    .foregroundStyle(.white)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Button {
                            HapticService.impact(.light)
                            Task { await viewModel.relocateAllServersByIP() }
                        } label: {
                            HStack {
                                if viewModel.isRelocatingAll {
                                    ProgressView()
                                        .scaleEffect(0.8)
                                        .padding(.trailing, 4)
                                    Text(L10n.tr("settings.relocating_all"))
                                        .foregroundStyle(accentCyan)
                                } else {
                                    Label(L10n.tr("settings.relocate_all"), systemImage: "location.magnifyingglass")
                                        .foregroundStyle(.white)
                                }
                                Spacer()
                            }
                        }
                        .disabled(viewModel.isRelocatingAll || viewModel.servers.isEmpty)
                    } header: {
                        Text(L10n.tr("settings.section.cloud"))
                    } footer: {
                        Text(L10n.tr("settings.cloud_footer"))
                    }

                    // 2. JSON 导出
                    Section {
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
                                .foregroundStyle(accentCyan)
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
                            ScrollView(.horizontal, showsIndicators: true) {
                                Text(exportedJSON)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.82))
                                    .textSelection(.enabled)
                                    .padding(.vertical, 6)
                            }
                            .frame(maxHeight: 200)
                        }
                    } header: {
                        Text(L10n.tr("settings.section.export"))
                    } footer: {
                        Text(L10n.tr("settings.export_footer"))
                    }

                    // 3. JSON 批量导入
                    Section {
                        Picker(L10n.tr("settings.import_mode"), selection: $importMode) {
                            Text("settings.import_append").tag(ImportMode.append)
                            Text("settings.import_replace").tag(ImportMode.replace)
                        }
                        .pickerStyle(.segmented)
                        .id("import-mode-\(languageManager.effectiveLocale.identifier)")

                        HStack(spacing: 10) {
                            Button {
                                if let clipboard = UIPasteboard.general.string, !clipboard.isEmpty {
                                    importJSONText = clipboard
                                    importErrorMessage = nil
                                    HapticService.impact(.light)
                                    viewModel.showToast(L10n.tr("toast.pasted_clipboard"), icon: "clipboard.fill", tint: accentCyan)
                                } else {
                                    HapticService.notification(.warning)
                                    viewModel.showToast(L10n.tr("creds.toast.clipboard_empty"), icon: "exclamationmark.circle.fill", tint: .orange)
                                }
                            } label: {
                                Label(L10n.tr("settings.paste_clipboard"), systemImage: "doc.on.clipboard")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(accentCyan)

                            Button {
                                UIPasteboard.general.string = Self.aiTemplateJSON
                                HapticService.notification(.success)
                                viewModel.showToast(L10n.tr("toast.copied_ai_template"), icon: "sparkles", tint: accentCyan)
                            } label: {
                                Label(L10n.tr("settings.copy_ai_template"), systemImage: "sparkles")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .buttonStyle(.bordered)
                            .tint(.purple)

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
                                .font(.system(size: 12, design: .monospaced))
                                .frame(minHeight: 130)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                        }

                        if let importErrorMessage {
                            Label(importErrorMessage, systemImage: "xmark.octagon.fill")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(Color(red: 0.96, green: 0.35, blue: 0.38))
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
                        .tint(accentCyan)
                    } header: {
                        Text(L10n.tr("settings.section.import"))
                    } footer: {
                        Text(L10n.tr("settings.import_footer"))
                    }

                    // 4. 示例数据管理
                    Section(L10n.tr("settings.section.sample")) {
                        Button(role: .destructive) {
                            isShowingClearSampleConfirm = true
                        } label: {
                            HStack {
                                Label(L10n.tr("settings.clear_sample"), systemImage: "trash")
                                Spacer()
                                Text(viewModel.hasSampleServers ? L10n.tr("common.count_nodes", viewModel.sampleServerCount) : L10n.tr("settings.cleared"))
                                    .font(.system(size: 13, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .disabled(!viewModel.hasSampleServers)

                        Button {
                            viewModel.restoreSampleServers()
                        } label: {
                            Label(L10n.tr("settings.restore_sample"), systemImage: "globe.americas.fill")
                                .foregroundStyle(accentCyan)
                        }
                    }

                    // 5. 关于
                    Section(L10n.tr("settings.section.about")) {
                        HStack {
                            Text(L10n.tr("settings.version"))
                            Spacer()
                            Text("\(appMarketingVersion) · Kármán")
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

                if let toast = viewModel.toastItem {
                    ToastBannerView(item: toast)
                        .padding(.top, 10)
                        .padding(.horizontal, 18)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .zIndex(10)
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

    private var configuredProvidersSummary: String {
        let names = billingViewModel.configuredProviderNames
        return names.isEmpty ? L10n.tr("common.unconfigured") : names.joined(separator: " · ")
    }

    private var appMarketingVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.1"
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
