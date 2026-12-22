import SwiftUI

/// Duel, outside: the Reader judges the locked fold by eye and dials in a guess.
/// Never reads the hinge; the Reader may not see the real number until the reveal.
struct CoverReaderDialView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var guess: Double = 90
    @State private var locked = false

    var body: some View {
        let reader = engine.current?.reader ?? .b

        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                CoverHeader(engine.coverRoundLabel, detail: "Your read", systemImage: "eye")
                    .coverEntrance(0)

                VStack(alignment: .leading, spacing: 6) {
                    Text("\(Text(engine.config.name(reader)).foregroundStyle(Theme.seat(reader))), guess the angle")
                        .font(.largeTitle.bold())
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text("Look at the hinge, then match it.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .coverMasthead()
                .coverEntrance(1)
            }
            // The guess row runs full width (the nudges sit on the trailing edge), so it
            // starts below the status items.
            .coverClearsStatusBand()

            Spacer(minLength: 8)

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow("Your guess")
                    Numeral(degrees: guess, size: 72)
                        .fixedSize()
                }
                Spacer()
                GlassEffectContainer(spacing: 14) {
                    NudgeControl(degrees: $guess)
                }
            }
            .padding(.top, 8)
            .coverEntrance(2)

            // The dial gives up height first, so the Lock button always stays on screen.
            AngleDial(degrees: $guess)
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
                .layoutPriority(-1)
                .coverEntrance(3)

            Spacer(minLength: 12)

            lockButton
                .coverEntrance(4)
        }
        // Once locked, the dial and nudges freeze on the guess.
        .allowsHitTesting(!locked)
        .sensoryFeedback(.impact(weight: .heavy), trigger: locked) { _, now in now }
    }

    private func lock() {
        guard !locked, engine.phase == .reading else { return }
        let value = guess
        withAnimation(CoverMotion.state(reduceMotion: reduceMotion)) { locked = true }
        // A beat so the haptic and the "Locked" state land before the screen changes.
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            engine.lockGuess(value)
        }
    }

    private var lockButton: some View {
        Button(action: lock) {
            Label(locked ? "Locked" : "Lock guess", systemImage: locked ? DuoGlyph.lock : DuoGlyph.unlock)
                .symbolRenderingMode(.hierarchical)
                .imageScale(.large)
                .contentTransition(.symbolEffect(.replace))
                .font(.title3.weight(.semibold))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.extraLarge)
        .symbolEffect(.bounce, value: locked)
        .accessibilityLabel(locked ? "Locked" : "Lock guess")
        .accessibilityValue("\(Int(guess.rounded())) degrees")
        .accessibilityHint("Locks \(Int(guess.rounded())) degrees as your guess")
    }
}
