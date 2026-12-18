import SwiftUI

enum OrbitStyle {
    static let ink = Color(red: 0.026, green: 0.047, blue: 0.082)
    static let panel = Color(red: 0.077, green: 0.108, blue: 0.153)
    static let muted = Color(red: 0.68, green: 0.74, blue: 0.81)
    static let line = Color.white.opacity(0.10)
    static let warning = Color(red: 1, green: 0.76, blue: 0.36)
    static let critical = Color(red: 1, green: 0.44, blue: 0.48)
}

/// Vector version of the app icon. The dot sits in the opening of the orbit.
struct OrbitMark: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var size: CGFloat = 38
    var rotation: Angle = .zero
    var isLoading = false

    private var ring: AngularGradient {
        let base: Color = isLoading && reduceMotion ? .accentColor : .white
        return AngularGradient(stops: [
            .init(color: base, location: 0),
            .init(color: base, location: 0.72),
            .init(color: isLoading ? .accentColor : .white, location: 0.93),
            .init(color: base, location: 1)
        ], center: .center)
    }

    // Shared by the HUD and the launch animation, in local mark coordinates.
    static func letter(size: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: size * 0.2, y: size * 0.834))
            path.addQuadCurve(to: CGPoint(x: size * 0.28, y: size * 0.72),
                              control: CGPoint(x: size * 0.28, y: size * 0.83))
            path.addLine(to: CGPoint(x: size * 0.28, y: size * 0.26))
            path.addLine(to: CGPoint(x: size * 0.72, y: size * 0.74))
            path.addLine(to: CGPoint(x: size * 0.72, y: size * 0.26))
        }
    }

    var body: some View {
        ZStack {
            Self.letter(size: size)
                .stroke(.white, style: StrokeStyle(lineWidth: size * 0.089, lineCap: .round, lineJoin: .round))
            ZStack {
                Circle()
                    .trim(from: 0.0, to: 0.93)
                    .stroke(ring, style: StrokeStyle(lineWidth: size * 0.079, lineCap: .round))
                    .rotationEffect(.degrees(-32))
                    .padding(size * 0.05)
                Circle()
                    .fill(Color.accentColor)
                    .frame(width: size * 0.119, height: size * 0.119)
                    .shadow(color: .accentColor.opacity(isLoading ? 0.85 : 0), radius: size * 0.09)
                    .offset(x: size * 0.32, y: -size * 0.316)
            }
            .rotationEffect(rotation)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct OrbitIconButton: View {
    let icon: String
    let label: String
    var highlighted = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(highlighted ? OrbitStyle.ink : .white)
                .frame(width: 44, height: 44)
                .background(highlighted ? Color.accentColor : OrbitStyle.panel.opacity(0.62), in: Circle())
                .background(.ultraThinMaterial, in: Circle())
                .overlay(Circle().strokeBorder(OrbitStyle.line))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

struct OrbitButtonStyle: ButtonStyle {
    var primary = true
    var compact = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .multilineTextAlignment(.center)
            .padding(.horizontal, compact ? 14 : 16)
            .padding(.vertical, 8)
            .frame(maxWidth: compact ? nil : .infinity, minHeight: 44)
            .foregroundStyle(primary ? OrbitStyle.ink : Color.accentColor)
            .background(primary ? Color.accentColor : Color.accentColor.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: compact ? 22 : 15, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.72 : 1) : 0.45)
    }
}

struct OrbitHeading: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text(title)
                .font(.headline)
                .foregroundStyle(.white)
        }
        .textCase(nil)
        .accessibilityAddTraits(.isHeader)
    }
}

extension View {
    func orbitPanel(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(OrbitStyle.panel, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
    }

    func orbitForm() -> some View {
        self.scrollContentBackground(.hidden)
            .background(OrbitStyle.ink.ignoresSafeArea())
            .listSectionSpacing(18)
            .environment(\.defaultMinListRowHeight, 52)
            .scrollDismissesKeyboard(.interactively)
            .tint(.accentColor)
    }
}

/// A native grouped section keeps keyboard navigation, pickers and form controls intact.
struct OrbitFormSection<Content: View>: View {
    let title: String
    let icon: String
    var footer: String? = nil
    @ViewBuilder let content: Content

    var body: some View {
        Section {
            content
        } header: {
            OrbitHeading(title: title, icon: icon)
        } footer: {
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .lineSpacing(3)
                    .foregroundStyle(OrbitStyle.muted)
            }
        }
        .listRowBackground(OrbitStyle.panel)
    }
}
