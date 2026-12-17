import SwiftUI

struct ToastBannerView: View {
    let item: ToastItem

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: item.icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(item.tint)
                .accessibilityHidden(true)
            Text(item.message)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white)
                .lineLimit(3)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(OrbitStyle.panel.opacity(0.87), in: RoundedRectangle(cornerRadius: 19))
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 19))
        .overlay(RoundedRectangle(cornerRadius: 19).strokeBorder(OrbitStyle.line))
        .shadow(color: .black.opacity(0.35), radius: 14, y: 6)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }
}
