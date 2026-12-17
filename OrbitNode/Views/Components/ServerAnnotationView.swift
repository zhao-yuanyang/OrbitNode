import SwiftUI

struct ServerAnnotationView: View {
    static let dotFrameSize: CGFloat = 32
    static let labelSpacing: CGFloat = 2
    static let labelHeight: CGFloat = 22
    static let totalHeight: CGFloat = dotFrameSize + labelSpacing + labelHeight

    /// 精确指向小圆点圆心的标准化锚点，确保 MapKit 将小圆点（而非标签中心）对齐真实经纬度坐标
    static let dotAnchor = UnitPoint(
        x: 0.5,
        y: (dotFrameSize / 2.0) / totalHeight
    )

    let server: ServerNode
    let probeState: ProbeState
    let isSelected: Bool
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isBreathing = false

    private var statusColor: Color {
        probeState.statusColor
    }

    private var pulseDuration: Double {
        probeState.isProbing ? 1.05 : 2.2
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Self.labelSpacing) {
                ZStack {
                    // 呼吸波纹圆环（轻量化动画，保证 3D 地球旋转流畅）
                    Circle()
                        .fill(statusColor.opacity(0.45))
                        .frame(width: 14, height: 14)
                        .scaleEffect(isBreathing ? 2.2 : 1.6)
                        .opacity(isBreathing ? 0.0 : 0.65)
                        .animation(
                            reduceMotion ? nil : .easeOut(duration: pulseDuration)
                                .repeatForever(autoreverses: false),
                            value: isBreathing
                        )

                    Circle()
                        .strokeBorder(statusColor.opacity(0.65), lineWidth: 1)
                        .frame(width: 22, height: 22)
                    if isSelected {
                        Circle()
                            .stroke(Color.white.opacity(0.92), lineWidth: 1.6)
                            .frame(width: 18, height: 18)
                    }

                    Circle()
                        .fill(statusColor)
                        .frame(width: 12, height: 12)
                        .overlay(
                            Circle()
                                .stroke(Color.white.opacity(0.92), lineWidth: 1.4)
                        )
                        .shadow(color: statusColor.opacity(0.85), radius: 6)
                }
                .frame(width: Self.dotFrameSize, height: Self.dotFrameSize)

                HStack(spacing: 5) {
                    Text(server.name)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if let ms = probeState.latencyMs {
                        Text("\(ms)ms")
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundStyle(statusColor)
                    } else if probeState.isProbing {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(statusColor)
                    }
                }
                .padding(.horizontal, 9)
                .frame(maxWidth: 172)
                .frame(height: Self.labelHeight)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(OrbitStyle.ink.opacity(0.9))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(
                            isSelected ? statusColor.opacity(0.95) : Color.white.opacity(0.22),
                            lineWidth: isSelected ? 1.2 : 0.7
                        )
                )
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: Self.totalHeight, alignment: .top)
            .contentShape(Rectangle())
            .scaleEffect(isSelected ? 1.08 : 1.0, anchor: Self.dotAnchor)
            .animation(.spring(response: 0.28, dampingFraction: 0.75), value: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(server.name)
        .accessibilityValue(probeState.badgeText)
        .onChange(of: reduceMotion, initial: true) { _, reduced in
            isBreathing = !reduced
        }
    }
}
