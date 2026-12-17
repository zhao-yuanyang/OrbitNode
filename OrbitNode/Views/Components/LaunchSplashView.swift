import SwiftUI

enum LaunchSplashPhase: Int, Equatable, Sendable {
    case holding
    case anticipating
    case expanding
    case finished

    /// 给 MapKit 3D 卫星地球留出短暂冷启动 Metal 首帧预热窗口，避免开屏退场瞬间遇上首帧加载卡顿
    static let holdDuration: Duration = .milliseconds(320)
    static let anticipateDuration: Double = 0.16
    static let expandDuration: Double = 0.42
    static let reducedMotionFadeDuration: Double = 0.22
    static let expandedScale: CGFloat = 15.0

    func logoScale(reduceMotion: Bool) -> CGFloat {
        guard !reduceMotion else { return 1.0 }
        switch self {
        case .holding: return 1.0
        case .anticipating: return 0.80
        case .expanding, .finished: return Self.expandedScale
        }
    }

    var backdropOpacity: Double {
        switch self {
        case .holding, .anticipating: return 1.0
        case .expanding, .finished: return 0.0
        }
    }

    var logoOpacity: Double {
        switch self {
        case .holding, .anticipating: return 1.0
        case .expanding, .finished: return 0.0
        }
    }
}

/// X (Twitter) 风格的启动开屏动效：居中图标短暂蓄力回缩后高速放大穿屏，背景错峰淡出呈现 3D 卫星地球。
struct LaunchSplashView: View {
    let phase: LaunchSplashPhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scaleAnimation: Animation? {
        guard !reduceMotion else { return nil }
        switch phase {
        case .anticipating:
            return .easeInOut(duration: LaunchSplashPhase.anticipateDuration)
        case .expanding:
            return .timingCurve(0.55, 0.0, 0.85, 0.25, duration: LaunchSplashPhase.expandDuration)
        case .holding, .finished:
            return nil
        }
    }

    private var backdropAnimation: Animation? {
        guard phase == .expanding else { return nil }
        return reduceMotion
            ? .easeOut(duration: LaunchSplashPhase.reducedMotionFadeDuration)
            : .easeOut(duration: 0.28).delay(0.06)
    }

    private var logoFadeAnimation: Animation? {
        guard phase == .expanding else { return nil }
        return reduceMotion
            ? .easeOut(duration: LaunchSplashPhase.reducedMotionFadeDuration)
            : .easeOut(duration: 0.22).delay(0.14)
    }

    var body: some View {
        ZStack {
            OrbitStyle.ink
                .ignoresSafeArea()
                .opacity(phase.backdropOpacity)
                .animation(backdropAnimation, value: phase)

            // 柔和薄荷微光保持固定尺寸并在展开初期快速淡出，不跟随图标做超大倍缩放，避免 GPU 过度绘制
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.accentColor.opacity(0.24), .clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 96
                    )
                )
                .frame(width: 192, height: 192)
                .opacity(phase == .holding || phase == .anticipating ? 1.0 : 0.0)
                .animation(.easeOut(duration: 0.16), value: phase)

            OrbitMark(size: 96)
                .scaleEffect(phase.logoScale(reduceMotion: reduceMotion))
                .animation(scaleAnimation, value: phase)
                .opacity(phase.logoOpacity)
                .animation(logoFadeAnimation, value: phase)
        }
        .allowsHitTesting(phase == .holding || phase == .anticipating)
        .accessibilityHidden(true)
    }
}

/// 独立持有开屏阶段状态的浮层视图，确保状态切换与卸载完全隔离在 overlay 内，不触发主界面 MapKit 重算或重排。
private struct LaunchSplashOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase: LaunchSplashPhase = .holding
    @State private var hasStarted = false

    var body: some View {
        Group {
            if phase != .finished {
                LaunchSplashView(phase: phase)
            }
        }
        .task {
            guard !hasStarted else { return }
            hasStarted = true
            await runLaunchSequence()
        }
    }

    @MainActor
    private func runLaunchSequence() async {
        try? await Task.sleep(for: LaunchSplashPhase.holdDuration)
        guard !Task.isCancelled else { return }

        if reduceMotion {
            phase = .expanding
            try? await Task.sleep(for: .milliseconds(Int(LaunchSplashPhase.reducedMotionFadeDuration * 1000) + 60))
            guard !Task.isCancelled else { return }
            phase = .finished
            return
        }

        // Phase 1: 回缩蓄力
        phase = .anticipating
        try? await Task.sleep(for: .milliseconds(Int(LaunchSplashPhase.anticipateDuration * 1000)))
        guard !Task.isCancelled else { return }

        // Phase 2: 高速放大穿屏，背景错峰淡出；完全透明后再静默卸载浮层
        phase = .expanding
        try? await Task.sleep(for: .milliseconds(Int(LaunchSplashPhase.expandDuration * 1000) + 80))
        guard !Task.isCancelled else { return }

        phase = .finished
    }
}

struct OrbitLaunchContainer<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        // 主界面始终保持 1.0 原始比例且不订阅开屏 @State，彻底避免 MKMapView / .ultraThinMaterial 缩放与卸载卡顿
        content
            .overlay {
                LaunchSplashOverlay()
            }
    }
}
