import SwiftUI

/// The front door. With the phone shut it invites you to open it; with the phone open (rare,
/// the cover is only a placeholder then) it points you inside.
struct CoverLobbyView: View {
    var surface: CoverSurface

    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        CoverStage(header: nil, title: Text("Foldy"),
                   line: Text(surface == .closedPhone ? "Open the phone to play" : "Set up a match inside")) {
            mark
                .frame(maxWidth: 280)
        }
    }

    /// The mark opens and closes a little, slowly, like someone trying the hinge.
    @ViewBuilder
    private var mark: some View {
        if isSnapshot || reduceMotion {
            CoverFoldArt(degrees: 76)
        } else {
            PhaseAnimator([76.0, 92.0, 66.0]) { degrees in
                CoverFoldArt(degrees: degrees)
            } animation: { _ in
                .smooth(duration: 2.6)
            }
        }
    }
}

/// The game's mark, as on the app icon: the phone seen from above as a V, the far page dimmed,
/// the near page solid and the fold angle marked in the tint.
struct CoverFoldArt: View {
    var degrees: Double
    var lineWidth: CGFloat = 16

    var body: some View {
        let inset = lineWidth / 2 + 2
        ZStack {
            FoldPageShape(degrees: degrees, leading: true, inset: inset)
                .stroke(Color.primary.opacity(0.35), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            SpineAngleArc(degrees: degrees, radiusFraction: 0.42, inset: inset)
                .stroke(Theme.accent, style: StrokeStyle(lineWidth: lineWidth * 0.4, lineCap: .round))
            FoldPageShape(degrees: degrees, leading: false, inset: inset)
                .stroke(Color.primary, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        }
        .aspectRatio(1.6, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Where the two pages of the mark meet and how long they are, inside `rect`.
nonisolated private struct FoldMarkGeometry {
    var spine: CGPoint
    var length: CGFloat

    init(rect: CGRect, inset: CGFloat) {
        spine = CGPoint(x: rect.midX, y: rect.maxY - inset)
        // Sized for folds up to ~95°, the range the mark is drawn at.
        length = max(0, min(rect.width / 1.5, rect.height) - inset)
    }
}

/// One page of the mark: a line from the spine, leaning away from vertical by half the fold.
nonisolated struct FoldPageShape: Shape {
    var degrees: Double
    var leading: Bool
    var inset: CGFloat = 6
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let g = FoldMarkGeometry(rect: rect, inset: inset)
        let half = min(max(degrees, 0), 180) / 2 * .pi / 180
        let tip = CGPoint(x: g.spine.x + (leading ? -1 : 1) * g.length * sin(half),
                          y: g.spine.y - g.length * cos(half))
        var p = Path()
        p.move(to: g.spine)
        p.addLine(to: tip)
        return p
    }
}

/// An arc around the spine of the mark, spanning the angle between its two pages.
nonisolated struct SpineAngleArc: Shape {
    var degrees: Double
    var radiusFraction: CGFloat = 0.35
    var inset: CGFloat = 6
    var animatableData: Double {
        get { degrees }
        set { degrees = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let g = FoldMarkGeometry(rect: rect, inset: inset)
        let half = min(max(degrees, 0), 180) / 2 * .pi / 180
        let r = g.length * radiusFraction
        // Straight up is −π/2 in screen space; the pages sit at ±half either side of it.
        let start = -Double.pi / 2 - half
        let end = -Double.pi / 2 + half
        var p = Path()
        let steps = 48
        for i in 0...steps {
            let a = start + (end - start) * Double(i) / Double(steps)
            let pt = CGPoint(x: g.spine.x + r * cos(a), y: g.spine.y + r * sin(a))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}
