import SwiftUI

struct ServerEditorSheet: View {
    @StateObject var viewModel: ServerFormViewModel
    var billingViewModel: CloudBillingViewModel? = nil
    let onSave: (ServerNode) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var isShowingRegionPicker = false
    @State private var isShowingValidationAlert = false
    @State private var credentialsProvider: CloudProvider?

    private let quickPorts = [22, 443, 80, 8080]
    private let quickMemoryOptions = ["1", "2", "4", "8", "16"]

    var body: some View {
        NavigationStack {
            Form {
                if let error = viewModel.validationMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(OrbitStyle.warning)
                    }
                }

                if let billingViewModel {
                    OrbitFormSection(
                        title: L10n.tr("editor.section.cloud_sync"),
                        icon: "icloud.and.arrow.down",
                        footer: L10n.tr("editor.cloud_sync_footer")
                    ) {
                        EditorCloudSyncRow(billingViewModel: billingViewModel) {
                            HapticService.selection()
                            credentialsProvider = viewModel.provider
                        }
                    }
                }

                OrbitFormSection(
                    title: L10n.tr(billingViewModel != nil ? "editor.section.manual_basic" : "editor.section.basic"),
                    icon: "server.rack"
                ) {
                    HStack(spacing: 12) {
                        ProviderIcon(provider: viewModel.provider, size: 46)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(L10n.tr("editor.name"))
                                .font(.caption)
                                .foregroundStyle(OrbitStyle.muted)
                            TextField(L10n.tr("editor.name_placeholder"), text: $viewModel.name)
                                .accessibilityLabel(L10n.tr("editor.name"))
                                .textInputAutocapitalization(.words)
                                .font(.headline)
                        }
                    }
                    .padding(.vertical, 6)
                    Picker(L10n.tr("editor.provider"), selection: $viewModel.provider) {
                        ForEach(CloudProvider.allCases) { provider in
                            Label(provider.displayName, systemImage: provider.symbolName).tag(provider)
                        }
                    }
                }

                OrbitFormSection(title: L10n.tr("editor.section.network"), icon: "waveform.path.ecg") {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.tr("editor.address"))
                            .font(.caption)
                            .foregroundStyle(OrbitStyle.muted)
                        TextField(L10n.tr("editor.ip_placeholder"), text: $viewModel.ipAddress)
                            .accessibilityLabel(L10n.tr("editor.address"))
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .font(.system(.body, design: .monospaced))
                    }
                    .padding(.vertical, 4)

                    HStack {
                        Text(L10n.tr("editor.port"))
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField("22", text: $viewModel.portText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }

                    QuickValues(title: L10n.tr("editor.quick_ports"), options: quickPorts.map(String.init),
                                value: $viewModel.portText)
                }

                OrbitFormSection(title: L10n.tr("editor.section.coords"), icon: "mappin.and.ellipse",
                                 footer: L10n.tr("editor.coords_footer")) {
                    Button {
                        Task { await viewModel.locateFromIPAddress() }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isLocatingByIP {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(Color.accentColor)
                            } else {
                                Image(systemName: "location.magnifyingglass")
                                    .foregroundStyle(Color.accentColor)
                            }
                            Text(viewModel.isLocatingByIP ? L10n.tr("editor.locating_by_ip") : L10n.tr("editor.locate_by_ip"))
                                .fontWeight(.semibold)
                                .foregroundStyle(Color.accentColor)
                            Spacer()
                        }
                    }
                    .disabled(viewModel.isLocatingByIP)

                    if let status = viewModel.geoStatusMessage {
                        Label(status, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color.accentColor)
                    }

                    if let err = viewModel.geoErrorMessage {
                        Label(err, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(OrbitStyle.critical)
                    }

                    TextField(L10n.tr("editor.region_placeholder"), text: $viewModel.regionName)

                    coordinateInput("editor.latitude", text: $viewModel.latitudeText)
                    coordinateInput("editor.longitude", text: $viewModel.longitudeText)

                    Button {
                        HapticService.impact(.light)
                        isShowingRegionPicker = true
                    } label: {
                        HStack {
                            Label(L10n.tr("editor.pick_preset"), systemImage: "globe.asia.australia.fill")
                                .foregroundStyle(.white.opacity(0.8))
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                OrbitFormSection(title: L10n.tr("editor.section.hardware"), icon: "cpu") {
                    Stepper(value: $viewModel.cpuCores, in: 1...128) {
                        HStack {
                            Text(L10n.tr("editor.cpu_cores"))
                            Spacer()
                            Text(L10n.tr("detail.cpu_value", viewModel.cpuCores))
                                .font(.system(.body, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }

                    HStack {
                        Text(L10n.tr("editor.memory_gb"))
                        Spacer()
                        TextField("2", text: $viewModel.memoryGBText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }

                    QuickValues(title: L10n.tr("editor.quick_memory"), options: quickMemoryOptions,
                                suffix: "G", value: $viewModel.memoryGBText)

                    HStack {
                        Text(L10n.tr("editor.disk_gb"))
                        Spacer()
                        TextField("40", text: $viewModel.diskGBText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }

                    Toggle(L10n.tr("editor.toggle_traffic"), isOn: $viewModel.hasTrafficLimit)

                    if viewModel.hasTrafficLimit {
                        HStack {
                            Text(L10n.tr("editor.traffic_gb"))
                            Spacer()
                            TextField("1000", text: $viewModel.monthlyTrafficGBText)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(.body, design: .monospaced))
                        }
                    }
                }

                OrbitFormSection(title: L10n.tr("editor.section.billing"), icon: "creditcard") {
                    Picker(L10n.tr("editor.billing_cycle"), selection: $viewModel.billingCycle) {
                        ForEach(BillingCycle.allCases) { cycle in
                            Text(cycle.displayName).tag(cycle)
                        }
                    }

                    if viewModel.billingCycle != .freeTier {
                        Picker(L10n.tr("editor.currency"), selection: $viewModel.currency) {
                            ForEach(BillingCurrency.allCases) { currency in
                                Text(currency.displayLabel).tag(currency)
                            }
                        }

                        HStack {
                            Text(L10n.tr("editor.price_format", viewModel.currency.symbol))
                            Spacer()
                            TextField("5", text: $viewModel.priceText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(.body, design: .monospaced))
                        }
                    }

                    Toggle(L10n.tr("editor.toggle_renewal"), isOn: $viewModel.hasRenewalDate)

                    if viewModel.hasRenewalDate {
                        DatePicker(
                            L10n.tr("editor.renewal_date"),
                            selection: $viewModel.renewalDate,
                            displayedComponents: .date
                        )
                    }
                }

                OrbitFormSection(title: L10n.tr("editor.section.notes"), icon: "note.text") {
                    TextEditor(text: $viewModel.notes)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 96)
                }
            }
            .orbitForm()
            .navigationTitle(viewModel.isEditing ? L10n.tr("editor.title_edit") : L10n.tr("editor.title_add"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel")) {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(viewModel.isLocatingByIP ? L10n.tr("editor.locating_btn") : L10n.tr("common.save")) {
                        Task { await attemptSave() }
                    }
                    .fontWeight(.bold)
                    .disabled(viewModel.isLocatingByIP)
                }
            }
            .sheet(isPresented: $isShowingRegionPicker) {
                RegionPickerSheet { preset in
                    viewModel.applyPreset(preset)
                }
            }
            .sheet(item: $credentialsProvider) { provider in
                if let billingViewModel {
                    CloudCredentialsSheet(billingViewModel: billingViewModel, initialProvider: provider)
                }
            }
            .alert(L10n.tr("editor.alert_invalid_title"), isPresented: $isShowingValidationAlert) {
                Button(L10n.tr("common.ok"), role: .cancel) {}
            } message: {
                Text(viewModel.validationMessage ?? L10n.tr("editor.alert_invalid_fallback"))
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    private func coordinateInput(_ key: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(L10n.tr(key))
                .font(.caption)
                .foregroundStyle(OrbitStyle.muted)
            TextField(L10n.tr("editor.coord_placeholder"), text: text)
                .accessibilityLabel(L10n.tr(key))
                .keyboardType(.numbersAndPunctuation)
                .font(.system(.body, design: .monospaced))
        }
        .padding(.vertical, 4)
    }

    private func attemptSave() async {
        if !viewModel.hasCoordinatesFilled,
           !viewModel.ipAddress.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let located = await viewModel.locateFromIPAddress()
            if !located {
                viewModel.validationMessage = viewModel.geoErrorMessage ?? L10n.tr("editor.geo_fallback_error")
                isShowingValidationAlert = true
                return
            }
        }

        switch viewModel.buildServerNode() {
        case .success(let node):
            viewModel.validationMessage = nil
            onSave(node)
            dismiss()
        case .failure(let error):
            HapticService.notification(.error)
            viewModel.validationMessage = error.localizedDescription
            isShowingValidationAlert = true
        }
    }
}

private struct QuickValues: View {
    let title: String
    let options: [String]
    var suffix = ""
    @Binding var value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(OrbitStyle.muted)
            HStack(spacing: 6) {
                ForEach(options, id: \.self) { option in
                    let active = option == value
                    Button {
                        HapticService.selection()
                        value = option
                    } label: {
                        Text(verbatim: option + suffix)
                            .font(.system(.subheadline, design: .monospaced, weight: .semibold))
                            .foregroundStyle(active ? OrbitStyle.ink : .white)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(active ? Color.accentColor : .white.opacity(0.08),
                                        in: RoundedRectangle(cornerRadius: 11))
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(active ? .isSelected : [])
                }
            }
        }
        .padding(.vertical, 4)
    }
}

private struct EditorCloudSyncRow: View {
    @ObservedObject var billingViewModel: CloudBillingViewModel
    let onOpenCredentials: () -> Void

    var body: some View {
        let configured = billingViewModel.configuredProviderNames
        Button(action: onOpenCredentials) {
            HStack(spacing: 12) {
                Image(systemName: "key.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 38, height: 38)
                    .background(
                        Color.accentColor.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous)
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text(L10n.tr("creds.title"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(
                        configured.isEmpty
                            ? L10n.tr("editor.cloud_sync_subtitle")
                            : configured.joined(separator: " · ")
                    )
                    .font(.caption)
                    .foregroundStyle(configured.isEmpty ? OrbitStyle.muted : Color.accentColor)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OrbitStyle.muted)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct RegionPickerSheet: View {
    let onSelect: (RegionPreset) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var searchText = ""

    private var groupedPresets: [(continent: String, presets: [RegionPreset])] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let filtered: [RegionPreset]
        if query.isEmpty {
            filtered = RegionPreset.allPresets
        } else {
            filtered = RegionPreset.allPresets.filter { preset in
                preset.displayName.lowercased().contains(query)
                    || preset.localizedDisplayName.lowercased().contains(query)
                    || preset.city.lowercased().contains(query)
                    || preset.localizedCity.lowercased().contains(query)
                    || preset.continent.lowercased().contains(query)
                    || preset.localizedContinent.lowercased().contains(query)
                    || (preset.providerHint?.displayName.lowercased().contains(query) ?? false)
            }
        }

        let order = ["亚洲", "北美洲", "欧洲", "大洋洲", "南美洲", "非洲"]
        let grouped = Dictionary(grouping: filtered, by: \.continent)
        return order.compactMap { continent in
            guard let list = grouped[continent], !list.isEmpty else { return nil }
            let localizedTitle = list.first?.localizedContinent ?? continent
            return (localizedTitle, list)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if groupedPresets.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    ForEach(groupedPresets, id: \.continent) { group in
                        OrbitFormSection(title: group.continent, icon: "globe") {
                            ForEach(group.presets) { preset in
                                Button {
                                    onSelect(preset)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 10) {
                                        VStack(alignment: .leading, spacing: 3) {
                                            HStack(spacing: 6) {
                                                Text(preset.localizedDisplayName)
                                                    .font(.system(size: 15, weight: .semibold))
                                                    .foregroundStyle(.white)
                                                if let hint = preset.providerHint {
                                                    ProviderBadgeView(provider: hint, compact: true)
                                                }
                                            }
                                            Text(String(format: "%@ · %.2f, %.2f", preset.localizedCity, preset.latitude, preset.longitude))
                                                .font(.system(size: 12, design: .monospaced))
                                                .foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "mappin.circle.fill")
                                            .foregroundStyle(Color.accentColor)
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .orbitForm()
            .searchable(text: $searchText, prompt: L10n.tr("region_picker.prompt"))
            .navigationTitle(L10n.tr("region_picker.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.close")) {
                        dismiss()
                    }
                }
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }
}
