import SwiftUI
import UIKit

/// Both players see the truth: a protractor sweeps from the crease up to the real fold, with the
/// target (and the guess, or the Setter's fold) marked, and each player's error and points.
struct RevealView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(ReactionCam.self) private var camera
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.crease) private var crease
    @Environment(\.rootSize) private var rootSize
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var sweep: Double = 0
    @State private var arcOpacity: Double = 0
    @State private var settled = false

    private var shape: InnerPageShape { InnerPageShape(crease) }
    private var mode: GameMode { engine.config.mode }

    private var scale: CGFloat { InnerType.scale(crease: crease, rootSize: rootSize, typeSize: typeSize) }
    /// On its side the arc fills the lower band across both pages; upright it rises from the
    /// crease and fills the top page, and the number moves down beside the results.
    private var arc: InnerArcLayout { InnerArcLayout(shape: shape, baseline: 0.95, radius: 270) }

    /// The true fold in the primary color, so the accent stays the target's color.
    private static let palette = InstrumentPalette(line: .primary, faint: Color(.separator), fill: Color.primary.opacity(0.07),
                                                   accent: .primary, label: .secondary)

    var body: some View {
        Group {
            if let round = engine.current, let locked = round.lockedAngle {
                spread(round, locked: locked)
            }
        }
        .innerMatchExit()
    }

    private var isSettled: Bool { settled || isSnapshot }

    private func spread(_ round: Round, locked: Double) -> some View {
        let shown = (isSnapshot || reduceMotion) ? locked : sweep
        return ZStack {
            ZStack {
                ProtractorArc(degrees: shown, marks: marks(round), palette: Self.palette)
                InnerArcLabels(items: labels(round), large: true)
                    .opacity(isSettled ? 1 : 0)
                    .animation(.smooth(duration: 0.4), value: isSettled)
            }
            .anchoredOnCrease(width: arc.width, baseline: arc.baseline)
            .opacity(isSnapshot || !reduceMotion ? 1 : arcOpacity)
            .allowsHitTesting(false)

            TwoPage {
                foldPage(round, shown: shown)
            } trailing: {
                resultsPage(round)
            }
            .innerSpread()
        }
        .sensoryFeedback(trigger: settled) { _, new in new ? feedback(round) : nil }
        .onAppear {
            guard !isSnapshot else { return }
            if reduceMotion {
                withAnimation(.smooth(duration: 0.5)) { arcOpacity = 1 }
            } else {
                withAnimation(.spring(duration: 1.2, bounce: 0.18)) { sweep = locked }
            }
            Task {
                try? await Task.sleep(for: .seconds(reduceMotion ? 0.4 : 0.9))
                withAnimation(.smooth(duration: 0.6)) { settled = true }
            }
        }
    }

    // MARK: Fold page

    /// Tall: the number over the arc. Wide: the arc has the page to itself.
    private func foldPage(_ round: Round, shown: Double) -> some View {
        InnerPage(reservedBottom: arc.reserve(.leading, screenHeight: rootSize.height), scrolls: false) {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            if !shape.isWide {
                readoutBlock(round, shown: shown)
                    .innerEntrance(2)
            }
        }
    }

    /// The number, with the reader's photo beside it when there is one (under it upright, where
    /// the number shares its page with the results).
    @ViewBuilder
    private func readoutBlock(_ round: Round, shown: Double) -> some View {
        let caption = "\(engine.config.name(round.reader))'s reaction"
        if shape.isWide {
            VStack(spacing: 12) {
                foldReadout(round, shown: shown)
                if let photo = reactionPhoto(round) {
                    ReactionPhoto(image: photo, caption: caption, side: 76, captionBeside: true)
                }
            }
        } else {
            HStack(alignment: .center, spacing: 20) {
                foldReadout(round, shown: shown)
                if let photo = reactionPhoto(round) {
                    ReactionPhoto(image: photo, caption: caption, side: 110)
                }
            }
        }
    }

    private func foldReadout(_ round: Round, shown: Double) -> some View {
        InnerFitNumeral(degrees: shown, precision: 1, minHeight: 96, max: 150, sample: "188.8°") {
            Eyebrow(mode == .copycat ? "The copy was" : "The fold was")
        } below: {
            Group {
                if hasBullseye(round), isSettled {
                    Label("Bullseye", systemImage: "scope")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .symbolEffect(.bounce, value: settled)
                } else {
                    subline(round)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            .transition(.blurReplace)
            .padding(.top, 2)
            .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
        .animation(.smooth(duration: 0.4), value: isSettled)
    }

    /// One line of context under the number.
    private func subline(_ round: Round) -> Text {
        switch mode {
        case .copycat:
            Text("Copy of \(InnerFmt.name(round.reader, engine))'s \(InnerFmt.fixed(round.target.degrees))")
        default:
            round.target.showsNumber
                ? Text("Target was \(InnerFmt.degrees(round.target.degrees))")
                : Text("Target: \(round.target.title), \(InnerFmt.degrees(round.target.degrees))")
        }
    }

    private func reactionPhoto(_ round: Round) -> UIImage? {
        if let photo = camera.reaction(for: round.index) { return photo }
        #if DEBUG
        // `-FoldyDemoReaction 1` stands in a placeholder so the photo layout can be checked
        // on a simulator, which has no camera.
        if UserDefaults.standard.bool(forKey: "FoldyDemoReaction") { return ReactionPhoto.placeholder }
        #endif
        return nil
    }

    // MARK: Results page

    private func resultsPage(_ round: Round) -> some View {
        InnerPage(reservedBottom: arc.reserve(.trailing, screenHeight: rootSize.height), scrolls: false) {
            InnerHeader(mode.isCoop ? "Team result" : "Results")
                .innerEntrance(1)
        } hero: {
            if shape.isWide {
                // Upright the arc fills the top page, so the number sits here beside the results.
                HStack(alignment: .center, spacing: 32) {
                    readoutBlock(round, shown: (isSnapshot || reduceMotion) ? (round.lockedAngle ?? 0) : sweep)
                        .innerEntrance(2)
                    fittedResults(round)
                        .frame(maxWidth: 320)
                }
            } else {
                fittedResults(round)
                    .frame(maxHeight: .infinity)
            }
        } footer: {
            HStack {
                Spacer(minLength: 0)
                Button {
                    engine.advanceFromReveal()
                } label: {
                    Text(engine.isLastRound ? "See final results" : "Continue")
                        .padding(.horizontal, 12)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
            }
            .innerEntrance(5)
        }
    }

    /// The results at the reader's text size when they fit above the arc, or a step smaller at
    /// the largest sizes, so the rows shrink together instead of one title squeezing on its own.
    private func fittedResults(_ round: Round) -> some View {
        ViewThatFits(in: .vertical) {
            results(round)
            results(round)
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
            results(round)
                .dynamicTypeSize(...DynamicTypeSize.large)
        }
    }

    @ViewBuilder
    private func results(_ round: Round) -> some View {
        switch mode {
        case .duel:
            pair(folderResult(round), readerResult(round))
        case .coach:
            pair(folderResult(round), teamResult)
        case .copycat:
            resultRow(name: engine.config.name(round.folder), verb: "copied", seat: round.folder,
                      error: round.folderError, points: round.folderPoints)
                .accessibilityHint("\(engine.config.name(round.reader)) set \(InnerFmt.fixed(round.target.degrees))")
                .innerEntrance(2)
        case .hotCold:
            hotColdResult(round)
        }
    }

    /// Two result rows, stacked with a divider.
    private func pair(_ first: some View, _ second: some View) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            first.innerEntrance(2)
            Divider().innerEntrance(3)
            second.innerEntrance(3)
        }
    }

    private func hotColdResult(_ round: Round) -> some View {
        let seconds = round.elapsed ?? MatchEngine.hotColdLimit
        return VStack(alignment: .leading, spacing: 16) {
            Group {
                if round.timedOut {
                    Label("Time's up", systemImage: "timer")
                        .foregroundStyle(.red)
                } else {
                    Label("Found in \(InnerFmt.seconds(seconds))", systemImage: "flame.fill")
                        .foregroundStyle(Theme.accent)
                }
            }
            .innerFont(.title2)
            .symbolEffect(.bounce, value: settled)
            .innerEntrance(2)
            resultRow(name: engine.config.name(round.folder), verb: "folded", seat: round.folder,
                      error: round.folderError, points: round.folderPoints)
                .innerEntrance(3)
        }
    }

    private func folderResult(_ round: Round) -> some View {
        resultRow(name: engine.config.name(round.folder), verb: "folded", seat: round.folder,
                  error: round.folderError, points: round.folderPoints)
            .accessibilityHint("Target \(InnerFmt.fixed(round.target.degrees))")
    }

    private func readerResult(_ round: Round) -> some View {
        resultRow(name: engine.config.name(round.reader), verb: "read", seat: round.reader,
                  error: round.readerError, points: round.readerPoints)
            .accessibilityHint("Guessed \(round.guess.map { InnerFmt.fixed($0) } ?? "nothing")")
    }

    /// One clean row: "Mia folded   +4.2° Close   +70". When the page is too narrow for one
    /// line, the error drops under the name and the points stay on the right.
    private func resultRow(name: String, verb: String, seat: Seat, error: Double?, points: Int) -> some View {
        let shown = isSettled ? points : 0
        let title = Text("\(Text(name).foregroundStyle(Theme.seat(seat))) \(verb)")
            .font(.title3.weight(.semibold))
        let score = Text("+\(shown)")
            .font(Theme.numeral(30 * scale))
            .monospacedDigit()
        return ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 12) {
                title.lineLimit(1).fixedSize()
                Spacer(minLength: 8)
                if let error { ErrorBadge(error: error).fixedSize() }
                score.fixedSize()
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    title.lineLimit(1).minimumScaleFactor(0.8)
                    if let error { ErrorBadge(error: error) }
                }
                .layoutPriority(1)
                Spacer(minLength: 8)
                score.fixedSize()
            }
        }
        .contentTransition(.numericText(value: Double(shown)))
        .animation(.smooth(duration: 0.8), value: shown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(name) \(verb)")
        .accessibilityValue("\(error.map { InnerFmt.signed($0) + ", " } ?? "")\(points) points")
    }

    private var teamResult: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Team total")
                .font(.title3.weight(.semibold))
            Spacer(minLength: 8)
            Text("\(engine.teamScore)")
                .font(Theme.numeral(30 * scale))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(engine.teamScore)))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Marks

    /// Copycat marks the Setter's fold in their seat color; everything else marks the target in the accent.
    private func targetColor(_ round: Round) -> Color {
        mode == .copycat ? Theme.seat(round.reader) : Theme.accent
    }

    private func marks(_ round: Round) -> [ArcMark] {
        var m = [ArcMark(degrees: round.target.degrees, color: targetColor(round), label: nil, style: .tick)]
        if mode == .duel, let guess = round.guess {
            m.append(ArcMark(degrees: guess, color: Theme.seat(round.reader), label: nil, style: .ray))
        }
        return m
    }

    private func labels(_ round: Round) -> [InnerArcLabels.Item] {
        // The arc label names a shape or ghost target, so the result rows don't have to.
        let targetText: String = switch round.target.kind {
        case .shape(let s): s.title
        case .ghost: "Last fold"
        case .copy(let seat): "\(engine.config.name(seat)) set"
        case .number: "Target"
        }
        var items = [InnerArcLabels.Item(text: targetText, degrees: round.target.degrees, color: targetColor(round))]
        if mode == .duel, let guess = round.guess {
            items.append(.init(text: "Guess", degrees: guess, color: Theme.seat(round.reader)))
        }
        if let locked = round.lockedAngle {
            items.append(.init(text: mode == .copycat ? "Copy" : "Fold", degrees: locked, color: .primary))
        }
        return items
    }

    private func verdicts(_ round: Round) -> [Scoring.Verdict] {
        var v: [Scoring.Verdict] = []
        if let e = round.folderError { v.append(Scoring.verdict(forError: e)) }
        if mode == .duel, let e = round.readerError { v.append(Scoring.verdict(forError: e)) }
        return v
    }

    private func hasBullseye(_ round: Round) -> Bool {
        verdicts(round).contains(.bullseye)
    }

    private func feedback(_ round: Round) -> SensoryFeedback? {
        if mode == .hotCold { return round.timedOut ? .warning : .success }
        let v = verdicts(round)
        if v.contains(.bullseye) || v.contains(.sharp) { return .success }
        if v.contains(.wide) { return .warning }
        return .impact(weight: .light)
    }
}

/// The Reader's face at the reveal: a rounded photo with a caption.
private struct ReactionPhoto: View {
    let image: UIImage
    let caption: String
    var side: CGFloat = 112
    /// The caption to the right of the photo instead of under it.
    var captionBeside = false

    var body: some View {
        let layout = captionBeside
            ? AnyLayout(HStackLayout(alignment: .center, spacing: 12))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
        layout {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: side, height: side)
                .clipShape(.rect(cornerRadius: 20))
            Text(caption)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
                .frame(width: captionBeside ? nil : side, alignment: .leading)
                .fixedSize(horizontal: captionBeside, vertical: false)
        }
        .transition(.blurReplace)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Photo: \(caption)")
    }

    #if DEBUG
    static let placeholder: UIImage = {
        let size = CGSize(width: 240, height: 240)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            UIColor.systemTeal.withAlphaComponent(0.35).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let config = UIImage.SymbolConfiguration(pointSize: 120, weight: .regular)
            if let face = UIImage(systemName: "face.smiling", withConfiguration: config)?
                .withTintColor(.white, renderingMode: .alwaysOriginal) {
                face.draw(in: CGRect(x: (size.width - face.size.width) / 2, y: (size.height - face.size.height) / 2,
                                     width: face.size.width, height: face.size.height))
            }
        }
    }()
    #endif
}
