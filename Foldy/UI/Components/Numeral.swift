import SwiftUI

/// A big degree readout: "72°" with a smaller degree sign and digits that roll when they change.
struct Numeral: View {
    /// nil shows an em dash (a hidden or unknown value).
    var degrees: Double?
    var size: CGFloat = 96
    var precision = 0
    var color: Color = .primary
    var weight: Font.Weight = .semibold

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.02) {
            Text(text)
                .font(Theme.numeral(size, weight: weight))
                .monospacedDigit()
                .contentTransition(.numericText(value: degrees ?? 0))
            Text("°")
                .font(Theme.numeral(size * 0.56, weight: weight))
                .baselineOffset(size * 0.3)
                .opacity(degrees == nil ? 0 : 1)
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(degrees.map { "\(formatted($0)) degrees" } ?? "Hidden")
    }

    private var text: String { degrees.map(formatted) ?? "—" }

    private func formatted(_ d: Double) -> String {
        d.formatted(.number.precision(.fractionLength(precision)))
    }
}

/// Signed error like "+4.2°" / "−6°", colored by how good it is.
struct ErrorBadge: View {
    var error: Double
    var precision = 1

    var body: some View {
        let v = Scoring.verdict(forError: error)
        HStack(spacing: 8) {
            Text(signed)
                .font(.headline)
                .monospacedDigit()
            Text(v.title)
                .font(.subheadline.weight(.medium))
                .opacity(0.85)
        }
        .foregroundStyle(color(v))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(color(v).opacity(0.12), in: .capsule)
        .lineLimit(1)
        .fixedSize()
    }

    private var signed: String {
        let magnitude = abs(error).formatted(.number.precision(.fractionLength(precision)))
        if abs(error) < 0.05 { return "0°" }
        return (error > 0 ? "+" : "−") + magnitude + "°"
    }

    private func color(_ v: Scoring.Verdict) -> Color {
        switch v {
        case .bullseye, .sharp: .green
        case .close, .near: .primary
        case .wide: .red
        }
    }
}
