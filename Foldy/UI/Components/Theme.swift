import SwiftUI

/// Foldy follows Apple's native SwiftUI design: system colors and materials, SF Pro text styles,
/// SF Symbols, Liquid Glass for controls that float over content, and automatic light/dark mode.
/// These tokens only cover what the system doesn't already decide.
enum Theme {
    /// App tint: primary actions, the live needle, highlights.
    static let accent = Color.orange

    /// Player colors, used for names, marks and score gauges.
    static func seat(_ seat: Seat) -> Color { seat == .a ? .indigo : .teal }

    /// Big numerals: SF Pro Rounded, the way Clock and Fitness draw numbers.
    static func numeral(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    /// Spacing scale.
    static let pagePadding: CGFloat = 32
    static let corner: CGFloat = 26
}

/// Colors for the custom instruments (protractor, wedge). Semantic, so they follow light/dark mode.
struct InstrumentPalette: Sendable {
    var line: Color
    var faint: Color
    var fill: Color
    var accent: Color
    var label: Color

    static let standard = InstrumentPalette(line: .primary, faint: Color(.separator), fill: Theme.accent.opacity(0.14), accent: Theme.accent, label: .secondary)
}

/// A quiet section label above a value, in the system's grouped-header style.
struct Eyebrow: View {
    var text: String
    var color: Color = .secondary
    init(_ text: String, color: Color = .secondary) {
        self.text = text
        self.color = color
    }
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
    }
}

/// A rounded panel on the system's secondary grouped background.
struct Panel<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.background.secondary, in: .rect(cornerRadius: Theme.corner))
    }
}
