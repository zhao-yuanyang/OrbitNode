import MapKit
import SwiftUI

struct MainGlobeView: View {
    @ObservedObject var viewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.scenePhase) private var scenePhase

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var isShowingAddSheet = false
    @State private var isShowingBillingSheet = false
    @State private var isShowingSettingsSheet = false
    @State private var isShowingUserLocationSheet = false
    @State private var isShowingLocationModeDialog = false

    private var selectedServerBinding: Binding<ServerNode?> {
        Binding(
            get: { viewModel.selectedServer },
            set: { newValue in
                viewModel.selectedServerID = newValue?.id
            }
        )
    }

    var body: some View {
        GeometryReader { geometry in
            let layout = DrawerLayout(
                height: geometry.size.height + geometry.safeAreaInsets.bottom,
                bottom: max(geometry.safeAreaInsets.bottom, 12),
                largeText: typeSize >= .xxLarge,
                serverCount: viewModel.filteredServers.count
            )
            let restingHeight = viewModel.drawerPosition == .compact ? layout.compact : layout.preview
            let hasBottomSheet = viewModel.selectedServerID != nil || isShowingUserLocationSheet
            let mapInset = hasBottomSheet ? layout.height * 0.49 : restingHeight
            ZStack {
                OrbitStyle.ink.ignoresSafeArea()
                // Resize the actual map viewport as well as its attribution inset.
                // A safe-area inset alone can leave the globe centred behind the drawer.
                let overlap = min(mapInset - geometry.safeAreaInsets.bottom, 72)
                globe
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        Color.clear.frame(height: overlap).allowsHitTesting(false)
                    }
                    .padding(.bottom, max(0, mapInset - overlap - geometry.safeAreaInsets.bottom))
                    .ignoresSafeArea(edges: .top)

                VStack(spacing: 10) {
                    TopStatusBarView(
                        onlineCount: viewModel.onlineCount,
                        totalCount: viewModel.totalCount,
                        expiringSoonCount: viewModel.expiringSoonCount,
                        isProbingAll: viewModel.isProbingAll,
                        onOpenBilling: {
                            HapticService.impact(.light)
                            isShowingBillingSheet = true
                        },
                        onOpenSettings: {
                            HapticService.impact(.light)
                            isShowingSettingsSheet = true
                        }
                    )
                    .padding(.horizontal, 20)
                    .padding(.top, 9)
                    .background(alignment: .top) {
                        LinearGradient(colors: [OrbitStyle.ink.opacity(0.96), OrbitStyle.ink.opacity(0.72), .clear],
                                       startPoint: .top, endPoint: .bottom)
                            .padding(.top, -geometry.safeAreaInsets.top)
                            .padding(.bottom, -55)
                            .allowsHitTesting(false)
                    }
                    if viewModel.drawerPosition != .expanded && viewModel.selectedServerID == nil && !isShowingUserLocationSheet {
                        mapActions {
                            let aspect = geometry.size.width / max(layout.height - restingHeight, 1)
                            viewModel.resetGlobeCamera(viewportAspectRatio: Double(aspect))
                        }
                    }
                    if let toast = viewModel.toastItem,
                       viewModel.selectedServerID == nil,
                       !isShowingUserLocationSheet,
                       !isShowingBillingSheet, !isShowingSettingsSheet {
                        ToastBannerView(item: toast)
                            .padding(.horizontal, 18)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    Spacer()
                }
                .zIndex(1)

                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    ServerDrawerView(
                        viewModel: viewModel,
                        layout: layout,
                        onAddServer: {
                            HapticService.impact(.light)
                            isShowingAddSheet = true
                        }
                    )
                }
                .ignoresSafeArea(edges: .bottom)
            }
        }
        // 保持语言切换时子视图即时刷新
        .environment(\.locale, languageManager.effectiveLocale)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase != .active {
                viewModel.flushObservedCamera()
            }
        }
        // 服务器详情面板（半屏 / 全屏可拖拽）
        .sheet(item: selectedServerBinding) { server in
            ServerDetailSheet(serverID: server.id, viewModel: viewModel)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .presentationBackground(.ultraThinMaterial)
        }
        // 添加服务器表单
        .sheet(isPresented: $isShowingAddSheet) {
            ServerEditorSheet(
                viewModel: ServerFormViewModel(),
                onSave: { newServer in
                    viewModel.addServer(newServer)
                }
            )
        }
        // 多云账单看板
        .sheet(isPresented: $isShowingBillingSheet) {
            BillingDashboardSheet(
                orbitViewModel: viewModel,
                billingViewModel: billingViewModel
            )
        }
        // 设置与 JSON 导入导出
        .sheet(isPresented: $isShowingSettingsSheet) {
            SettingsSheet(viewModel: viewModel, billingViewModel: billingViewModel)
        }
        // 用户自身位置面板
        .sheet(isPresented: $isShowingUserLocationSheet) {
            UserLocationSheet(viewModel: viewModel)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationCornerRadius(28)
                .presentationBackground(.ultraThinMaterial)
        }
        .confirmationDialog(
            L10n.tr("location.dialog.title"),
            isPresented: $isShowingLocationModeDialog,
            titleVisibility: .visible
        ) {
            Button(L10n.tr("location.dialog.use_gps")) {
                viewModel.setUserLocationMode(.deviceGPS, focusOnGlobe: true)
            }
            Button(L10n.tr("location.dialog.use_ip")) {
                viewModel.setUserLocationMode(.localIP, focusOnGlobe: true)
            }
            Button(L10n.tr("common.cancel"), role: .cancel) {}
        } message: {
            Text(L10n.tr("location.dialog.message"))
        }
        .task {
            // 错开冷启动开屏动画窗口，避免定位刷新在 3D 地球首帧渲染时抢占主线程
            try? await Task.sleep(for: .milliseconds(950))
            guard !Task.isCancelled else { return }
            await viewModel.refreshUserLocationIfNeeded()
        }
    }

    private func handleLocationButtonTap() {
        HapticService.impact(.light)
        if viewModel.userLocationMode == .off {
            isShowingLocationModeDialog = true
        } else if viewModel.userLocation != nil {
            viewModel.focusOnUserLocation()
            isShowingUserLocationSheet = true
        } else {
            isShowingUserLocationSheet = true
            Task { await viewModel.refreshUserLocation(focusOnGlobe: true) }
        }
    }

    private func mapActions(onReset: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            if let filter = viewModel.selectedProviderFilter {
                Button {
                    HapticService.selection()
                    viewModel.selectedProviderFilter = nil
                } label: {
                    HStack {
                        Text(L10n.tr("hud.filter_prefix", filter.displayName))
                        Image(systemName: "xmark.circle.fill")
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(OrbitStyle.ink.opacity(0.65), in: Capsule())
                    .background(.ultraThinMaterial, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            Spacer()
            Button(action: handleLocationButtonTap) {
                Group {
                    if viewModel.isLocatingUser {
                        ProgressView()
                            .controlSize(.small)
                            .tint(UserLocationAnnotationView.beaconBlue)
                    } else {
                        let isActive = viewModel.userLocationMode != .off && viewModel.userLocation != nil
                        Image(systemName: isActive ? "location.fill" : "location")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(isActive ? UserLocationAnnotationView.beaconBlue : .white)
                    }
                }
                .frame(width: 44, height: 44)
                .background(OrbitStyle.panel.opacity(0.62), in: Circle())
                .background(.ultraThinMaterial, in: Circle())
                .overlay(
                    Circle().strokeBorder(
                        viewModel.userLocationMode != .off
                            ? UserLocationAnnotationView.beaconBlue.opacity(0.55)
                            : OrbitStyle.line
                    )
                )
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(L10n.tr("location.a11y.globe_button"))

            OrbitIconButton(icon: "globe", label: L10n.tr("hud.a11y.reset_globe"), action: onReset)
        }
        .padding(.horizontal, 20)
    }

    private var globe: some View {
        Map(position: $viewModel.cameraPosition, interactionModes: .all) {
            if let userLoc = viewModel.userLocation, viewModel.userLocationMode != .off {
                Annotation(
                    "",
                    coordinate: userLoc.coordinate,
                    anchor: UserLocationAnnotationView.dotAnchor
                ) {
                    UserLocationAnnotationView(snapshot: userLoc) {
                        viewModel.focusOnUserLocation()
                        isShowingUserLocationSheet = true
                    }
                }
            }
            ForEach(viewModel.filteredServers) { server in
                Annotation(
                    "",
                    coordinate: server.coordinate,
                    anchor: ServerAnnotationView.dotAnchor
                ) {
                    ServerAnnotationView(
                        server: server,
                        probeState: viewModel.probeState(for: server.id),
                        isSelected: viewModel.selectedServerID == server.id
                    ) {
                        viewModel.focusOnServer(server, openDetail: true)
                    }
                }
            }
        }
        .mapStyle(.imagery(elevation: .realistic))
        .mapControls { }
        .onMapCameraChange(frequency: .continuous) { context in
            viewModel.recordObservedCamera(context.camera)
        }
    }
}
