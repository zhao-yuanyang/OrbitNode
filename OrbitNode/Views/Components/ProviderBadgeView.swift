import SwiftUI

struct ProviderBadgeView: View {
    let provider: CloudProvider
    var compact: Bool = false

    var body: some View {
        HStack(spacing: compact ? 4 : 5) {
            Image(systemName: provider.symbolName)
                .font(.system(size: compact ? 9 : 11, weight: .semibold))
            Text(provider.displayName)
                .font(.system(size: compact ? 10 : 12, weight: .semibold))
        }
        .foregroundStyle(provider.tintColor)
        .padding(.horizontal, compact ? 7 : 9)
        .padding(.vertical, compact ? 3 : 4)
        .background(provider.tintColor.opacity(0.16), in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(provider.tintColor.opacity(0.38), lineWidth: 0.8)
        )
    }
}
