import SwiftUI

struct TopStatusBarView: View {
    @EnvironmentObject private var languageManager: LanguageManager
    let onlineCount: Int
    let totalCount: Int
    let expiringSoonCount: Int
    let isProbingAll: Bool
    let onOpenBilling: () -> Void
    let onOpenSettings: () -> Void

    var body: some View {
        HStack(spacing: 11) {
            OrbitMark(size: 39)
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
            OrbitIconButton(icon: "creditcard", label: L10n.tr("hud.a11y.billing"), action: onOpenBilling)
            OrbitIconButton(icon: "gearshape", label: L10n.tr("hud.a11y.settings"), action: onOpenSettings)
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
