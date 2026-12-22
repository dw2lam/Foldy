import SwiftUI

/// The hand-off between rounds. The first page says which round it is and the score; the second
/// says who holds the phone and who sits across, then Start.
struct RoundIntroView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.crease) private var crease
    @Environment(\.rootSize) private var rootSize
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var started = false
    @State private var showsHelp = false

    private var scale: CGFloat { InnerType.scale(crease: crease, rootSize: rootSize, typeSize: typeSize) }
    private var mode: GameMode { engine.config.mode }
    /// The outside player watches on the cover (always in Coach).
    private var onCover: Bool { engine.config.readerOnCover || mode == .coach }

    var body: some View {
        Group {
            if let round = engine.current {
                TwoPage {
                    roundPage(round)
                } trailing: {
                    handOffPage(round)
                }
                .innerSpread()
            }
        }
        .innerMatchExit()
        .tutorial(isPresented: $showsHelp, topic: TutorialTopic(mode))
        .sensoryFeedback(.impact(weight: .medium), trigger: started) { _, new in new }
        .onChange(of: engine.currentIndex) { started = false }
    }

    // MARK: Round page

    private func roundPage(_ round: Round) -> some View {
        InnerPage {
            // Leading-aligned, so it never reaches the status items in the top-right corner.
            HStack(spacing: 12) {
                InnerHeader(title: nil, eyebrow: mode.title)
                Button { showsHelp = true } label: {
                    // At the largest text sizes, the icon alone, so it stays one small button.
                    if typeSize >= .xxLarge {
                        Label("How to play", systemImage: "questionmark.circle").labelStyle(.iconOnly)
                    } else {
                        Label("How to play", systemImage: "questionmark.circle")
                    }
                }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .font(.subheadline.weight(.semibold))
                Spacer(minLength: 0)
            }
            .innerEntrance(1)
        } hero: {
            VStack(spacing: 16 * scale) {
                roundHero
                    .innerEntrance(2)
                scoreLine
                    .innerEntrance(3)
            }
        }
    }

    /// "Round 3 of 5" with the number as big as the page allows.
    private var roundHero: some View {
        InnerRoom(minHeight: 96, maxHeight: 240) { room in
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("Round")
                    .innerFont(.title2, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .fixedSize()
                Text("\(engine.roundNumber)")
                    .font(Theme.numeral(min(room.height / 1.15, room.width * 0.45, 210), weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(engine.roundNumber)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("of \(engine.config.roundCount)")
                    .innerFont(.title2, weight: .semibold)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Round \(engine.roundNumber) of \(engine.config.roundCount)")
        .accessibilityAddTraits(.isHeader)
    }

    /// The score so far on one line ("Mia 82 · Leo 59", or the team's total in Coach). Hidden
    /// before the first round, when there's nothing to show.
    @ViewBuilder
    private var scoreLine: some View {
        if !engine.completedRounds.isEmpty {
            Group {
                if mode.isCoop {
                    Text("Team \(Text("\(engine.teamScore)").foregroundStyle(.primary))")
                } else {
                    Text("\(InnerFmt.name(.a, engine)) \(points(.a))   ·   \(InnerFmt.name(.b, engine)) \(points(.b))")
                }
            }
            .innerFont(.title2, weight: .semibold)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .contentTransition(.numericText())
            .accessibilityLabel(mode.isCoop ? "Team score \(engine.teamScore)"
                : "\(engine.config.name(.a)) \(engine.score(for: .a)), \(engine.config.name(.b)) \(engine.score(for: .b))")
        }
    }

    private func points(_ seat: Seat) -> Text {
        Text("\(engine.score(for: seat))").foregroundStyle(.primary)
    }

    // MARK: Hand-off page

    private func handOffPage(_ round: Round) -> some View {
        let line = InnerRole.lineup(mode: mode, folder: round.folder)
        let holder = line[0].seat, across = line[1].seat
        return InnerPage {
            VStack(alignment: .leading, spacing: 36 * scale) {
                placeRow(holder, glyph: line[0].role.glyph, detail: holderDetail)
                    .innerEntrance(2)
                placeRow(across, glyph: DuoGlyph.openOutside, detail: acrossDetail)
                    .innerEntrance(3)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        } footer: {
            Button {
                guard !started else { return }
                withAnimation(.snappy) { started = true }
                engine.beginFolding()
            } label: {
                Label("Start round", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.extraLarge)
            .disabled(started || engine.phase != .intro)
            .accessibilityHint(mode == .copycat ? "\(engine.config.name(holder)) sets the fold" : "\(engine.folderName) starts folding")
            .innerEntrance(4)
        }
    }

    /// One player's place at the table: Apple's iPhone Duo glyph for which side of the phone
    /// they face (the open inside for the holder, the outside for the player across), their
    /// name, and what they do, in a few words.
    private func placeRow(_ seat: Seat, glyph: String, detail: String) -> some View {
        HStack(spacing: 22) {
            InnerDuo(glyph, size: 56 * scale, tint: Theme.seat(seat))
                .frame(width: 90 * scale)
            VStack(alignment: .leading, spacing: 2) {
                Text(engine.config.name(seat))
                    .innerFont(.largeTitle)
                    .foregroundStyle(Theme.seat(seat))
                Text(detail)
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var holderDetail: String {
        mode == .copycat ? "Holds the phone, sets a fold" : "Holds the phone and folds"
    }

    private var acrossDetail: String {
        switch mode {
        case .duel: onCover ? "Sits across, reads the cover" : "Sits across, then guesses"
        case .coach: "Sits across and coaches"
        case .copycat: "Sits across, then copies"
        case .hotCold: "Sits across and watches"
        }
    }
}
