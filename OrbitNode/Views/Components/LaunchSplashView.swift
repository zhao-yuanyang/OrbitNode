import SwiftUI

/// Resolve the actual HUD bounds in the launch canvas, including safe areas and Dynamic Type.
struct OrbitMarkAnchor: PreferenceKey {
    static let defaultValue: Anchor<CGRect>? = nil

    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

extension EnvironmentValues {
    @Entry var isLaunchingOrbit = false
}

struct LaunchFrame {
    static let duration = 0.92
    static let reducedDuration = 0.32

    let orbit: Double
    let sky: Double
    let flight: Double
    let opacity: Double

    init(progress: Double, reduceMotion: Bool) {
        func ease(_ start: Double, _ end: Double) -> Double {
            let t = min(1, max(0, (progress - start) / (end - start)))
            return t * t * (3 - 2 * t)
        }

        orbit = reduceMotion ? 0 : ease(0.03, 0.46)
        sky = reduceMotion ? 0 : ease(0, 0.25) * (1 - ease(0.53, 0.74))
        flight = reduceMotion ? 0 : ease(0.52, 1)
        opacity = 1 - (reduceMotion ? ease(0.18, 1) : ease(0.59, 0.97))
    }

    func markRect(in size: CGSize, initialSide: CGFloat, destination: CGRect) -> CGRect {
        let side = initialSide + (destination.width - initialSide) * flight
        let x = size.width / 2
        let y = size.height / 2
        // Bow slightly to the left, then arrive vertically beside the title.
        let bend = (x - destination.midX) * 0.8 * flight * (1 - flight)
        return CGRect(x: x + (destination.midX - x) * flight - bend - side / 2,
                      y: y + (destination.midY - y) * flight - side / 2,
                      width: side, height: side)
    }
}

private struct LaunchSplashView: View, Animatable {
    var progress: Double
    let reduceMotion: Bool
    let destination: CGRect

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let frame = LaunchFrame(progress: progress, reduceMotion: reduceMotion)
        Canvas { context, size in
            let bounds = CGRect(origin: .zero, size: size)
            context.fill(Path(bounds), with: .color(Color(.launchInk).opacity(frame.opacity)))
            if reduceMotion {
                context.opacity = frame.opacity
                context.draw(Image(.launchMark), at: CGPoint(x: bounds.midX, y: bounds.midY))
                return
            }

            if frame.sky > 0 {
                var background = context
                background.translateBy(x: bounds.midX, y: bounds.midY)
                drawSky(in: background, size: size, frame: frame)
            }

            let side = context.resolve(Image(.launchMark)).size.width
            let mark = frame.markRect(in: size, initialSide: side, destination: destination)
            context.translateBy(x: mark.midX, y: mark.midY)
            // Preserve contrast while passing over bright map tiles and server labels.
            if frame.flight > 0 {
                let strength = 4 * frame.flight * (1 - frame.flight)
                context.fill(circle(mark.width), with: .radialGradient(
                    Gradient(colors: [OrbitStyle.ink.opacity(0.65 * strength), .clear]),
                    center: .zero, startRadius: mark.width * 0.35, endRadius: mark.width
                ))
            }
            drawMark(in: context, side: mark.width, frame: frame)
        }
        .allowsHitTesting(frame.opacity > 0.5)
        .accessibilityHidden(true)
    }

    private func circle(_ radius: CGFloat, at point: CGPoint = .zero) -> Path {
        Path(ellipseIn: CGRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius))
    }

    private func drawMark(in context: GraphicsContext, side: CGFloat, frame: LaunchFrame) {
        let radius = side * 0.45
        let angle = Angle.degrees(-44.6 + 360 * frame.orbit)
        let node = CGPoint(x: radius * cos(angle.radians), y: radius * sin(angle.radians))
        let light = Color.accentColor
        let width = side * 0.079
        let pen = StrokeStyle(lineWidth: width, lineCap: .round)

        let dotRadius = side * 0.0595
        let start = -32.0
        let end = angle.degrees - 12.6
        if frame.orbit < 1 {
            var track = Path()
            track.addArc(center: .zero, radius: radius, startAngle: .degrees(start),
                         endAngle: .degrees(302.8), clockwise: false)
            context.stroke(track, with: .color(Color(red: 0.22, green: 0.28, blue: 0.34)), style: pen)
        }
        if end > start {
            var trail = Path()
            trail.addArc(center: .zero, radius: radius, startAngle: .degrees(start),
                         endAngle: .degrees(end), clockwise: false)
            context.stroke(trail, with: .radialGradient(
                Gradient(colors: [light, .white]), center: node,
                startRadius: 0, endRadius: max(1, (48 * (1 - frame.orbit) + 12) * (1 - frame.flight))
            ), style: pen)
        }
        let glyph = OrbitMark.letter(size: side).offsetBy(dx: -side / 2, dy: -side / 2)
        context.stroke(glyph, with: .color(.white),
                       style: StrokeStyle(lineWidth: side * 0.089, lineCap: .round, lineJoin: .round))
        context.fill(circle(38, at: node), with: .radialGradient(
            Gradient(colors: [light.opacity(0.48 * frame.sky), .clear]), center: node,
            startRadius: 0, endRadius: 38
        ))
        context.fill(circle(dotRadius, at: node), with: .color(light))
    }

    private func drawSky(in context: GraphicsContext, size: CGSize, frame: LaunchFrame) {
        var sky = context
        sky.opacity = frame.sky
        let extent = size.width * 0.62
        sky.fill(circle(extent), with: .radialGradient(
            Gradient(colors: [Color.accentColor.opacity(0.17), Color.blue.opacity(0.09), .clear]),
            center: .zero, startRadius: 20, endRadius: extent
        ))

        // Fixed positions keep the stars stable across frames.
        for i in 1...84 {
            let x = (CGFloat(i * 47 % 89) / 89 - 0.5) * size.width
            let y = (CGFloat(i * i * 31 % 181) / 181 - 0.5) * size.height
            guard hypot(x, y) > 70 else { continue }
            sky.fill(circle(i.isMultiple(of: 5) ? 0.9 : 0.55, at: CGPoint(x: x, y: y)),
                     with: .color(.white.opacity(0.42)))
        }

        sky.rotate(by: .degrees(-28))
        for index in 0...1 {
            let a = extent * (index == 0 ? 0.74 : 1.18)
            let b = a * 0.45
            let rect = CGRect(x: -a, y: -b, width: 2 * a, height: 2 * b)
            let angle = index == 0 ? 3.6 + progress * 1.7 : 1.5 - progress * 1.2
            let point = CGPoint(x: a * cos(angle), y: b * sin(angle))
            sky.stroke(Path(ellipseIn: rect), with: .radialGradient(
                Gradient(colors: [Color.accentColor.opacity(0.52), .white.opacity(0.08), .clear]),
                center: point, startRadius: 0, endRadius: a * 1.9
            ), lineWidth: 0.7)
            sky.fill(circle(2, at: point), with: .color(.white.opacity(0.85)))
        }
    }
}

private struct LaunchSplashOverlay: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var progress = 0.0
    let destination: CGRect
    @Binding var finished: Bool

    var body: some View {
        LaunchSplashView(progress: progress, reduceMotion: reduceMotion, destination: destination)
            .onChange(of: scenePhase, initial: true) { _, phase in
                if phase == .background {
                    finished = true
                } else if phase == .active && progress == 0 {
                    let duration = reduceMotion ? LaunchFrame.reducedDuration : LaunchFrame.duration
                    withAnimation(.linear(duration: duration)) {
                        progress = 1
                    } completion: {
                        finished = true
                    }
                }
            }
    }
}

struct OrbitLaunchContainer<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var finished = false

    var body: some View {
        content
            .environment(\.isLaunchingOrbit, !finished && !reduceMotion)
            .overlayPreferenceValue(OrbitMarkAnchor.self) { anchor in
                if !finished, let anchor {
                    GeometryReader { proxy in
                        LaunchSplashOverlay(destination: proxy[anchor], finished: $finished)
                    }
                    .ignoresSafeArea()
                }
            }
    }
}
