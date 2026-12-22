import SwiftUI

/// Shared motion for the cover screens: staggered blur-in entrances, blur-replace state changes
/// and gentle ambient breathing. Every piece falls back to plain fades under Reduce Motion and
/// shows its settled end state in snapshots.
enum CoverMotion {
    /// The gap between elements of an entrance stagger.
    static let stagger: TimeInterval = 0.055

    /// How one element of a screen arrives.
    static func entrance(reduceMotion: Bool) -> Animation {
        reduceMotion ? .smooth(duration: 0.3) : .smooth(duration: 0.55, extraBounce: 0.02)
    }

    /// In-screen state changes (warmer/colder, counting/done, hidden/revealed).
    static func state(reduceMotion: Bool) -> Animation {
        reduceMotion ? .smooth(duration: 0.25) : .snappy(duration: 0.4)
    }

    /// For an element that swaps for another inside a screen.
    static func swap(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : AnyTransition(.blurReplace)
    }
}

/// Fades, unblurs and lifts an element into place `order × 55 ms` after its screen appears.
private struct CoverEntrance: ViewModifier {
    var order: Int

    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    func body(content: Content) -> some View {
        let settled = arrived || isSnapshot
        // Under Reduce Motion the element only fades: no blur, no movement.
        let still = settled || reduceMotion
        content
            .opacity(settled ? 1 : 0)
            .blur(radius: still ? 0 : 12)
            .offset(y: still ? 0 : 18)
            .scaleEffect(still ? 1 : 0.97, anchor: .top)
            .onAppear {
                guard !arrived, !isSnapshot else { return }
                let delay = Double(order) * CoverMotion.stagger
                withAnimation(CoverMotion.entrance(reduceMotion: reduceMotion).delay(delay)) {
                    arrived = true
                }
            }
    }
}

/// A slow swell for live and waiting states that aren't SF Symbols (glows, artwork).
private struct CoverBreathe: ViewModifier {
    var active: Bool
    var scale: CGFloat
    var dim: Double
    var period: TimeInterval

    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if !isSnapshot && !reduceMotion {
            // Always animating, with the swell gated by `active`, so toggling it never swaps
            // the view's identity (which would flash).
            content.phaseAnimator([false, true]) { view, swell in
                view
                    .scaleEffect(swell && active ? scale : 1)
                    .opacity(swell || !active ? 1 : dim)
            } animation: { _ in
                .smooth(duration: period / 2)
            }
        } else {
            content
        }
    }
}

extension View {
    /// Brings this element in as part of its screen's entrance stagger. `order` 0 arrives first.
    func coverEntrance(_ order: Int) -> some View {
        modifier(CoverEntrance(order: order))
    }

    /// A slow, subtle swell for ambient waiting and live states. Off under Reduce Motion and in snapshots.
    func coverBreathe(_ active: Bool = true, scale: CGFloat = 1.04, dim: Double = 0.8, period: TimeInterval = 2.6) -> some View {
        modifier(CoverBreathe(active: active, scale: scale, dim: dim, period: period))
    }
}
