import SwiftUI

/// Between rounds: close the phone and hand it over. Shutting and reopening the real phone moves
/// the game on (the engine handles that); the button is the fallback.
struct SwapView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.crease) private var crease

    private var shape: InnerPageShape { InnerPageShape(crease) }
    private var mode: GameMode { engine.config.mode }
    /// Who takes the phone next: the next Folder, or in Copycat the next Setter.
    private var nextHolder: Seat { engine.nextFolder }

    /// The fallback button fires once.
    @State private var advanced = false

    var body: some View {
        TwoPage {
            handOverPage
        } trailing: {
            scorePage
        }
        .innerSpread()
        .innerMatchExit()
    }

    // MARK: Hand-over page

    /// One big glyph, one title, one line: who takes the phone and how.
    private var handOverPage: some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: "Round \(engine.roundNumber) done")
                .innerEntrance(1)
        } hero: {
            let layout = shape.isWide
                ? AnyLayout(HStackLayout(alignment: .center, spacing: 32))
                : AnyLayout(VStackLayout(alignment: .center, spacing: 28))
            layout {
                InnerRoom(minWidth: shape.isWide ? 200 : 0, minHeight: 150, maxHeight: shape.isWide ? .infinity : 320) { room in
                    InnerClosingPhone(size: min(room.height * 0.66, room.width * 0.6, 190),
                                      upright: shape.isWide, handsOver: mode != .copycat)
                }
                .frame(maxWidth: shape.isWide ? 280 : .infinity)
                .innerEntrance(2)
                handOverText
                    .innerEntrance(3)
            }
        }
    }

    /// "Over to Leo / Close the phone and hand it to Leo." In Copycat the next Setter already
    /// holds the phone, so they just close it.
    private var handOverText: some View {
        let plain = engine.config.name(nextHolder)
        let (title, line): (Text, Text) = mode == .copycat
            ? (Text("\(InnerFmt.name(nextHolder, engine)) sets next"), Text("Close the phone, then open it to start."))
            : (Text("Over to \(InnerFmt.name(nextHolder, engine))"), Text("Close the phone and hand it to \(plain)."))
        return VStack(alignment: shape.isWide ? .leading : .center, spacing: 10) {
            title
                .innerFont(.largeTitle)
                .accessibilityAddTraits(.isHeader)
            line
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(shape.isWide ? .leading : .center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: shape.isWide ? .infinity : nil, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Score page

    private var scorePage: some View {
        InnerPage {
            InnerHeader(mode.isCoop ? "Team score" : "Score",
                        eyebrow: "After \(engine.roundNumber) of \(engine.config.roundCount)")
                .innerEntrance(1)
        } hero: {
            InnerScoreboard()
                .frame(maxWidth: shape.isWide ? 440 : .infinity)
                .innerEntrance(2)
        } footer: {
            // Closing and reopening the phone moves on by itself; this is the quiet fallback.
            HStack {
                Spacer(minLength: 0)
                Button("Next round") {
                    advanced = true
                    engine.nextRound()
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .disabled(advanced)
                .accessibilityLabel("Already handed it over? Continue to round \(engine.roundNumber + 1)")
                .accessibilityHint("Or close the phone and open it again")
            }
            .innerEntrance(3)
        }
    }
}

/// Apple's iPhone Duo going through the hand-over, as a hint: open, closing, shut, passed over.
/// Each step is its own glyph, morphing with the system's replace effect. Shows "close it" in
/// snapshots and with Reduce Motion on.
private struct InnerClosingPhone: View {
    var size: CGFloat
    var upright = false
    /// Ends on the hand-over glyph (not in Copycat, where the phone stays put).
    var handsOver = true
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if isSnapshot || reduceMotion {
                InnerDuo(DuoGlyph.close, size: size)
            } else {
                PhaseAnimator([DuoGlyph.posture(.flat, upright: upright), DuoGlyph.close, DuoGlyph.closed]
                              + (handsOver ? [DuoGlyph.handOver] : [])) { glyph in
                    InnerDuo(glyph, size: size)
                } animation: { _ in
                    .smooth(duration: 0.7).delay(1.1)
                }
            }
        }
        .frame(width: size * 1.35, height: size * 1.25)
        .accessibilityHidden(true)
    }
}
