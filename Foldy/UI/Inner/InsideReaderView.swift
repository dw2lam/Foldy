import SwiftUI

/// Inside play: the phone has been passed over still folded, and the Reader guesses on a dial here.
/// The live hinge angle is never shown on this screen.
struct InsideReaderView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(\.crease) private var crease

    @State private var guess: Double = 90

    /// How far the dial's frame may reach into the page margin (the margin toward the crease is 24).
    private static let dialBleed: CGFloat = 22
    @State private var didLock = false

    private var shape: InnerPageShape { InnerPageShape(crease) }

    private var hingeMoved: Bool {
        abs(engine.drift(currentDegrees: hinge.degrees) ?? 0) > MatchEngine.driftTolerance
    }

    var body: some View {
        Group {
            if let round = engine.current {
                TwoPage {
                    promptPage(round)
                } trailing: {
                    guessPage
                }
                .innerSpread()
            }
        }
        .innerMatchExit()
        .sensoryFeedback(.impact(weight: .heavy), trigger: didLock) { _, new in new }
    }

    // MARK: Prompt page

    private func promptPage(_ round: Round) -> some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            // The phone has just been passed over, still folded.
            InnerHero(Text("\(InnerFmt.name(round.reader, engine)), read the fold"), artMax: 180) { side in
                InnerDuo(DuoGlyph.partial, size: side * 0.55, tint: Theme.seat(round.reader))
            } line: {
                Group {
                    if hingeMoved {
                        Label("The hinge moved. Keep it still.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    } else {
                        Text("Judge it by eye. Don't move it.")
                    }
                }
                .transition(.blurReplace)
            }
            .animation(.smooth(duration: 0.3), value: hingeMoved)
        }
    }

    // MARK: Guess page

    /// The dial, the number it's set to, and Lock.
    private var guessPage: some View {
        InnerPage(scrolls: false) {
            // The dial takes as much of the page as it can; the number gets the rest.
            InnerRoom(minHeight: 220) { room in
                let wide = shape.isWide
                let numberWidth: CGFloat = wide ? min(240, room.width * 0.36) : room.width
                let dialRoom = CGSize(width: wide ? room.width - numberWidth - 24 : room.width,
                                      height: wide ? room.height : room.height - 76)
                // The instrument keeps an empty inset around its arc, so its frame may run into
                // the page margin (never past the page edge) to draw the arc edge to edge.
                let dialWidth = max(160, min(dialRoom.width + 2 * Self.dialBleed, dialRoom.height * 2.05))
                let numberRoom = CGSize(width: numberWidth, height: wide ? room.height : room.height - dialWidth / 2.05 - 12)
                let number = Numeral(degrees: guess, size: InnerType.numeral(in: numberRoom, ems: InnerType.ems("180°"), max: 132))
                    .animation(.snappy, value: guess)
                let dial = AngleDial(degrees: $guess)
                    .frame(width: dialWidth)
                    .allowsHitTesting(!didLock)
                if wide {
                    HStack(spacing: 24) {
                        number.frame(width: numberWidth)
                        dial
                    }
                } else {
                    VStack(spacing: 12) {
                        number
                        dial
                    }
                }
            }
            .innerEntrance(2)
        } footer: {
            Button(action: lockGuess) {
                Label(didLock ? "Locked" : "Lock guess", systemImage: didLock ? DuoGlyph.lock : DuoGlyph.unlock)
                    .symbolRenderingMode(.hierarchical)
                    .imageScale(.large)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.extraLarge)
            .symbolEffect(.bounce, value: didLock)
            .allowsHitTesting(!didLock)
            .accessibilityHint("Locks \(Int(guess.rounded())) degrees as your guess")
            .innerEntrance(3)
        }
    }

    private func lockGuess() {
        guard !didLock, engine.phase == .reading else { return }
        let value = guess
        withAnimation(.snappy) { didLock = true }
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            engine.lockGuess(value)
        }
    }
}
