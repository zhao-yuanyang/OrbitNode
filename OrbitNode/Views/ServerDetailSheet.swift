import SwiftUI

struct ServerDetailSheet: View {
    let serverID: UUID
    @ObservedObject var viewModel: OrbitViewModel
    @EnvironmentObject private var languageManager: LanguageManager

    @Environment(\.dismiss) private var dismiss
    @State private var isShowingEditor = false
    @State private var isShowingDeleteConfirm = false

    private var server: ServerNode? {
        viewModel.servers.first { $0.id == serverID }
    }

    private var probeRecord: ProbeRecord {
        viewModel.probeRecord(for: serverID)
    }

    private var probeState: ProbeState {
        probeRecord.state
    }

    var body: some View {
        Group {
            if let server {
                ZStack(alignment: .top) {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 20) {
                            headerSection(server: server)
                            actionBar(server: server)
                            networkSection(server: server)
                            hardwareSection(server: server)
                            billingSection(server: server)
                            notesSection(server: server)
                            Button(role: .destructive) {
                                HapticService.impact(.medium)
                                isShowingDeleteConfirm = true
                            } label: {
                                Label(L10n.tr("detail.delete_a11y"), systemImage: "trash")
                                    .font(.subheadline.weight(.semibold))
                                    .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .tint(OrbitStyle.critical)
                        }
                        .padding(.horizontal, 18)
                        .padding(.top, 22)
                        .padding(.bottom, 30)
                    }

                    if let toast = viewModel.toastItem {
                        ToastBannerView(item: toast)
                            .padding(.top, 12)
                            .padding(.horizontal, 20)
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .zIndex(10)
                    }
                }
                .background(OrbitStyle.ink.opacity(0.90).ignoresSafeArea())
                .sheet(isPresented: $isShowingEditor) {
                    ServerEditorSheet(
                        viewModel: viewModel.makeServerForm(server: server),
                        onSave: { updated in
                            viewModel.updateServer(updated)
                        }
                    )
                }
                .alert(L10n.tr("detail.delete_confirm_title"), isPresented: $isShowingDeleteConfirm) {
                    Button(L10n.tr("common.cancel"), role: .cancel) {}
                    Button(L10n.tr("common.delete"), role: .destructive) {
                        viewModel.deleteServer(id: server.id)
                        dismiss()
                    }
                } message: {
                    Text(L10n.tr("detail.delete_confirm_msg", server.name))
                }
            } else {
                ContentUnavailableView(L10n.tr("detail.not_found"), systemImage: "server.rack")
            }
        }
        .environment(\.locale, languageManager.effectiveLocale)
        .preferredColorScheme(.dark)
    }

    private func headerSection(server: ServerNode) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                ProviderIcon(provider: server.provider, size: 50)
                VStack(alignment: .leading, spacing: 4) {
                    Text(server.name)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 7) {
                        Text(server.provider.displayName)
                        if server.isSample { Text(L10n.tr("common.sample")) }
                        Text(verbatim: "·")
                        Text(probeState.badgeText).foregroundStyle(probeState.statusColor)
                    }
                    .font(.footnote.monospacedDigit().weight(.medium))
                    .foregroundStyle(OrbitStyle.muted)
                }
                Spacer(minLength: 0)
                OrbitIconButton(icon: "xmark", label: L10n.tr("common.close")) { dismiss() }
            }

            Label(server.localizedRegionName, systemImage: "mappin")
                .font(.subheadline)
                .foregroundStyle(OrbitStyle.muted)
            if case .offline(let reason) = probeState, let reason, !reason.isEmpty {
                Text(reason).font(.footnote).foregroundStyle(OrbitStyle.critical)
            }
            if server.isRenewalExpiringSoon(), let countdown = server.renewalCountdownText() {
                Label(L10n.tr("detail.renewal_alert", countdown), systemImage: "calendar.badge.exclamationmark")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(OrbitStyle.warning)
            }
        }
    }

    private func actionBar(server: ServerNode) -> some View {
        HStack(spacing: 10) {
            Button {
                viewModel.probeServer(server)
            } label: {
                HStack(spacing: 6) {
                    if probeState.isProbing {
                        ProgressView().controlSize(.small).tint(OrbitStyle.ink)
                    } else {
                        Image(systemName: "waveform.path.ecg")
                    }
                    Text(L10n.tr(probeState.isProbing ? "detail.probing" : "detail.probe_now"))
                }
            }
            .buttonStyle(OrbitButtonStyle())
            .disabled(probeState.isProbing)
            Button {
                HapticService.impact(.light)
                isShowingEditor = true
            } label: {
                Label(L10n.tr("common.edit"), systemImage: "pencil")
            }
            .buttonStyle(OrbitButtonStyle(primary: false))
        }
    }

    private func networkSection(server: ServerNode) -> some View {
        let relocating = viewModel.relocatingServerIDs.contains(server.id)
        return VStack(alignment: .leading, spacing: 12) {
            Button { viewModel.copyIPAddress(of: server) } label: {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(L10n.tr("detail.public_ip"))
                            .font(.footnote)
                            .foregroundStyle(OrbitStyle.muted)
                        Text(server.ipAddress)
                            .font(.system(.headline, design: .monospaced))
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "doc.on.doc")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor.opacity(0.1), in: Circle())
                        .accessibilityLabel(L10n.tr("common.copy"))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Divider()
            infoRow(L10n.tr("detail.probe_port"), "TCP \(server.port)")
            infoRow(L10n.tr("detail.last_checked"), formattedLastChecked)
            Divider()
            Button {
                HapticService.impact(.light)
                Task { await viewModel.relocateServerByIP(server) }
            } label: {
                HStack(spacing: 10) {
                    if relocating { ProgressView().controlSize(.small) }
                    else { Image(systemName: "location.magnifyingglass") }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.tr(relocating ? "detail.relocating_ip" : "detail.relocate_ip"))
                            .font(.subheadline.weight(.semibold))
                        Text(server.formattedCoordinate)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(OrbitStyle.muted)
                    }
                    Spacer()
                }
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .disabled(relocating)
        }
        .orbitPanel()
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L10n.tr("detail.section.network"))
    }

    private var formattedLastChecked: String {
        guard let date = probeRecord.checkedAt else { return L10n.tr("detail.never_checked") }
        return date.formatted(date: .omitted, time: .standard)
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        LabeledContent {
            Text(value)
                .monospacedDigit()
                .fontWeight(.medium)
                .foregroundStyle(.white)
        } label: {
            Text(title).foregroundStyle(OrbitStyle.muted)
        }
        .font(.subheadline)
    }

    private func hardwareSection(server: ServerNode) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            OrbitHeading(title: L10n.tr("detail.section.hardware"), icon: "cpu")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125), spacing: 20, alignment: .leading)], spacing: 20) {
                metric("detail.cpu", L10n.tr("detail.cpu_value", server.cpuCores))
                metric("detail.memory", server.formattedMemory)
                metric("detail.disk", "\(server.diskGB) GB")
                metric("detail.traffic", server.monthlyTrafficGB.map { "\($0) GB" } ?? L10n.tr("detail.traffic_unlimited"))
            }
            .orbitPanel()
        }
    }

    private func metric(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L10n.tr(key)).font(.footnote).foregroundStyle(OrbitStyle.muted)
            Text(value).font(.headline.monospacedDigit())
        }
        .accessibilityElement(children: .combine)
    }

    private func billingSection(server: ServerNode) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            OrbitHeading(title: L10n.tr("detail.section.billing"), icon: "creditcard")
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(server.formattedPrice)
                        .accessibilityLabel(L10n.tr("detail.cost"))
                        .accessibilityValue(server.formattedPrice)
                        .font(.system(.title2, design: .rounded, weight: .bold))
                        .monospacedDigit()
                    Spacer()
                    Text(server.billingCycle.displayName)
                        .font(.subheadline)
                        .foregroundStyle(OrbitStyle.muted)
                }
                Divider()
                infoRow(L10n.tr("detail.next_renewal"),
                        server.renewalDate?.formatted(.dateTime.year().month().day().locale(languageManager.effectiveLocale))
                            ?? L10n.tr("detail.no_renewal"))
                if let countdown = server.renewalCountdownText() {
                    Label(countdown, systemImage: "calendar")
                        .accessibilityLabel(L10n.tr("detail.renewal_countdown"))
                        .accessibilityValue(countdown)
                        .font(.subheadline.monospacedDigit().weight(.medium))
                        .foregroundStyle(server.isRenewalExpiringSoon() ? OrbitStyle.warning : OrbitStyle.muted)
                }
            }
            .orbitPanel()
        }
    }

    private func notesSection(server: ServerNode) -> some View {
        let empty = server.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: 12) {
            OrbitHeading(title: L10n.tr("detail.section.notes"), icon: "note.text")
            Text(empty ? L10n.tr("detail.notes_empty") : server.localizedNotes)
                .font(.subheadline)
                .foregroundStyle(empty ? OrbitStyle.muted : .white)
                .lineSpacing(4)
                .textSelection(.enabled)
                .orbitPanel()
        }
    }
}
