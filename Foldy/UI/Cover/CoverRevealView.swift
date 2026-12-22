import SwiftUI

/// The reveal, outside: the true fold sweeps in and the number counts up with it, then the
/// results. Fold & Read shows the Reader's guess, Coach the team's points, Copycat the set fold
/// against the copy, and Hot & Cold how fast the target was found.
struct CoverRevealView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 0 → 1 as the fold sweeps in. The hero number counts up with it.
    @State private var progress: Double = 0
    @State private var resultsIn = false

    var body: some View {
        if let round = engine.current, let fold = round.lockedAngle {
            let p = isSnapshot ? 1 : progress
            let showResults = isSnapshot || resultsIn

            VStack(alignment: .leading, spacing: 0) {
                CoverHeader(engine.coverRoundLabel, detail: "Reveal", systemImage: "angle")
                    .coverEntrance(0)

                hero(round, fold: fold, progress: p)
                    .coverMasthead()
                    .padding(.top, 12)
                    .coverEntrance(1)

                ProtractorArc(degrees: fold * p, marks: showResults ? marks(round) : [])
                    .frame(maxWidth: .infinity)
                    // The time's-up hero is text, so give the instrument's labels some air.
                    .padding(.top, round.timedOut ? 16 : 0)
                    .coverEntrance(2)

                Spacer(minLength: 12)

                if showResults {
                    results(round)
                        .transition(reduceMotion ? AnyTransition.opacity : AnyTransition(.blurReplace).combined(with: .offset(y: 24)))
                }
            }
            .sensoryFeedback(trigger: resultsIn) { _, isIn in
                isIn ? feedback(round) : nil
            }
            // Sequenced with sleeps, not animation delays: a delayed animation still flips the
            // state at once, which would show the marks and fire the haptic before the sweep lands.
            .task {
                guard !isSnapshot else { return }
                if reduceMotion {
                    progress = 1
                    try? await Task.sleep(for: .milliseconds(250))
                } else {
                    try? await Task.sleep(for: .milliseconds(260))
                    withAnimation(.smooth(duration: 1.2)) { progress = 1 }
                    try? await Task.sleep(for: .milliseconds(1150))
                }
                guard !Task.isCancelled else { return }
                withAnimation(reduceMotion ? .smooth(duration: 0.4) : .bouncy(duration: 0.5)) { resultsIn = true }
            }
        }
    }

    // MARK: Hero

    /// The big number at the top: the fold, the copy, or how fast the target was found.
    @ViewBuilder
    private func hero(_ round: Round, fold: Double, progress p: Double) -> some View {
        switch engine.config.mode {
        case .duel, .coach:
            VStack(alignment: .leading, spacing: 0) {
                Eyebrow("The fold was")
                CountingNumeral(value: fold * p, size: 100, precision: 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The fold was")
            .accessibilityValue("\(fold.formatted(.number.precision(.fractionLength(1)))) degrees")
        case .copycat:
            VStack(alignment: .leading, spacing: 0) {
                Text("\(Text(engine.config.name(round.folder)).foregroundStyle(Theme.seat(round.folder)))'s copy")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                CountingNumeral(value: fold * p, size: 100, precision: 1)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(engine.config.name(round.folder))'s copy")
            .accessibilityValue("\(fold.formatted(.number.precision(.fractionLength(1)))) degrees")
        case .hotCold:
            if round.timedOut {
                Label {
                    Text("Time's up")
                } icon: {
                    Image(systemName: "timer").foregroundStyle(.red)
                }
                .font(.largeTitle.bold())
                .accessibilityAddTraits(.isHeader)
            } else {
                let seconds = round.elapsed ?? 0
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow("Found in")
                    CountingSeconds(value: seconds * p, size: 100)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Found in")
                .accessibilityValue("\(seconds.formatted(.number.precision(.fractionLength(1)))) seconds")
            }
        }
    }

    /// The haptic when the results land.
    private func feedback(_ round: Round) -> SensoryFeedback? {
        if engine.config.mode == .hotCold { return round.timedOut ? .warning : .success }
        let error = engine.config.mode == .duel ? round.readerError : round.folderError
        return switch error.map(Scoring.verdict(forError:)) {
        case .bullseye: .success
        case .wide: .warning
        default: nil
        }
    }

    /// Duel: the guess as a dashed ray in the Reader's color and the target as a tick.
    /// Copycat: the set fold as a dashed ray in the Setter's color. Labels only when marks are
    /// far enough apart not to print over each other.
    private func marks(_ round: Round) -> [ArcMark] {
        let target = round.target.degrees
        switch engine.config.mode {
        case .duel:
            guard let guess = round.guess else {
                return [ArcMark(degrees: target, color: .secondary, label: "Target", style: .tick)]
            }
            let apart = abs(guess - target) >= 18
            return [
                ArcMark(degrees: target, color: .secondary, label: apart ? "Target" : nil, style: .tick),
                ArcMark(degrees: guess, color: Theme.seat(round.reader),
                        label: engine.config.name(round.reader), style: .ray),
            ]
        case .coach, .hotCold:
            return [ArcMark(degrees: target, color: .secondary, label: "Target", style: .tick)]
        case .copycat:
            return [ArcMark(degrees: target, color: Theme.seat(round.reader),
                            label: engine.config.name(round.reader), style: .ray)]
        }
    }

    /// One plain row per player: name, how far off, points. The arc already shows the values.
    @ViewBuilder
    private func results(_ round: Round) -> some View {
        VStack(spacing: 14) {
            switch engine.config.mode {
            case .duel:
                resultRow(seat: round.reader, error: round.readerError, points: round.readerPoints)
                Divider()
                resultRow(seat: round.folder, error: round.folderError, points: round.folderPoints)
            case .coach:
                resultRow(name: Text("Team"), error: round.folderError, points: round.folderPoints)
            case .copycat, .hotCold:
                resultRow(seat: round.folder, error: round.folderError, points: round.folderPoints)
            }
        }
    }

    private func resultRow(seat: Seat, error: Double?, points: Int) -> some View {
        resultRow(name: Text(engine.config.name(seat)).foregroundStyle(Theme.seat(seat)), error: error, points: points)
    }

    /// "Leo   −6.0° Close        +61"
    private func resultRow(name: Text, error: Double?, points: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            name
                .font(.title2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let error {
                ErrorBadge(error: error)
                    .fixedSize()
            }
            Spacer(minLength: 8)
            CoverPoints(points: points, size: 36)
        }
        .accessibilityElement(children: .combine)
    }
}

/// "+61" in the tint, rolling up from zero when it appears.
private struct CoverPoints: View {
    var points: Int
    var size: CGFloat
    @Environment(\.isSnapshot) private var isSnapshot
    @State private var shown = 0

    var body: some View {
        Text("+\(isSnapshot ? points : shown)")
            .font(Theme.numeral(size, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(Theme.accent)
            .contentTransition(.numericText(value: Double(isSnapshot ? points : shown)))
            .fixedSize()
            .task {
                guard !isSnapshot else { return }
                try? await Task.sleep(for: .milliseconds(250))
                withAnimation(.snappy) { shown = points }
            }
            .accessibilityLabel("\(points) points")
    }
}

/// A `Numeral` whose value interpolates frame by frame, so it counts up as the protractor sweeps.
private struct CountingNumeral: View, Animatable {
    var value: Double
    var size: CGFloat
    var precision: Int

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        Numeral(degrees: value, size: size, precision: precision)
    }
}

/// `CoverSeconds` whose value interpolates frame by frame, so "Found in" counts up with the sweep.
private struct CountingSeconds: View, Animatable {
    var value: Double
    var size: CGFloat

    var animatableData: Double {
        get { value }
        set { value = newValue }
    }

    var body: some View {
        CoverSeconds(seconds: value, size: size)
    }
}
