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

    private var accentCyan: Color {
        Color(red: 0.22, green: 0.74, blue: 0.97)
    }

    var body: some View {
        Group {
            if let server {
                ZStack(alignment: .top) {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 16) {
                            headerSection(server: server)
                            actionBar(server: server)
                            networkSection(server: server)
                            hardwareSection(server: server)
                            billingSection(server: server)
                            notesSection(server: server)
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
                .sheet(isPresented: $isShowingEditor) {
                    ServerEditorSheet(
                        viewModel: ServerFormViewModel(server: server),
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

    // MARK: - 1. 概览头部

    private func headerSection(server: ServerNode) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(server.name)
                            .font(.system(size: 22, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)

                        if server.isSample {
                            Text(L10n.tr("common.sample"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.78))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                    }

                    HStack(spacing: 8) {
                        ProviderBadgeView(provider: server.provider)

                        Label(server.localizedRegionName, systemImage: "mappin.and.ellipse")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.75))
                            .lineLimit(1)
                    }

                    Text(server.formattedCoordinate)
                        .font(.system(size: 11, weight: .medium, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.45))
                }

                Spacer(minLength: 8)

                statusBadgeView
            }
        }
    }

    private var statusBadgeView: some View {
        VStack(alignment: .trailing, spacing: 4) {
            HStack(spacing: 6) {
                if probeState.isProbing {
                    ProgressView()
                        .scaleEffect(0.72)
                        .tint(probeState.statusColor)
                } else {
                    Circle()
                        .fill(probeState.statusColor)
                        .frame(width: 8, height: 8)
                        .shadow(color: probeState.statusColor.opacity(0.85), radius: 4)
                }

                Text(probeState.statusLabel)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(probeState.statusColor)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(probeState.statusColor.opacity(0.16), in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(probeState.statusColor.opacity(0.42), lineWidth: 0.9)
            )

            if let ms = probeState.latencyMs {
                Text("\(ms) ms")
                    .font(.system(size: 16, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white)
            } else if case .offline(let reason) = probeState, let reason, !reason.isEmpty {
                Text(reason)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(1)
                    .frame(maxWidth: 110, alignment: .trailing)
            }
        }
    }

    // MARK: - 操作按钮栏

    private func actionBar(server: ServerNode) -> some View {
        HStack(spacing: 10) {
            Button {
                viewModel.probeServer(server)
            } label: {
                HStack(spacing: 6) {
                    if probeState.isProbing {
                        ProgressView()
                            .scaleEffect(0.78)
                            .tint(Color(red: 0.04, green: 0.07, blue: 0.12))
                    } else {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 13, weight: .bold))
                    }
                    Text(probeState.isProbing ? L10n.tr("detail.probing") : L10n.tr("detail.probe_now"))
                        .font(.system(size: 14, weight: .bold))
                }
                .foregroundStyle(Color(red: 0.04, green: 0.07, blue: 0.12))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(accentCyan, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .disabled(probeState.isProbing)

            Button {
                HapticService.impact(.light)
                isShowingEditor = true
            } label: {
                Label(L10n.tr("common.edit"), systemImage: "pencil")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
                    )
            }

            Button {
                HapticService.impact(.medium)
                isShowingDeleteConfirm = true
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(red: 0.96, green: 0.35, blue: 0.38))
                    .frame(width: 44, height: 42)
                    .background(Color(red: 0.96, green: 0.35, blue: 0.38).opacity(0.14), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color(red: 0.96, green: 0.35, blue: 0.38).opacity(0.32), lineWidth: 0.8)
                    )
            }
            .accessibilityLabel(L10n.tr("detail.delete_a11y"))
        }
    }

    // MARK: - 2. 网络信息

    private func networkSection(server: ServerNode) -> some View {
        DetailSectionCard(title: L10n.tr("detail.section.network"), icon: "network") {
            VStack(spacing: 12) {
                Button {
                    viewModel.copyIPAddress(of: server)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(L10n.tr("detail.public_ip"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(.white.opacity(0.55))
                            Text(server.ipAddress)
                                .font(.system(size: 16, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.white)
                        }

                        Spacer()

                        HStack(spacing: 5) {
                            Image(systemName: "doc.on.doc")
                                .font(.system(size: 12, weight: .semibold))
                            Text(L10n.tr("common.copy"))
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .foregroundStyle(accentCyan)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(accentCyan.opacity(0.15), in: Capsule())
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    Label(L10n.tr("detail.probe_port"), systemImage: "point.3.connected.trianglepath.dotted")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text("TCP \(server.port)")
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                }

                HStack {
                    Label(L10n.tr("detail.last_checked"), systemImage: "clock")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    Text(formattedLastChecked)
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(.white.opacity(0.8))
                }

                Divider().overlay(Color.white.opacity(0.08))

                let isRelocating = viewModel.relocatingServerID == server.id
                Button {
                    HapticService.impact(.light)
                    Task { await viewModel.relocateServerByIP(server) }
                } label: {
                    HStack(spacing: 6) {
                        if isRelocating {
                            ProgressView()
                                .scaleEffect(0.75)
                                .tint(accentCyan)
                        } else {
                            Image(systemName: "location.magnifyingglass")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        Text(isRelocating ? L10n.tr("detail.relocating_ip") : L10n.tr("detail.relocate_ip"))
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(server.formattedCoordinate)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .foregroundStyle(accentCyan)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(isRelocating)
            }
        }
    }

    private var formattedLastChecked: String {
        guard let checkedAt = probeRecord.checkedAt else { return L10n.tr("detail.never_checked") }
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter.string(from: checkedAt)
    }

    // MARK: - 3. 硬件配置

    private func hardwareSection(server: ServerNode) -> some View {
        DetailSectionCard(title: L10n.tr("detail.section.hardware"), icon: "cpu") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                HardwareMetricTile(icon: "cpu", label: L10n.tr("detail.cpu"), value: L10n.tr("detail.cpu_value", server.cpuCores))
                HardwareMetricTile(icon: "memorychip", label: L10n.tr("detail.memory"), value: server.formattedMemory)
                HardwareMetricTile(icon: "internaldrive", label: L10n.tr("detail.disk"), value: "\(server.diskGB) GB")
                HardwareMetricTile(
                    icon: "arrow.up.arrow.down.circle",
                    label: L10n.tr("detail.traffic"),
                    value: server.monthlyTrafficGB.map { "\($0) GB" } ?? L10n.tr("detail.traffic_unlimited")
                )
            }
        }
    }

    // MARK: - 4. 账单与续费

    private func billingSection(server: ServerNode) -> some View {
        let isExpiring = server.isRenewalExpiringSoon()
        let warningColor = Color(red: 0.98, green: 0.65, blue: 0.14)

        return DetailSectionCard(title: L10n.tr("detail.section.billing"), icon: "creditcard") {
            VStack(spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(L10n.tr("detail.cost"))
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                        Text(server.formattedPrice)
                            .font(.system(size: 18, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                    }

                    Spacer()

                    Text(server.billingCycle.displayName)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(0.10), in: Capsule())
                }

                Divider().overlay(Color.white.opacity(0.08))

                HStack {
                    Label(L10n.tr("detail.next_renewal"), systemImage: "calendar")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                    Spacer()
                    if let renewalDate = server.renewalDate {
                        Text(Self.dateFormatter.string(from: renewalDate))
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(isExpiring ? warningColor : .white)
                    } else {
                        Text(L10n.tr("detail.no_renewal"))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(.white.opacity(0.55))
                    }
                }

                if let countdownText = server.renewalCountdownText() {
                    if isExpiring {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundStyle(warningColor)

                            Text(L10n.tr("detail.renewal_alert", countdownText))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(warningColor)

                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(warningColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(warningColor.opacity(0.45), lineWidth: 0.9)
                        )
                    } else {
                        HStack {
                            Text(L10n.tr("detail.renewal_countdown"))
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.white.opacity(0.55))
                            Spacer()
                            Text(countdownText)
                                .font(.system(size: 12, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                }
            }
        }
    }

    // MARK: - 5. 备注信息

    private func notesSection(server: ServerNode) -> some View {
        DetailSectionCard(title: L10n.tr("detail.section.notes"), icon: "note.text") {
            if server.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(L10n.tr("detail.notes_empty"))
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.45))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(server.localizedNotes)
                    .font(.system(size: 14))
                    .foregroundStyle(.white.opacity(0.88))
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}

private struct DetailSectionCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(title, systemImage: icon)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(.white.opacity(0.62))
                .textCase(.uppercase)

            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.white.opacity(0.11), lineWidth: 0.85)
        )
    }
}

private struct HardwareMetricTile: View {
    let icon: String
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                .frame(width: 28, height: 28)
                .background(Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.55))
                Text(value)
                    .font(.system(size: 14, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(Color.white.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
