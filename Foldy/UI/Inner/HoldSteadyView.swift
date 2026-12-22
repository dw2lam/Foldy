import SwiftUI

/// Reading phase with the Reader on the cover. The Folder keeps the hinge still; a level shows
/// drift without ever showing the locked number. If the cover can't light up, the Folder can move
/// the read inside.
struct HoldSteadyView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(CoverPresence.self) private var cover
    @Environment(\.crease) private var crease

    @State private var appeared = false

    private var shape: InnerPageShape { InnerPageShape(crease) }
    private var drift: Double { engine.drift(currentDegrees: hinge.degrees) ?? 0 }
    private var isDrifting: Bool { abs(drift) > MatchEngine.driftTolerance }

    var body: some View {
        Group {
            if let round = engine.current {
                TwoPage {
                    lockedPage(round)
                } trailing: {
                    steadyPage(round)
                }
                .innerSpread()
            }
        }
        .innerMatchExit()
        .sensoryFeedback(.warning, trigger: isDrifting) { _, new in new }
        .onAppear { appeared = true }
    }

    // MARK: Locked page

    private func lockedPage(_ round: Round) -> some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            InnerHero(Text("Locked"), artMax: 190) { side in
                InnerLockBadge(appeared: appeared, size: side)
            } line: {
                Text("Hold it there.")
            }
        }
    }

    // MARK: Steady page

    /// The drift instrument and one status line, or, when the cover can't light up, the offer
    /// to move the read inside.
    private func steadyPage(_ round: Round) -> some View {
        InnerPage {
            Group {
                if cover.isAvailable {
                    steadyHero
                } else {
                    coverFallback
                }
            }
            .transition(.blurReplace)
            .animation(.smooth, value: cover.isAvailable)
        }
    }

    private var tint: Color { isDrifting ? .orange : .green }

    private var steadyHero: some View {
        let text = VStack(spacing: 18) {
            Text(statusLine)
                .innerFont(.largeTitle)
                .foregroundStyle(tint)
                .contentTransition(.interpolate)
                .id(isDrifting)
                .transition(.blurReplace)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            InnerDriftLevel(drift: drift, tolerance: MatchEngine.driftTolerance)
                .frame(maxWidth: 380)
        }
        let phone = InnerRoom(minWidth: shape.isWide ? 120 : 0, minHeight: 100, maxHeight: 200) { room in
            // The real phone, live, in the posture it's held at.
            InnerLivePhone(posture: hinge.posture, upright: shape.isWide, tint: tint,
                           size: min(room.width / 1.35, room.height / 1.2, 140))
        }
        return Group {
            if shape.isWide {
                HStack(spacing: 32) {
                    phone.frame(maxWidth: 200).innerEntrance(2)
                    text.innerEntrance(3)
                }
            } else {
                VStack(spacing: 28) {
                    phone.innerEntrance(2)
                    text.innerEntrance(3)
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: isDrifting)
        .accessibilityElement(children: .combine)
    }

    private var statusLine: String {
        guard isDrifting else { return "Steady" }
        return drift > 0 ? "Close a touch" : "Open a touch"
    }

    private var coverFallback: some View {
        VStack(spacing: 24) {
            InnerHero(Text("Cover screen is off"), artMax: 150) { side in
                InnerDuo(DuoGlyph.attention, size: side * 0.6, tint: .orange)
            } line: {
                Text("Pass it over still folded to read here.")
            }
            Button("Read on the inside") {
                engine.config.readerOnCover = false
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .innerEntrance(4)
        }
    }
}

/// The lock as a page's focal point: Apple's locked iPhone Duo, as big as the page allows. It
/// bounces once when it appears.
struct InnerLockBadge: View {
    var appeared: Bool
    /// The side of the square it fills.
    var size: CGFloat

    var body: some View {
        InnerDuo(DuoGlyph.lock, size: size * 0.62)
            .symbolEffect(.bounce, value: appeared)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The real phone, live: Apple's iPhone Duo glyph for the hinge's posture, which morphs as the
/// phone moves. Held in a fixed box so the morph never shifts what sits beside it.
struct InnerLivePhone: View {
    var posture: Posture
    /// The inner screen is upright (pages top and bottom), so the phone is too.
    var upright = false
    var tint: Color = Theme.accent
    var size: CGFloat

    var body: some View {
        DuoPostureGlyph(posture: posture, upright: upright)
            .font(.system(size: size, weight: .regular))
            .foregroundStyle(tint)
            .frame(width: size * 1.35, height: size * 1.2)
    }
}
