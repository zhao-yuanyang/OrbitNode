import MapKit
import SwiftUI

struct MainGlobeView: View {
    @ObservedObject var viewModel: OrbitViewModel
    @ObservedObject var billingViewModel: CloudBillingViewModel
    @EnvironmentObject private var languageManager: LanguageManager
    @Environment(\.scenePhase) private var scenePhase

    @State private var isShowingAddSheet = false
    @State private var isShowingBillingSheet = false
    @State private var isShowingSettingsSheet = false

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
            ZStack {
                // 底层：3D 卫星地球视图
                Map(position: $viewModel.cameraPosition, interactionModes: .all) {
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
                .ignoresSafeArea()

                // 顶部 HUD 与右侧快捷控制
                VStack(spacing: 10) {
                    TopStatusBarView(
                        onlineCount: viewModel.onlineCount,
                        totalCount: viewModel.totalCount,
                        expiringSoonCount: viewModel.expiringSoonCount,
                        isProbingAll: viewModel.isProbingAll,
                        onProbeAll: { viewModel.probeAllServers() },
                        onOpenBilling: {
                            HapticService.impact(.light)
                            isShowingBillingSheet = true
                        },
                        onAddServer: {
                            HapticService.impact(.light)
                            isShowingAddSheet = true
                        },
                        onOpenSettings: {
                            HapticService.impact(.light)
                            isShowingSettingsSheet = true
                        }
                    )
                    .padding(.horizontal, 14)

                    // 当前厂商筛选提示胶囊 + 复位全球视角按钮
                    HStack(alignment: .top) {
                        if let activeFilter = viewModel.selectedProviderFilter {
                            Button {
                                HapticService.selection()
                                viewModel.selectedProviderFilter = nil
                            } label: {
                                HStack(spacing: 6) {
                                    Text(L10n.tr("hud.filter_prefix", activeFilter.displayName))
                                        .font(.system(size: 12, weight: .semibold))
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 6)
                                .background(.ultraThinMaterial, in: Capsule())
                                .overlay(
                                    Capsule()
                                        .strokeBorder(activeFilter.tintColor.opacity(0.65), lineWidth: 0.9)
                                )
                            }
                            .buttonStyle(.plain)
                        }

                        Spacer()

                        Button {
                            let aspect = Double(geometry.size.width / max(geometry.size.height, 1))
                            viewModel.resetGlobeCamera(viewportAspectRatio: aspect)
                        } label: {
                            Image(systemName: "globe")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 40, height: 40)
                                .background(.ultraThinMaterial, in: Circle())
                                .background(Color.black.opacity(0.32), in: Circle())
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.85)
                                )
                                .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                        }
                        .accessibilityLabel(L10n.tr("hud.a11y.reset_globe"))
                    }
                    .padding(.horizontal, 16)

                    // 顶部浮动 Toast（未打开 Sheet 时显示）
                    if let toast = viewModel.toastItem,
                       viewModel.selectedServerID == nil,
                       !isShowingBillingSheet,
                       !isShowingSettingsSheet {
                        ToastBannerView(item: toast)
                            .padding(.horizontal, 20)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }

                    Spacer()
                }
                .padding(.top, 8)

                // 底部可拉起服务器列表抽屉
                VStack {
                    Spacer()
                    ServerDrawerView(
                        viewModel: viewModel,
                        containerHeight: geometry.size.height,
                        bottomSafeArea: geometry.safeAreaInsets.bottom,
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
        // 云账单看板（DigitalOcean + GCP）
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
    }
}
