import SwiftUI

/// Apple's own iPhone Duo artwork: the iPhone Duo SF Symbols that ship with iOS 27.2.
///
/// Apple's terms for these symbols: **they may not be modified and may only be used to refer to
/// Apple's iPhone Duo.** So in Foldy:
/// - Size and tint them like any symbol (`.font`, `.imageScale`, `.foregroundStyle`, hierarchical
///   or palette rendering). Never skew, stretch, clip, mask, rotate, 3D-transform or redraw them.
/// - To show the phone moving between postures, switch symbols with
///   `.contentTransition(.symbolEffect(.replace))`, the system's own morph. Don't fake a fold by
///   transforming one glyph.
/// - Use them only where they mean the phone. Use other symbols for abstract ideas.
/// The continuous angle is still drawn by Foldy's own instruments (protractor, wedge), next to the
/// glyph, never on top of it.
enum DuoGlyph {
    /// Shut, cover screen facing you.
    static let closed = "iphone.duo"
    /// Shut, from the back (cameras).
    static let closedBack = "iphone.duo.rear.camera"
    /// Open flat, held like a book: the inner screen.
    static let open = "iphone.duo.open.landscape"
    /// Open flat, turned upright.
    static let openUpright = "iphone.duo.open.portrait"
    /// Open, seen from outside: the cover screen and cameras on one half. What the player across sees.
    static let openOutside = "iphone.duo.rear.open.landscape"
    /// Partly open, held like a book.
    static let partial = "iphone.duo.open.partial.landscape"
    /// Partly open, upright.
    static let partialUpright = "iphone.duo.open.partial.portrait"
    /// Standing on a table, folded like a tent (a book stood on end).
    static let tent = "iphone.duo.standing.portrait"
    /// Standing on its long edge.
    static let tentWide = "iphone.duo.standing.landscape"
    /// Laptop-style: one half flat, the other up.
    static let seated = "iphone.duo.seated"
    /// Passing the phone to someone.
    static let handOver = "iphone.duo.motion"
    /// Close it.
    static let close = "iphone.duo.and.arrow.top.and.arrow.right.inward"
    /// Lock a fold or guess.
    static let lock = "lock.iphone.duo"
    static let unlock = "lock.open.iphone.duo"
    /// Ready / done.
    static let ready = "iphone.duo.badge.checkmark"
    /// Start.
    static let play = "iphone.duo.badge.play"
    /// Something needs attention on the phone.
    static let attention = "iphone.duo.badge.exclamationmark"
    /// The outside camera (Reaction Cam, cover screen).
    static let camera = "iphone.duo.rear.camera.badge.scope"
    /// No foldable phone.
    static let unsupported = "iphone.duo.slash"

    /// The glyph for a hinge posture, held like a book (or upright when `upright`).
    static func posture(_ posture: Posture, upright: Bool = false) -> String {
        switch posture {
        case .closed: closed
        case .tent: tent
        case .book: upright ? partialUpright : partial
        case .flat: upright ? openUpright : open
        }
    }
}

/// The real phone, live: Apple's iPhone Duo glyph for the current posture, morphing with the
/// system's replace effect as the hinge moves.
struct DuoPostureGlyph: View {
    var posture: Posture
    var upright = false

    var body: some View {
        Image(systemName: DuoGlyph.posture(posture, upright: upright))
            .symbolRenderingMode(.hierarchical)
            .contentTransition(.symbolEffect(.replace))
            .animation(.smooth, value: posture)
            .accessibilityLabel("iPhone Duo, \(posture.label.lowercased())")
    }
}
