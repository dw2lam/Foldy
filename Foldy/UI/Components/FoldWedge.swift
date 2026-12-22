import SwiftUI

/// The phone seen from above: two pages opening symmetrically from the spine, like a V.
/// 0° is shut (both pages pointing up), 180° is flat. Animatable.
struct FoldWedge: View {
    var degrees: Double
    var color: Color = .primary
    var lineWidth: CGFloat = 7
    var dashed = false

    var body: some View {
        WedgeShape(degrees: degrees)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round, dash: dashed ? [lineWidth * 1.6, lineWidth * 1.4] : []))
            .overlay {
                WedgeShape(degrees: degrees, closed: true)
                    .fill(color.opacity(0.08))
            }
            .aspectRatio(2, contentMode: .fit)
            .accessibilityLabel("Fold shape")
    }
}

nonisolated struct WedgeShape: Shape {
    var degrees: Double
    var closed = false
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let half = min(max(degrees, 0), 180) / 2 * .pi / 180
        let spine = CGPoint(x: rect.midX, y: rect.maxY - 4)
        let length = min(rect.width / 2, rect.height) - 6
        // Each page leans away from vertical by half the fold.
        let left = CGPoint(x: spine.x - length * sin(half), y: spine.y - length * cos(half))
        let right = CGPoint(x: spine.x + length * sin(half), y: spine.y - length * cos(half))
        var p = Path()
        p.move(to: left)
        p.addLine(to: spine)
        p.addLine(to: right)
        if closed { p.closeSubpath() }
        return p
    }
}

