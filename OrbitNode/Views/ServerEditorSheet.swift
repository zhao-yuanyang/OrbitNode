import SwiftUI

struct ServerEditorSheet: View {
    @StateObject var viewModel: ServerFormViewModel
    let onSave: (ServerNode) -> Void

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var languageManager: LanguageManager
    @State private var isShowingRegionPicker = false
    @State private var isShowingValidationAlert = false

    private let quickPorts = [22, 443, 80, 8080]
    private let quickMemoryOptions = ["1", "2", "4", "8", "16"]

    var body: some View {
        NavigationStack {
            Form {
                if let error = viewModel.validationMessage {
                    Section {
                        Label(error, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(red: 0.98, green: 0.65, blue: 0.14))
                    }
                }

                // 1. 基本信息
                Section(L10n.tr("editor.section.basic")) {
                    TextField(L10n.tr("editor.name_placeholder"), text: $viewModel.name)
                        .textInputAutocapitalization(.words)

                    Picker(L10n.tr("editor.provider"), selection: $viewModel.provider) {
                        ForEach(CloudProvider.allCases) { provider in
                            Label(provider.displayName, systemImage: provider.symbolName)
                                .tag(provider)
                        }
                    }
                }

                // 2. 网络与探测
                Section(L10n.tr("editor.section.network")) {
                    TextField(L10n.tr("editor.ip_placeholder"), text: $viewModel.ipAddress)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))

                    HStack {
                        Text(L10n.tr("editor.port"))
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField("22", text: $viewModel.portText)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }

                    HStack(spacing: 8) {
                        Text(L10n.tr("editor.quick_ports"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        ForEach(quickPorts, id: \.self) { port in
                            Button("\(port)") {
                                HapticService.selection()
                                viewModel.portText = "\(port)"
                            }
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                viewModel.portText == "\(port)"
                                    ? Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.28)
                                    : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                            .buttonStyle(.plain)
                        }
                    }
                }

                // 3. 地理位置
                Section {
                    Button {
                        Task { await viewModel.locateFromIPAddress() }
                    } label: {
                        HStack(spacing: 8) {
                            if viewModel.isLocatingByIP {
                                ProgressView()
                                    .scaleEffect(0.8)
                                    .tint(Color(red: 0.22, green: 0.74, blue: 0.97))
                            } else {
                                Image(systemName: "location.magnifyingglass")
                                    .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                            }
                            Text(viewModel.isLocatingByIP ? L10n.tr("editor.locating_by_ip") : L10n.tr("editor.locate_by_ip"))
                                .fontWeight(.semibold)
                                .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                            Spacer()
                        }
                    }
                    .disabled(viewModel.isLocatingByIP)

                    if let status = viewModel.geoStatusMessage {
                        Label(status, systemImage: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(red: 0.13, green: 0.80, blue: 0.45))
                    }

                    if let err = viewModel.geoErrorMessage {
                        Label(err, systemImage: "exclamationmark.triangle.fill")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(red: 0.96, green: 0.35, blue: 0.38))
                    }

                    TextField(L10n.tr("editor.region_placeholder"), text: $viewModel.regionName)

                    HStack {
                        Text(L10n.tr("editor.latitude"))
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField(L10n.tr("editor.coord_placeholder"), text: $viewModel.latitudeText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }

                    HStack {
                        Text(L10n.tr("editor.longitude"))
                            .foregroundStyle(.secondary)
                        Spacer()
                        TextField(L10n.tr("editor.coord_placeholder"), text: $viewModel.longitudeText)
                            .keyboardType(.numbersAndPunctuation)
                            .multilineTextAlignment(.trailing)
                            .font(.system(.body, design: .monospaced))
                    }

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
                } header: {
                    Text(L10n.tr("editor.section.coords"))
                } footer: {
                    Text(L10n.tr("editor.coords_footer"))
                }

                // 4. 硬件配置
                Section(L10n.tr("editor.section.hardware")) {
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

                    HStack(spacing: 6) {
                        Text(L10n.tr("editor.quick_memory"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        ForEach(quickMemoryOptions, id: \.self) { option in
                            Button("\(option)G") {
                                HapticService.selection()
                                viewModel.memoryGBText = option
                            }
                            .font(.system(size: 11, weight: .semibold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                viewModel.memoryGBText == option
                                    ? Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.28)
                                    : Color.white.opacity(0.08),
                                in: Capsule()
                            )
                            .buttonStyle(.plain)
                        }
                    }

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

                // 5. 账单与续费
                Section(L10n.tr("editor.section.billing")) {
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

                // 6. 备注
                Section(L10n.tr("editor.section.notes")) {
                    TextEditor(text: $viewModel.notes)
                        .frame(minHeight: 96)
                }
            }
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
            .alert(L10n.tr("editor.alert_invalid_title"), isPresented: $isShowingValidationAlert) {
                Button(L10n.tr("common.ok"), role: .cancel) {}
            } message: {
                Text(viewModel.validationMessage ?? L10n.tr("editor.alert_invalid_fallback"))
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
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
                        Section(group.continent) {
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
                                            .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                                    }
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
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
