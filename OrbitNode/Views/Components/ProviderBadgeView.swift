import SwiftUI

struct ProviderIcon: View {
    let provider: CloudProvider
    var size: CGFloat = 42

    var body: some View {
        Image(systemName: provider.symbolName)
            .font(.system(size: size * 0.44, weight: .medium))
            .foregroundStyle(provider.tintColor)
            .frame(width: size, height: size)
            .background(provider.tintColor.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
            .accessibilityLabel(provider.displayName)
    }
}

struct ProviderBadgeView: View {
    let provider: CloudProvider
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 4 : 6) {
            Image(systemName: provider.symbolName)
            Text(compact ? provider.shortCode : provider.displayName)
        }
        .font(compact ? .caption2.weight(.bold) : .caption.weight(.semibold))
        .foregroundStyle(provider.tintColor)
        .padding(.horizontal, compact ? 6 : 9)
        .padding(.vertical, 4)
        .background(provider.tintColor.opacity(0.13), in: RoundedRectangle(cornerRadius: 7))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(provider.displayName)
    }
}

struct ProviderPicker: View {
    @Binding var selection: CloudProvider

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(CloudProvider.integratedProviders) { provider in
                        let selected = selection == provider
                        Button {
                            HapticService.selection()
                            selection = provider
                            withAnimation { reader.scrollTo(provider, anchor: .center) }
                        } label: {
                            Label(provider.displayName, systemImage: provider.symbolName)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(selected ? OrbitStyle.ink : .white)
                                .padding(.horizontal, 14)
                                .frame(minHeight: 44)
                                .background(selected ? Color.accentColor : .white.opacity(0.075), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .id(provider)
                    }
                }
                .padding(.horizontal, 18)
            }
            .onAppear { reader.scrollTo(selection, anchor: .center) }
        }
        .accessibilityLabel(L10n.tr("creds.select_provider"))
    }
}
