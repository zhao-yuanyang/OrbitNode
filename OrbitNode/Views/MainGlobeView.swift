import MapKit
import SwiftUI

struct MainGlobeView: View {
    @ObservedObject var viewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.scenePhase) private var scenePhase

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var activeFlight: GlobeFlight?
    @State private var isShowingAddSheet = false
    @State private var isShowingBillingSheet = false
    @State private var isShowingSettingsSheet = false
    @State private var isShowingLocationModeDialog = false

    var body: some View {
        GeometryReader { geometry in
            let layout = DrawerLayout(
                height: geometry.size.height + geometry.safeAreaInsets.bottom,
                bottom: max(geometry.safeAreaInsets.bottom, 12),
                largeText: typeSize >= .xxLarge,
                serverCount: viewModel.filteredServers.count
            )
            let hasBottomSheet = viewModel.presentedDetail != nil
            let visibleBottomHeight = layout.height(at: viewModel.drawerPosition == .expanded ? .preview : viewModel.drawerPosition)
            let globeBottomPadding = max(0, layout.mapAttributionInset - geometry.safeAreaInsets.bottom - DrawerLayout.cornerOverlap)
            let globeBottomSafeInset = max(0, layout.mapAttributionInset - geometry.safeAreaInsets.bottom - globeBottomPadding)
            ZStack {
                OrbitStyle.ink.ignoresSafeArea()
                // 保持地图尺寸与底部安全区在三档抽屉及详情弹窗间完全恒定：
                // 1) 杜绝弹出/收起详情 Sheet 时修改 MKMapView safeAreaInsets 导致的卡顿跳帧；
                // 2) 让高德地图/法律信息始终紧贴最底档抽屉上方，拉下抽屉时不会悬空。
                globe
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        Color.clear
                            .frame(height: globeBottomSafeInset)
                            .allowsHitTesting(false)
                    }
                    .padding(.bottom, globeBottomPadding)
                    .ignoresSafeArea(edges: .top)

                VStack(spacing: 10) {
                    TopStatusBarView(
                        onlineCount: viewModel.onlineCount,
                        totalCount: viewModel.totalCount,
                        expiringSoonCount: viewModel.expiringSoonCount,
                        isProbingAll: viewModel.isProbingAll,
                        isLoading: viewModel.hasPendingActivity || billingViewModel.isRefreshingAny ||
                            billingViewModel.syncingProvider != nil,
                        onProbeAll: {
                            viewModel.probeAllServers()
                        },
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
                    let showMapActions = viewModel.drawerPosition != .expanded && !hasBottomSheet
                    HStack(alignment: .top) {
                        if let filter = viewModel.selectedProviderFilter {
                            filterBadge(filter)
                        }
                        Spacer()
                        mapActions {
                            let aspect = geometry.size.width / max(layout.height - visibleBottomHeight, 1)
                            viewModel.resetGlobeCamera(viewportAspectRatio: Double(aspect))
                        }
                    }
                    .padding(.top, 12)
                    .padding(.horizontal, 20)
                    .opacity(showMapActions ? 1 : 0)
                    .allowsHitTesting(showMapActions)
                    .accessibilityHidden(!showMapActions)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showMapActions)
                    if let toast = viewModel.toastItem,
                       !hasBottomSheet,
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
        .sheet(item: $viewModel.presentedDetail) { detail in
            Group {
                switch detail {
                case .server(let id):
                    ServerDetailSheet(serverID: id, viewModel: viewModel)
                case .userLocation:
                    UserLocationSheet(viewModel: viewModel)
                }
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(28)
            .presentationBackground(.ultraThinMaterial)
        }
        // 添加服务器表单
        .sheet(isPresented: $isShowingAddSheet) {
            ServerEditorSheet(
                viewModel: viewModel.makeServerForm(),
                billingViewModel: billingViewModel,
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
            viewModel.focusOnUserLocation(openDetail: true)
        } else {
            viewModel.presentedDetail = .userLocation
            Task { await viewModel.refreshUserLocation(focusOnGlobe: true) }
        }
    }

    private func filterBadge(_ filter: CloudProvider) -> some View {
        Button {
            HapticService.selection()
            viewModel.selectedProviderFilter = nil
        } label: {
            HStack(spacing: 6) {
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

    private func mapActions(onReset: @escaping () -> Void) -> some View {
        let active = viewModel.userLocationMode != .off && viewModel.userLocation != nil
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return VStack(spacing: 0) {
            Button(action: handleLocationButtonTap) {
                Group {
                    if viewModel.isLocatingUser {
                        ProgressView()
                            .controlSize(.small)
                            .tint(UserLocationAnnotationView.beaconBlue)
                    } else {
                        Image(systemName: active ? "location.fill" : "location")
                            .foregroundStyle(active ? UserLocationAnnotationView.beaconBlue : Color.accentColor)
                    }
                }
                .frame(width: 46, height: 46)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.tr("location.a11y.globe_button"))
            Rectangle().fill(Color.accentColor.opacity(0.22)).frame(width: 24, height: 1)
            Button(action: onReset) {
                Image(systemName: "globe")
                    .frame(width: 46, height: 46)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(L10n.tr("hud.a11y.reset_globe"))
        }
        .font(.system(size: 18, weight: .semibold))
        .buttonStyle(.plain)
        .foregroundStyle(Color.accentColor)
        .background(OrbitStyle.ink.opacity(0.72), in: shape)
        .background(.ultraThinMaterial, in: shape)
        .overlay(shape.strokeBorder(Color.accentColor.opacity(0.24)))
        .shadow(color: .black.opacity(0.25), radius: 7, y: 4)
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
                        viewModel.focusOnUserLocation(openDetail: true)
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
        .mapCameraKeyframeAnimator(trigger: activeFlight?.id) { camera in
            let target = activeFlight?.framedTarget ?? camera
            let duration = activeFlight?.duration ?? 0
            let center = CLLocationCoordinate2D(
                latitude: target.centerCoordinate.latitude,
                longitude: GlobeFlight.nearestAngle(target.centerCoordinate.longitude, from: camera.centerCoordinate.longitude)
            )
            let peak = GlobeFlight.peakDistance(from: camera, to: target)
            let zoomingOut = peak == target.distance
            let cruising = peak > max(camera.distance, target.distance)
            let ascent = cruising ? 0.40 : (zoomingOut ? 0.87 : 0.06)
            let early = UnitCurve.bezier(startControlPoint: .init(x: 0.30, y: 0), endControlPoint: .init(x: 0.40, y: 1))
            let late = UnitCurve.bezier(startControlPoint: .init(x: 0.65, y: 0), endControlPoint: .init(x: 0.72, y: 1))
            KeyframeTrack(\MapCamera.flightCenter) {
                // Turn while the globe is still visible, before zooming in or after zooming out.
                LinearKeyframe(center, duration: duration, timingCurve: cruising ? .easeInOut : (zoomingOut ? late : early))
            }
            KeyframeTrack(\MapCamera.distance) {
                LinearKeyframe(peak, duration: duration * ascent, timingCurve: .easeInOut)
                LinearKeyframe(target.distance, duration: duration * (1 - ascent), timingCurve: .easeInOut)
            }
            KeyframeTrack(\MapCamera.heading) {
                LinearKeyframe(GlobeFlight.nearestAngle(target.heading, from: camera.heading),
                               duration: duration, timingCurve: .easeInOut)
            }
            KeyframeTrack(\MapCamera.pitch) {
                LinearKeyframe(cruising ? 0 : min(camera.pitch, target.pitch), duration: duration * 0.55, timingCurve: .easeInOut)
                LinearKeyframe(target.pitch, duration: duration * 0.45, timingCurve: .easeInOut)
            }
        }
        .task(id: viewModel.cameraFlight?.id) {
            guard let flight = viewModel.cameraFlight else { return }
            if reduceMotion {
                viewModel.cameraPosition = .camera(flight.framedTarget)
            } else {
                activeFlight = flight
                // 等待关键帧飞行彻底落稳后再弹出详情 Sheet，避免模态弹窗与移动中的 MapKit 争抢 GPU 导致卡顿。
                if flight.detail != nil {
                    try? await Task.sleep(for: .seconds(flight.duration + 0.03))
                }
            }
            guard !Task.isCancelled else { return }
            let canPresent = !isShowingAddSheet && !isShowingBillingSheet && !isShowingSettingsSheet &&
                !isShowingLocationModeDialog && viewModel.drawerPosition == .compact
            viewModel.finishFlight(flight, presentDetails: canPresent)
        }
        .onMapCameraChange(frequency: .onEnd) { context in
            viewModel.recordObservedCamera(context.camera)
        }
    }
}

private extension MapCamera {
    // Interpolate through the date line, normalizing only the coordinate submitted to MapKit.
    var flightCenter: CLLocationCoordinate2D {
        get { centerCoordinate }
        set {
            centerCoordinate = CLLocationCoordinate2D(
                latitude: newValue.latitude,
                longitude: newValue.longitude.remainder(dividingBy: 360)
            )
        }
    }
}
