import SwiftUI

struct ServerDrawerView: View {
    @ObservedObject var viewModel: OrbitViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    let containerHeight: CGFloat
    let bottomSafeArea: CGFloat
    let onAddServer: () -> Void

    @State private var dragTranslation: CGFloat = 0

    private var effectiveBottomInset: CGFloat {
        max(bottomSafeArea, 16)
    }

    private var collapsedHeight: CGFloat {
        66 + effectiveBottomInset
    }

    private var expandedHeight: CGFloat {
        min(max(containerHeight * 0.58, 380), 580)
    }

    private var currentHeight: CGFloat {
        let base = viewModel.isDrawerExpanded ? expandedHeight : collapsedHeight
        let proposed = base - dragTranslation
        return min(max(proposed, collapsedHeight - 12), expandedHeight + 24)
    }

    private var drawerHeaderGesture: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .onChanged { value in
                dragTranslation = value.translation.height
            }
            .onEnded { value in
                let threshold: CGFloat = 45
                let predicted = value.predictedEndTranslation.height
                let shouldExpand: Bool

                if viewModel.isDrawerExpanded {
                    shouldExpand = !(value.translation.height > threshold || predicted > 120)
                } else {
                    shouldExpand = value.translation.height < -threshold || predicted < -120
                }

                if shouldExpand != viewModel.isDrawerExpanded {
                    HapticService.impact(.soft)
                }
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    viewModel.isDrawerExpanded = shouldExpand
                    dragTranslation = 0
                }
            }
    }

    var body: some View {
        VStack(spacing: 0) {
            // 抓手与标题头部区域（支持点击切换或上下拖拽）
            VStack(spacing: 10) {
                Capsule()
                    .fill(Color.white.opacity(0.34))
                    .frame(width: 40, height: 4.5)
                    .padding(.top, 10)

                HStack(spacing: 10) {
                    Image(systemName: "server.rack")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))

                    Text(L10n.tr("drawer.title"))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)

                    Text("\(viewModel.filteredServers.count)")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.16), in: Capsule())

                    if let filter = viewModel.selectedProviderFilter {
                        ProviderBadgeView(provider: filter, compact: true)
                    }

                    Spacer()

                    HStack(spacing: 4) {
                        Text(viewModel.isDrawerExpanded ? L10n.tr("drawer.collapse") : L10n.tr("drawer.expand"))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                        Image(systemName: viewModel.isDrawerExpanded ? "chevron.down" : "chevron.up")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Color.white.opacity(0.08), in: Capsule())
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                HapticService.impact(.soft)
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    viewModel.isDrawerExpanded.toggle()
                }
            }
            .gesture(drawerHeaderGesture)

            // 展开内容区域
            if viewModel.isDrawerExpanded || dragTranslation < -20 {
                Divider()
                    .overlay(Color.white.opacity(0.10))

                // 云厂商筛选条
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        FilterChipButton(
                            title: L10n.tr("common.all"),
                            count: viewModel.totalCount,
                            isSelected: viewModel.selectedProviderFilter == nil,
                            tint: Color(red: 0.22, green: 0.74, blue: 0.97)
                        ) {
                            HapticService.selection()
                            viewModel.selectedProviderFilter = nil
                        }

                        ForEach(CloudProvider.allCases) { provider in
                            FilterChipButton(
                                title: provider.displayName,
                                count: viewModel.count(for: provider),
                                isSelected: viewModel.selectedProviderFilter == provider,
                                tint: provider.tintColor
                            ) {
                                HapticService.selection()
                                viewModel.selectedProviderFilter = provider
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                }

                // 示例数据快捷清理提示条
                if viewModel.hasSampleServers {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))

                        Text(L10n.tr("drawer.sample_banner", viewModel.sampleServerCount))
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.white.opacity(0.76))

                        Spacer()

                        Button(L10n.tr("drawer.clear_sample")) {
                            viewModel.clearSampleServers()
                        }
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }

                // 服务器列表
                if viewModel.filteredServers.isEmpty {
                    emptyStateView
                } else {
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(viewModel.filteredServers) { server in
                                ServerRowCard(
                                    server: server,
                                    probeState: viewModel.probeState(for: server.id),
                                    isSelected: viewModel.selectedServerID == server.id
                                ) {
                                    viewModel.focusOnServer(server, openDetail: true)
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                        .padding(.bottom, effectiveBottomInset + 14)
                    }
                }
            }
        }
        .frame(height: currentHeight, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(.ultraThinMaterial, in: UnevenRoundedRectangle(
            topLeadingRadius: 26,
            bottomLeadingRadius: 0,
            bottomTrailingRadius: 0,
            topTrailingRadius: 26,
            style: .continuous
        ))
        .background(
            Color(red: 0.04, green: 0.07, blue: 0.12).opacity(0.68),
            in: UnevenRoundedRectangle(
                topLeadingRadius: 26,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 26,
                style: .continuous
            )
        )
        .overlay(alignment: .top) {
            UnevenRoundedRectangle(
                topLeadingRadius: 26,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: 26,
                style: .continuous
            )
            .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.9)
        }
        .shadow(color: .black.opacity(0.5), radius: 22, y: -6)
    }

    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Spacer()
            Image(systemName: viewModel.selectedProviderFilter == nil ? "globe.badge.chevron.backward" : "line.3.horizontal.decrease.circle")
                .font(.system(size: 28))
                .foregroundStyle(.white.opacity(0.45))

            Text(viewModel.selectedProviderFilter == nil ? L10n.tr("drawer.empty_all") : L10n.tr("drawer.empty_filtered"))
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white.opacity(0.8))

            if viewModel.selectedProviderFilter != nil {
                Button(L10n.tr("drawer.view_all")) {
                    viewModel.selectedProviderFilter = nil
                }
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color(red: 0.22, green: 0.74, blue: 0.97))
            } else {
                Button(L10n.tr("drawer.add_first"), action: onAddServer)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color(red: 0.04, green: 0.07, blue: 0.12))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Color(red: 0.22, green: 0.74, blue: 0.97), in: Capsule())
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 16)
    }
}

private struct FilterChipButton: View {
    let title: String
    let count: Int
    let isSelected: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                Text("\(count)")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .opacity(0.85)
            }
            .foregroundStyle(isSelected ? Color(red: 0.04, green: 0.07, blue: 0.12) : .white.opacity(0.82))
            .padding(.horizontal, 11)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(isSelected ? tint : Color.white.opacity(0.09))
            )
            .overlay(
                Capsule()
                    .strokeBorder(isSelected ? tint : Color.white.opacity(0.14), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct ServerRowCard: View {
    let server: ServerNode
    let probeState: ProbeState
    let isSelected: Bool
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // 状态指示点
                ZStack {
                    Circle()
                        .fill(probeState.statusColor.opacity(0.22))
                        .frame(width: 22, height: 22)
                    Circle()
                        .fill(probeState.statusColor)
                        .frame(width: 9, height: 9)
                }

                // 节点信息
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(server.name)
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        ProviderBadgeView(provider: server.provider, compact: true)

                        if server.isSample {
                            Text(L10n.tr("common.sample"))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.7))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                    }

                    HStack(spacing: 6) {
                        Text(server.localizedRegionName)
                            .lineLimit(1)
                        Text("·")
                        Text(server.endpointDisplay)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                    }
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.62))
                }

                Spacer(minLength: 6)

                // 延迟与账单/到期提示
                VStack(alignment: .trailing, spacing: 4) {
                    HStack(spacing: 4) {
                        if probeState.isProbing {
                            ProgressView()
                                .scaleEffect(0.65)
                                .tint(probeState.statusColor)
                        }
                        Text(probeState.badgeText)
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                            .foregroundStyle(probeState.statusColor)
                    }

                    HStack(spacing: 5) {
                        if server.isRenewalExpiringSoon() {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(Color(red: 0.98, green: 0.68, blue: 0.18))
                        }
                        Text(server.formattedPrice)
                            .font(.system(size: 11, weight: .medium))
                            .monospacedDigit()
                            .foregroundStyle(.white.opacity(0.68))
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(isSelected ? Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.15) : Color.white.opacity(0.06))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(
                        isSelected ? Color(red: 0.22, green: 0.74, blue: 0.97).opacity(0.65) : Color.white.opacity(0.10),
                        lineWidth: 0.9
                    )
            )
        }
        .buttonStyle(.plain)
    }
}
