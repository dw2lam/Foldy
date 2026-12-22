import SwiftUI

/// The half-circle instrument: a protractor whose vertex is the hinge.
///
/// Convention used everywhere: one page lies along the baseline to the left (0°), and the other
/// swings up and over to the right as the fold opens (90° straight up, 180° flat to the right).
/// The vertex sits at the bottom center of the view's frame.
struct ProtractorArc: View {
    /// The live or revealed fold. nil draws an empty instrument.
    var degrees: Double?
    var marks: [ArcMark] = []
    var palette: InstrumentPalette = .standard
    var showsLabels = true
    /// Fill the swept wedge, not just the needle.
    var showsSector = true

    var body: some View {
        GeometryReader { proxy in
            let g = ArcGeometry(size: proxy.size)
            ZStack {
                Canvas { ctx, _ in drawScale(ctx, g) }
                if let degrees {
                    if showsSector {
                        FoldSector(degrees: degrees, geometry: g)
                            .fill(palette.fill)
                    }
                    FoldRay(degrees: degrees, geometry: g, overshoot: 10)
                        .stroke(palette.accent, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                }
                Canvas { ctx, _ in drawMarks(ctx, g) }
                Canvas { ctx, _ in drawLabels(ctx, g) }
                Circle()
                    .fill(palette.line)
                    .frame(width: 9, height: 9)
                    .position(g.vertex)
            }
        }
        .aspectRatio(2.05, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(degrees.map { "Fold at \(Int($0.rounded())) degrees" } ?? "Protractor")
    }

    private func drawScale(_ ctx: GraphicsContext, _ g: ArcGeometry) {
        // Baseline and arc.
        var base = Path()
        base.move(to: g.point(fold: 0, radius: g.radius + 8))
        base.addLine(to: g.point(fold: 180, radius: g.radius + 8))
        ctx.stroke(base, with: .color(palette.faint), lineWidth: 1.5)

        var arc = Path()
        arc.addArc(center: g.vertex, radius: g.radius, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        ctx.stroke(arc, with: .color(palette.line.opacity(0.85)), lineWidth: 2)

        // Ticks: every 5°, longer at 15°, longest at 45°.
        for d in stride(from: 0, through: 180, by: 5) {
            let len: CGFloat = d % 45 == 0 ? 18 : (d % 15 == 0 ? 12 : 6)
            var t = Path()
            t.move(to: g.point(fold: Double(d), radius: g.radius))
            t.addLine(to: g.point(fold: Double(d), radius: g.radius - len))
            ctx.stroke(t, with: .color(palette.line.opacity(d % 15 == 0 ? 0.8 : 0.4)), lineWidth: d % 45 == 0 ? 2 : 1.2)
        }

    }

    /// The 0–180 scale numbers, drawn above the needle and marks. A number that the needle or a
    /// mark's line is passing through is left out rather than drawn under the line.
    private func drawLabels(_ ctx: GraphicsContext, _ g: ArcGeometry) {
        guard showsLabels else { return }
        let labelRadius = g.radius - max(34, g.radius * 0.17)
        let lines = [degrees].compactMap { $0 } + marks.filter { $0.style == .ray }.map(\.degrees)
        for d in stride(from: 0, through: 180, by: 30) {
            if lines.contains(where: { abs($0 - Double(d)) < 7 }) { continue }
            let text = Text("\(d)")
                .font(.system(size: max(11, g.radius * 0.06), weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.label)
            ctx.draw(text, at: g.point(fold: Double(d), radius: labelRadius))
        }
    }

    private func drawMarks(_ ctx: GraphicsContext, _ g: ArcGeometry) {
        for mark in marks {
            let tip = g.point(fold: mark.degrees, radius: g.radius + 14)
            switch mark.style {
            case .ray:
                var p = Path()
                p.move(to: g.vertex)
                p.addLine(to: tip)
                ctx.stroke(p, with: .color(mark.color), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [7, 6]))
            case .tick:
                var p = Path()
                p.move(to: g.point(fold: mark.degrees, radius: g.radius - 22))
                p.addLine(to: tip)
                ctx.stroke(p, with: .color(mark.color), style: StrokeStyle(lineWidth: 4, lineCap: .round))
            }
            if let label = mark.label {
                let t = Text(label)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(mark.color)
                ctx.draw(t, at: g.point(fold: mark.degrees, radius: g.radius + 30))
            }
        }
    }
}

/// A labeled marker on the protractor (target, guess, ghost...).
struct ArcMark: Identifiable, Sendable {
    enum Style: Sendable { case ray, tick }
    var degrees: Double
    var color: Color
    var label: String?
    var style: Style = .tick
    var id: String { "\(label ?? "")@\(degrees)" }
}

/// Shared math for the instrument. Vertex at bottom-center; fold θ maps to the math angle 180° − θ.
nonisolated struct ArcGeometry: Sendable {
    var size: CGSize
    var inset: CGFloat = 40

    var vertex: CGPoint { CGPoint(x: size.width / 2, y: size.height - inset * 0.6) }
    var radius: CGFloat { max(10, min(size.width / 2 - inset, size.height - inset * 1.3)) }

    func point(fold degrees: Double, radius r: CGFloat) -> CGPoint {
        let phi = (180 - degrees) * .pi / 180
        return CGPoint(x: vertex.x + r * cos(phi), y: vertex.y - r * sin(phi))
    }

    /// Inverse of `point`: the fold angle for a touch location, clamped to 0...180.
    func fold(at location: CGPoint) -> Double {
        let dx = location.x - vertex.x
        let dy = vertex.y - location.y
        var phi = atan2(dy, dx) * 180 / .pi       // 0 right, 90 up, 180 left
        if phi < 0 { phi = dx >= 0 ? 0 : 180 }    // below the baseline: pin to the nearer end
        return min(max(180 - phi, 0), 180)
    }
}

/// The swept wedge from the baseline to the fold. Animatable, so `withAnimation` sweeps it.
nonisolated struct FoldSector: Shape {
    var degrees: Double
    var geometry: ArcGeometry
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let g = ArcGeometry(size: rect.size, inset: geometry.inset)
        var p = Path()
        p.move(to: g.vertex)
        p.addArc(center: g.vertex, radius: g.radius, startAngle: .degrees(180), endAngle: .degrees(180 + degrees), clockwise: false)
        p.closeSubpath()
        return p
    }
}

/// The moving page: a ray from the vertex at the fold angle. Animatable.
nonisolated struct FoldRay: Shape {
    var degrees: Double
    var geometry: ArcGeometry
    var overshoot: CGFloat = 0
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let g = ArcGeometry(size: rect.size, inset: geometry.inset)
        var p = Path()
        p.move(to: g.vertex)
        p.addLine(to: g.point(fold: degrees, radius: g.radius + overshoot))
        return p
    }
}

/// An interactive protractor: drag anywhere above the baseline to set an angle. Ticks a haptic every 5°.
struct AngleDial: View {
    @Binding var degrees: Double
    var palette: InstrumentPalette = .standard
    var step: Double = 1
    var marks: [ArcMark] = []

    @State private var size: CGSize = .zero

    var body: some View {
        ProtractorArc(degrees: degrees, marks: marks, palette: palette)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let raw = ArcGeometry(size: size).fold(at: value.location)
                        degrees = (raw / step).rounded() * step
                    }
            )
            .sensoryFeedback(.selection, trigger: Int(degrees / 5))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Angle")
            .accessibilityValue("\(Int(degrees.rounded())) degrees")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: degrees = min(180, degrees + step)
                case .decrement: degrees = max(0, degrees - step)
                @unknown default: break
                }
            }
    }
}

/// −1° / +1° nudge buttons for fine control under a dial.
struct NudgeControl: View {
    @Binding var degrees: Double

    var body: some View {
        HStack(spacing: 14) {
            nudge("minus", -1)
            nudge("plus", 1)
        }
    }

    private func nudge(_ symbol: String, _ delta: Double) -> some View {
        Button {
            degrees = min(180, max(0, (degrees + delta).rounded()))
        } label: {
            Image(systemName: symbol)
                .font(.title3.weight(.semibold))
                .frame(width: 28, height: 28)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(.selection, trigger: degrees)
        .accessibilityLabel(delta < 0 ? "One degree less" : "One degree more")
    }
}
