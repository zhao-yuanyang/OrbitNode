import SwiftUI

struct TopStatusBarView: View {
    @EnvironmentObject private var languageManager: LanguageManager

    let onlineCount: Int
    let totalCount: Int
    let expiringSoonCount: Int
    let isProbingAll: Bool
    let onProbeAll: () -> Void
    let onOpenBilling: () -> Void
    let onAddServer: () -> Void
    let onOpenSettings: () -> Void

    private var accentCyan: Color {
        Color(red: 0.22, green: 0.74, blue: 0.97)
    }

    var body: some View {
        HStack(spacing: 10) {
            // 左侧：OrbitNode 标识 + 在线统计
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(accentCyan.opacity(0.18))
                        .frame(width: 32, height: 32)
                    Image(systemName: "globe.americas.fill")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accentCyan)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(onlineCount > 0 ? Color(red: 0.13, green: 0.80, blue: 0.45) : Color(red: 0.58, green: 0.64, blue: 0.72))
                            .frame(width: 7, height: 7)

                        Text(L10n.tr("hud.online_summary", onlineCount, totalCount))
                            .font(.system(size: 14, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }

                    if isProbingAll {
                        Text(L10n.tr("hud.probing_all"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(accentCyan)
                            .lineLimit(1)
                    } else if expiringSoonCount > 0 {
                        Text(L10n.tr("hud.expiring_soon", expiringSoonCount))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(Color(red: 0.98, green: 0.68, blue: 0.18))
                            .lineLimit(1)
                    } else {
                        Text(L10n.tr("hud.subtitle_global"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.white.opacity(0.65))
                            .lineLimit(1)
                    }
                }
            }

            Spacer(minLength: 4)

            // 右侧：测速 / 账单 / 设置 / 添加
            HStack(spacing: 6) {
                Button(action: onProbeAll) {
                    ZStack {
                        if isProbingAll {
                            ProgressView()
                                .tint(accentCyan)
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                    }
                    .frame(width: 32, height: 32)
                    .background(Color.white.opacity(0.10), in: Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
                    )
                }
                .disabled(isProbingAll)
                .accessibilityLabel(L10n.tr("hud.a11y.probe_all"))

                Button(action: onOpenBilling) {
                    Image(systemName: "creditcard.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
                        )
                }
                .accessibilityLabel(L10n.tr("hud.a11y.billing"))

                Button(action: onOpenSettings) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 32, height: 32)
                        .background(Color.white.opacity(0.10), in: Circle())
                        .overlay(
                            Circle()
                                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.8)
                        )
                }
                .accessibilityLabel(L10n.tr("hud.a11y.settings"))

                Button(action: onAddServer) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Color(red: 0.04, green: 0.07, blue: 0.12))
                        .frame(width: 32, height: 32)
                        .background(accentCyan, in: Circle())
                        .shadow(color: accentCyan.opacity(0.45), radius: 8, y: 2)
                }
                .accessibilityLabel(L10n.tr("hud.a11y.add"))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .background(
            Color(red: 0.04, green: 0.07, blue: 0.12).opacity(0.55),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.9)
        )
        .shadow(color: .black.opacity(0.42), radius: 18, y: 8)
    }
}
