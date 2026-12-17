import SwiftUI

struct UserLocationAnnotationView: View {
    static let dotFrameSize: CGFloat = 34
    static let labelSpacing: CGFloat = 2
    static let labelHeight: CGFloat = 22
    static let totalHeight: CGFloat = dotFrameSize + labelSpacing + labelHeight

    /// 精确对齐用户位置光点圆心到真实经纬度坐标
    static let dotAnchor = UnitPoint(
        x: 0.5,
        y: (dotFrameSize / 2.0) / totalHeight
    )

    static let beaconBlue = Color(red: 0.24, green: 0.68, blue: 1.00)

    let snapshot: UserLocationSnapshot
    let onTap: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPulsing = false

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: Self.labelSpacing) {
                ZStack {
                    Circle()
                        .fill(Self.beaconBlue.opacity(0.42))
                        .frame(width: 16, height: 16)
                        .scaleEffect(isPulsing ? 2.35 : 1.1)
                        .opacity(isPulsing ? 0.0 : 0.72)
                        .animation(
                            reduceMotion ? nil : .easeOut(duration: 2.1)
                                .repeatForever(autoreverses: false),
                            value: isPulsing
                        )

                    Circle()
                        .fill(Self.beaconBlue.opacity(0.18))
                        .frame(width: 24, height: 24)

                    Circle()
                        .fill(Self.beaconBlue)
                        .frame(width: 14, height: 14)
                        .overlay(
                            Circle()
                                .stroke(Color.white, lineWidth: 2.2)
                        )
                        .shadow(color: Self.beaconBlue.opacity(0.9), radius: 7)
                }
                .frame(width: Self.dotFrameSize, height: Self.dotFrameSize)

                HStack(spacing: 4) {
                    Image(systemName: snapshot.source.symbolName)
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(Self.beaconBlue)
                    Text(snapshot.shortPinLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.horizontal, 9)
                .frame(maxWidth: 160)
                .frame(height: Self.labelHeight)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .fill(OrbitStyle.ink.opacity(0.92))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Self.beaconBlue.opacity(0.85), lineWidth: 1.1)
                )
            }
            .fixedSize(horizontal: true, vertical: false)
            .frame(height: Self.totalHeight, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.tr("location.a11y.pin", snapshot.localizedRegionName))
        .accessibilityValue(snapshot.source.badgeText)
        .onChange(of: reduceMotion, initial: true) { _, reduced in
            isPulsing = !reduced
        }
    }
}
