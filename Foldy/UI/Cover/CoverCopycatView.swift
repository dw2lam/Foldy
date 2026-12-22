import SwiftUI

// Copycat on the cover. The Setter (`reader`) sets a fold inside while the Copier (`folder`)
// waits outside, studies it here, then takes the phone and refolds it blind while the Setter
// watches from outside.

// MARK: - Setting

/// The Copier waits while the Setter sets a fold. Calm, and no numbers.
struct CoverCopySettingView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let copier = engine.current?.folder ?? .a
        let setter = copier.other
        CoverStage(header: CoverHeader(engine.coverRoundLabel, detail: GameMode.copycat.title, systemImage: "square.on.square"),
                   title: Text("Get ready to study"),
                   line: Text("\(engine.config.name(setter)) is setting a fold.")) {
            // Apple's iPhone Duo trying the hinge: someone is choosing a fold.
            if isSnapshot || reduceMotion {
                CoverGlyph(name: DuoGlyph.partial, color: Theme.seat(setter))
            } else {
                PhaseAnimator([DuoGlyph.partial, DuoGlyph.open]) { glyph in
                    CoverGlyph(name: glyph, color: Theme.seat(setter), breathes: false)
                } animation: { _ in
                    .smooth(duration: 0.8).delay(1.4)
                }
            }
        }
    }
}

// MARK: - Study

/// The Copier's moment: a few seconds to study the real fold, counted down on a big ring.
/// Never shows the fold's numbers.
struct CoverCopyStudyView: View {
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        CoverStage(header: CoverHeader(engine.coverRoundLabel, detail: GameMode.copycat.title, systemImage: "eye", live: true),
                   title: Text("Study the fold"),
                   line: Text("Look at the hinge, not this screen.")) {
            CoverStudyRing()
        }
    }
}

/// The study countdown: a draining ring with the whole seconds left in the middle.
private struct CoverStudyRing: View {
    var diameter: CGFloat = 300

    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isSnapshot)) { context in
            let total = MatchEngine.studySeconds
            let remaining = isSnapshot ? total : (engine.studyRemaining(now: context.date) ?? total)
            let seconds = Int(remaining.rounded(.up))
            let done = remaining <= 0

            ZStack {
                // Empty labels: the seconds are drawn on top at full size rather than scaled up.
                Gauge(value: min(max(remaining / total, 0), 1)) {
                    EmptyView()
                } currentValueLabel: {
                    EmptyView()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(Theme.accent)
                .scaleEffect(diameter / 64)
                .frame(width: diameter, height: diameter)

                ZStack {
                    if done {
                        Image(systemName: "eye.slash")
                            .font(.system(size: diameter * 0.26, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .transition(CoverMotion.swap(reduceMotion: reduceMotion))
                    } else {
                        Text("\(seconds)")
                            .font(Theme.numeral(diameter * 0.46))
                            .monospacedDigit()
                            .contentTransition(.numericText(countsDown: true))
                            .transition(CoverMotion.swap(reduceMotion: reduceMotion))
                    }
                }
            }
            .animation(.snappy, value: seconds)
            .animation(CoverMotion.state(reduceMotion: reduceMotion), value: done)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Study time")
            .accessibilityValue(done ? "Time's up" : "\(seconds) seconds")
        }
    }
}

// MARK: - Reset

/// The Setter opens the phone flat, which hands it to the Copier.
struct CoverCopyResetView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let copier = engine.current?.folder ?? .a
        let setter = copier.other
        CoverStage(header: CoverHeader(engine.coverRoundLabel, detail: GameMode.copycat.title, systemImage: "square.on.square"),
                   title: Text("Time's up"),
                   line: Text("\(engine.config.name(setter)) opens it flat and hands it over.")) {
            // Apple's iPhone Duo opening out flat, then passing over.
            if isSnapshot || reduceMotion {
                CoverGlyph(name: DuoGlyph.open, color: Theme.seat(setter), breathes: false)
            } else {
                PhaseAnimator([DuoGlyph.partial, DuoGlyph.open, DuoGlyph.handOver]) { glyph in
                    CoverGlyph(name: glyph, color: Theme.seat(setter), breathes: false)
                } animation: { _ in
                    .smooth(duration: 0.8).delay(1.1)
                }
            }
        }
    }
}

// MARK: - Folding (the Setter watches)

/// The Setter, now outside, watches the Copier refold their fold blind. The Setter knows the
/// fold they set, so it's shown; the live angle is not. The reveal does that.
struct CoverCopyWatchView: View {
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        let copier = engine.current?.folder ?? .a
        let setter = copier.other
        let set = engine.current?.target.degrees ?? 90
        let copierName = Text(engine.config.name(copier)).foregroundStyle(Theme.seat(copier))
        let palette = InstrumentPalette(line: .primary, faint: Color(.separator),
                                        fill: Theme.seat(setter).opacity(0.18),
                                        accent: Theme.seat(setter), label: .secondary)

        VStack(alignment: .leading, spacing: 0) {
            CoverHeader(engine.coverRoundLabel, detail: GameMode.copycat.title, systemImage: "square.on.square", live: true)
                .coverEntrance(0)

            Text("Watch \(copierName) copy your fold")
                .font(.largeTitle.bold())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .coverMasthead()
                .padding(.top, 12)
                .coverEntrance(1)

            Spacer(minLength: 12)

            VStack(alignment: .leading, spacing: 0) {
                Eyebrow("You set")
                Numeral(degrees: set, size: 88, precision: 1)
                    .fixedSize()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("You set")
            .accessibilityValue("\(set.formatted(.number.precision(.fractionLength(1)))) degrees")
            .coverEntrance(2)

            ProtractorArc(degrees: set, palette: palette)
                .frame(maxWidth: .infinity)
                .coverEntrance(3)

            Spacer(minLength: 12)
        }
    }
}
