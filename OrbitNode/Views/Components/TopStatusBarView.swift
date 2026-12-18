import SwiftUI

struct TopStatusBarView: View {
    @EnvironmentObject private var languageManager: LanguageManager
    let onlineCount: Int
    let totalCount: Int
    let expiringSoonCount: Int
    let isProbingAll: Bool
    let isLoading: Bool
    let onProbeAll: () -> Void
    let onOpenBilling: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            StatusMark(isLoading: isLoading, onTap: onProbeAll)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: "OrbitNode")
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Group {
                    if isProbingAll {
                        Text(L10n.tr("hud.probing_all"))
                            .foregroundStyle(Color.accentColor)
                    } else if expiringSoonCount > 0 {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) {
                                onlineStatus
                                Text(verbatim: "·").foregroundStyle(OrbitStyle.muted)
                                renewalStatus
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            VStack(alignment: .leading, spacing: 3) {
                                onlineStatus
                                renewalStatus
                            }
                        }
                    } else {
                        onlineStatus
                    }
                }
                .font(.caption.weight(.medium))
                .monospacedDigit()
                .accessibilityElement(children: .combine)
            }
            .shadow(color: .black.opacity(0.6), radius: 5)
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                Button(action: onOpenBilling) {
                    Image(systemName: "creditcard")
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.tr("hud.a11y.billing"))
                Rectangle().fill(OrbitStyle.line).frame(width: 1, height: 18)
                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .frame(width: 46, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel(L10n.tr("hud.a11y.settings"))
            }
            .font(.system(size: 18, weight: .medium))
            .foregroundStyle(.white)
            .buttonStyle(.plain)
            .padding(.horizontal, 3)
            .background(OrbitStyle.panel.opacity(0.52), in: Capsule())
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(OrbitStyle.line))
        }
    }

    private var onlineStatus: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(onlineCount == 0 ? OrbitStyle.muted : Color.accentColor)
                .frame(width: 6, height: 6)
            Text(L10n.tr("hud.online_summary", onlineCount, totalCount))
                .foregroundStyle(.white.opacity(0.86))
        }
    }

    private var renewalStatus: some View {
        Text(L10n.tr("hud.expiring_soon", expiringSoonCount))
            .foregroundStyle(OrbitStyle.warning)
    }
}

/// Only the mark needs a display clock. Keep its layout slot while the launch mark is in flight.
private struct StatusMark: View {
    @Environment(\.isLaunchingOrbit) private var launching
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var startedAt: Date?
    @State private var restingTurns = 0.0
    @State private var pulseTrigger = 0
    @State private var rippleActive = false
    @State private var bounceActive = false
    @State private var pulseTask: Task<Void, Never>?
    let isLoading: Bool
    let onTap: () -> Void

    private var shouldSpin: Bool {
        isLoading && !launching && !reduceMotion && scenePhase == .active
    }

    var body: some View {
        Button {
            triggerTapFeedback()
            onTap()
        } label: {
            ZStack {
                if !reduceMotion {
                    Circle()
                        .stroke(Color.accentColor, lineWidth: rippleActive ? 0.8 : 2.0)
                        .frame(width: 39, height: 39)
                        .scaleEffect(rippleActive ? 1.72 : 0.94)
                        .opacity(rippleActive ? 0 : (pulseTrigger > 0 ? 0.78 : 0))
                        .allowsHitTesting(false)
                } else if bounceActive {
                    Circle()
                        .fill(Color.accentColor.opacity(0.24))
                        .frame(width: 44, height: 44)
                        .allowsHitTesting(false)
                }

                TimelineView(.animation(paused: startedAt == nil)) { timeline in
                    let turns = startedAt.map { max(0, timeline.date.timeIntervalSince($0)) } ?? restingTurns
                    OrbitMark(size: 39, rotation: .degrees(360 * turns), isLoading: isLoading)
                }
                .frame(width: 39, height: 39)
                .scaleEffect(!reduceMotion && bounceActive ? 1.12 : 1.0)
                // 保持锚点精准落在 39×39 原始标志框上，确保冷启动飞行落点不偏移
                .anchorPreference(key: OrbitMarkAnchor.self, value: .bounds) { $0 }
            }
            .frame(width: 39, height: 39)
            .contentShape(Circle().inset(by: -4))
        }
        .buttonStyle(LogoPressStyle(reduceMotion: reduceMotion))
        .opacity(launching ? 0 : 1)
        .allowsHitTesting(!launching)
        .accessibilityLabel(L10n.tr("hud.a11y.probe_all"))
        .onChange(of: shouldSpin, initial: true) { _, spin in
            if spin {
                startedAt = .now
            } else if let start = startedAt {
                // Continue clockwise to the next whole turn, even after several revolutions.
                let turns = max(0, Date.now.timeIntervalSince(start))
                let remaining = turns.rounded(.up) - turns
                let duration = min(0.36, remaining * 1.5)
                let settle = Animation.timingCurve(0.28, 0.28 * duration / max(remaining, 0.001), 0.46, 1, duration: duration)
                withAnimation(reduceMotion || scenePhase != .active ? nil : settle) {
                    restingTurns = turns.rounded(.up)
                    startedAt = nil
                }
            }
        }
    }

    private func triggerTapFeedback() {
        pulseTask?.cancel()
        if reduceMotion {
            withAnimation(.easeOut(duration: 0.14)) {
                bounceActive = true
            }
            pulseTask = Task {
                try? await Task.sleep(for: .milliseconds(220))
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    withAnimation(.easeOut(duration: 0.22)) {
                        bounceActive = false
                    }
                }
            }
            return
        }

        // 先无动画复位扩散波纹，再在下一帧触发薄荷绿雷达扩散 + 回弹脉冲
        rippleActive = false
        pulseTrigger += 1
        withAnimation(.spring(response: 0.22, dampingFraction: 0.52)) {
            bounceActive = true
        }
        pulseTask = Task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.easeOut(duration: 0.48)) {
                    rippleActive = true
                }
            }
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            await MainActor.run {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.68)) {
                    bounceActive = false
                }
            }
        }
    }
}

private struct LogoPressStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(!reduceMotion && configuration.isPressed ? 0.85 : 1.0)
            .opacity(reduceMotion && configuration.isPressed ? 0.72 : 1.0)
            .animation(reduceMotion ? .easeOut(duration: 0.12) : .spring(response: 0.20, dampingFraction: 0.65),
                       value: configuration.isPressed)
    }
}
