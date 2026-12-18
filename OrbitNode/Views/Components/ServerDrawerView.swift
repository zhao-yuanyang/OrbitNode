import SwiftUI

/// Only the drawer follows the drag. Keep MapKit's viewport and attribution inset fixed at compact height.
struct DrawerLayout {
    static let cornerOverlap: CGFloat = 24

    let height: CGFloat
    let bottom: CGFloat
    let largeText: Bool
    let serverCount: Int

    var header: CGFloat { largeText ? 92 : 80 }
    var row: CGFloat { largeText ? 98 : 74 }
    var previewRows: CGFloat { height < 660 || largeText || serverCount == 1 ? 1 : 2 }
    var expanded: CGFloat { max(preview + 72, min(height - (largeText ? 155 : 105), 640)) }
    var preview: CGFloat { header + previewRows * row + bottom }
    var compact: CGFloat { header + bottom }

    /// 地图底部标尺与“高德地图 / 法律信息”始终贴合最底档抽屉顶部，拖动抽屉或弹出详情页均不跳变。
    var mapAttributionInset: CGFloat { compact }

    func target(from current: OrbitViewModel.DrawerPosition, travel: CGFloat) -> OrbitViewModel.DrawerPosition {
        guard abs(travel) > 48 else { return current }
        let next = current.rawValue + (travel < 0 ? 1 : -1)
        return OrbitViewModel.DrawerPosition(rawValue: next) ?? current
    }

    func height(at position: OrbitViewModel.DrawerPosition) -> CGFloat {
        switch position {
        case .compact: return compact
        case .preview: return preview
        case .expanded: return expanded
        }
    }
}

struct ServerDrawerView: View {
    @ObservedObject var viewModel: OrbitViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let layout: DrawerLayout
    let onAddServer: () -> Void

    @GestureState private var translation: CGFloat = 0
    @State private var confirmClear = false

    private var expanded: Bool { viewModel.drawerPosition == .expanded }
    private var height: CGFloat {
        min(layout.expanded, max(layout.compact, layout.height(at: viewModel.drawerPosition) - translation))
    }

    private func move(to position: OrbitViewModel.DrawerPosition) {
        if position != viewModel.drawerPosition { HapticService.impact(.soft) }
        viewModel.drawerPosition = position
    }

    private var drag: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($translation) { value, state, _ in state = value.translation.height }
            .onEnded { value in
                move(to: layout.target(from: viewModel.drawerPosition, travel: value.predictedEndTranslation.height))
            }
    }

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32)
        VStack(spacing: 0) {
            header
            VStack(spacing: 0) {
                if expanded {
                    filters
                }
                if viewModel.filteredServers.isEmpty {
                    emptyState
                } else {
                    serverList
                }
            }
            // Clip the same scroll view as it slides out. Rebuilding it at the
            // compact threshold loses the scroll position and briefly overlaps the header.
            .frame(height: max(layout.preview, height) - layout.compact, alignment: .top)
            .frame(height: max(0, height - layout.compact), alignment: .top)
            .clipped()
            .allowsHitTesting(height > layout.compact)
            .accessibilityHidden(height <= layout.compact)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, layout.bottom)
        .frame(height: height, alignment: .top)
        .background(OrbitStyle.ink.opacity(0.82))
        .background(.ultraThinMaterial)
        .clipShape(shape)
        .overlay(shape.strokeBorder(OrbitStyle.line, lineWidth: 1))
        .shadow(color: .black.opacity(0.38), radius: 22, y: -5)
        .animation(reduceMotion ? nil : .snappy(duration: 0.32), value: viewModel.drawerPosition)
        .alert(L10n.tr("settings.confirm_clear_sample_title"), isPresented: $confirmClear) {
            Button(L10n.tr("common.cancel"), role: .cancel) {}
            Button(L10n.tr("common.clear"), role: .destructive) { viewModel.clearSampleServers() }
        } message: {
            Text(L10n.tr("settings.confirm_clear_sample_msg"))
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            Capsule()
                .fill(.white.opacity(0.26))
                .frame(width: 38, height: 4)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle().inset(by: -10))
                .onTapGesture { move(to: expanded ? .preview : .expanded) }
                .accessibilityHidden(true)
            HStack(spacing: 10) {
                Button {
                    move(to: expanded ? .preview : .expanded)
                } label: {
                    HStack(spacing: 7) {
                        Text(L10n.tr("drawer.title"))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                        Text(viewModel.filteredServers.count, format: .number)
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(OrbitStyle.muted)
                        Image(systemName: expanded ? "chevron.down" : "chevron.up")
                            .font(.caption2.bold())
                            .foregroundStyle(OrbitStyle.muted)
                        Spacer(minLength: 0)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(L10n.tr(expanded ? "drawer.collapse" : "drawer.expand"))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: move(to: .expanded)
                    case .decrement: move(to: .compact)
                    @unknown default: break
                    }
                }
                Button { viewModel.probeAllServers() } label: {
                    HStack(spacing: 6) {
                        if viewModel.isProbingAll {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "waveform.path.ecg")
                        }
                        if !layout.largeText {
                            Text(L10n.tr(viewModel.isProbingAll ? "probe.probing" : "drawer.probe"))
                                .lineLimit(1)
                        }
                    }
                }
                .buttonStyle(OrbitButtonStyle(primary: false, compact: true))
                .disabled(viewModel.isProbingAll || viewModel.totalCount == 0)
                .accessibilityLabel(L10n.tr("hud.a11y.probe_all"))
                OrbitIconButton(icon: "plus", label: L10n.tr("hud.a11y.add"), highlighted: true, action: onAddServer)
            }
        }
        .padding(.horizontal, 20)
        .frame(height: layout.header)
        .contentShape(Rectangle())
        // A drag that ends over the moving title must not also trigger its tap.
        .highPriorityGesture(drag)
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                filterButton(nil)
                ForEach(CloudProvider.allCases) { filterButton($0) }
            }
            .padding(.horizontal, 20)
        }
        .padding(.bottom, 6)
    }

    private func filterButton(_ provider: CloudProvider?) -> some View {
        let selected = viewModel.selectedProviderFilter == provider
        return Button {
            HapticService.selection()
            viewModel.selectedProviderFilter = provider
        } label: {
            HStack(spacing: 6) {
                Text(provider?.displayName ?? L10n.tr("common.all"))
                Text(provider.map { viewModel.count(for: $0) } ?? viewModel.totalCount, format: .number)
                    .monospacedDigit().opacity(0.76)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(selected ? OrbitStyle.ink : .white)
            .padding(.horizontal, 13)
            .frame(minHeight: 34)
            .background(selected ? Color.accentColor : .white.opacity(0.08), in: Capsule())
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var serverList: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(viewModel.filteredServers) { server in
                    Button {
                        viewModel.focusOnServer(server)
                    } label: {
                        ServerRow(server: server, state: viewModel.probeState(for: server.id), expanded: expanded)
                            .frame(minHeight: layout.row)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .overlay(alignment: .top) {
                        Divider().padding(.leading, 54)
                    }
                }
                if expanded && viewModel.hasSampleServers {
                    HStack {
                        Text(L10n.tr("drawer.sample_banner", viewModel.sampleServerCount))
                            .foregroundStyle(OrbitStyle.muted)
                        Spacer()
                        Button(L10n.tr("drawer.clear_sample")) { confirmClear = true }
                            .frame(minHeight: 44)
                    }
                    .font(.footnote.weight(.medium))
                    .padding(.top, 10)
                }
            }
            .padding(.horizontal, 20)
        }
        .clipped()
        .id(viewModel.selectedProviderFilter)
    }

    private var emptyState: some View {
        let filtered = viewModel.selectedProviderFilter != nil
        return VStack(spacing: 4) {
            Text(L10n.tr(filtered ? "drawer.empty_filtered" : "drawer.empty_all"))
                .foregroundStyle(OrbitStyle.muted)
                .font(.subheadline)
            Button(L10n.tr(filtered ? "drawer.view_all" : "drawer.add_first")) {
                if filtered { viewModel.selectedProviderFilter = nil } else { onAddServer() }
            }
            .font(.subheadline.bold())
            .frame(minHeight: 44)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ServerRow: View {
    let server: ServerNode
    let state: ProbeState
    let expanded: Bool

    var body: some View {
        HStack(spacing: 12) {
            ProviderIcon(provider: server.provider)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(server.name)
                        .font(.body.weight(.semibold))
                        .lineLimit(expanded ? 2 : 1)
                    if server.isSample && expanded {
                        Text(L10n.tr("common.sample"))
                            .font(.caption2)
                            .foregroundStyle(OrbitStyle.muted)
                    }
                }
                Text(server.endpointDisplay)
                    .font(.system(.caption, design: .monospaced))
                    .foregroundStyle(OrbitStyle.muted)
                    .lineLimit(expanded ? nil : 1)
                if expanded {
                    Text(server.localizedRegionName)
                        .font(.caption)
                        .foregroundStyle(OrbitStyle.muted)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 5) {
                HStack(spacing: 6) {
                    if state.isProbing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Circle().fill(state.statusColor).frame(width: 7, height: 7)
                    }
                    Text(state.badgeText)
                        .font(.footnote.monospacedDigit().weight(.semibold))
                        .foregroundStyle(state.statusColor)
                }
                HStack(spacing: 4) {
                    if server.isRenewalExpiringSoon() {
                        Image(systemName: "calendar.badge.exclamationmark")
                            .foregroundStyle(OrbitStyle.warning)
                            .accessibilityLabel(server.renewalCountdownText() ?? "")
                    }
                    Text(server.formattedPrice)
                        .monospacedDigit()
                        .foregroundStyle(OrbitStyle.muted)
                }
                .font(.caption)
            }
            .layoutPriority(1)
        }
        .padding(.vertical, expanded ? 14 : 8)
        .accessibilityElement(children: .combine)
    }
}
