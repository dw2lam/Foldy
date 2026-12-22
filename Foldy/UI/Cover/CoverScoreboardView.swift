import SwiftUI

/// Between rounds and at the end: who's ahead, both scores, and one line on what to do with
/// the phone.
struct CoverScoreboardView: View {
    var isFinal: Bool
    var surface: CoverSurface

    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    /// Bounces the winner's trophy once the board is up.
    @State private var celebrate = false

    var body: some View {
        let coach = engine.config.mode == .coach
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if isFinal {
                    CoverHeader(coach ? "Coach" : "Final", detail: "\(engine.config.roundCount) rounds", systemImage: "flag.checkered")
                } else {
                    CoverHeader("After round \(engine.roundNumber) of \(engine.config.roundCount)",
                                detail: engine.config.mode == .duel ? nil : engine.config.mode.title,
                                systemImage: "flag.checkered")
                }
                headline
                    .coverMasthead()
            }
            // The scores run full width, so they start below the status items.
            .coverClearsStatusBand()
            .coverEntrance(0)

            Spacer(minLength: 16)

            Group {
                if coach { teamBoard } else { duelBoard }
            }
            .coverEntrance(1)

            Spacer(minLength: 24)

            footer
                .coverEntrance(2)
        }
        .task {
            guard !isSnapshot, isFinal else { return }
            try? await Task.sleep(for: .milliseconds(450))
            celebrate = true
        }
    }

    // MARK: Headline

    private var headline: some View {
        let a = engine.score(for: .a), b = engine.score(for: .b)
        return Group {
            if engine.config.mode == .coach {
                Text(isFinal ? "Final score" : "Team total so far")
            } else if let leader = engine.leader {
                let name = Text(engine.config.name(leader)).foregroundStyle(Theme.seat(leader))
                if isFinal {
                    Text("\(name) wins")
                } else {
                    Text("\(name) leads by \(abs(a - b))")
                }
            } else {
                Text(isFinal ? "It's a tie" : "All square")
            }
        }
        .font(.largeTitle.bold())
        .lineLimit(2)
        .minimumScaleFactor(0.7)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Boards

    private var duelBoard: some View {
        HStack(alignment: .top, spacing: 20) {
            column(.a)
            Divider()
            column(.b)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// A name over a big score, with a trophy beside the winner's name at the end.
    private func column(_ seat: Seat) -> some View {
        let score = engine.score(for: seat)
        let wins = isFinal && engine.leader == seat
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(engine.config.name(seat))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if wins {
                    Image(systemName: "trophy.fill")
                        .foregroundStyle(Theme.accent)
                        .symbolEffect(.bounce, value: celebrate)
                        .accessibilityLabel("Winner")
                }
            }
            .font(.title2.weight(.semibold))
            .foregroundStyle(Theme.seat(seat))

            Text("\(score)")
                .font(Theme.numeral(96))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(score)))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var teamBoard: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("\(engine.config.name(.a)) & \(engine.config.name(.b))")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text("\(engine.teamScore)")
                .font(Theme.numeral(120))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(engine.teamScore)))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Footer

    /// One short line on what happens to the phone now.
    private var footer: some View {
        // The next round's Folder; in Copycat, its Setter, who already holds the phone.
        let next = engine.config.name(engine.nextFolder)
        // The cover faces this round's outside player.
        let outside = engine.config.name(engine.current?.reader ?? engine.nextFolder)
        let (text, symbol): (String, String) = switch (isFinal, surface, engine.config.mode) {
        case (true, .closedPhone, _): ("Open the phone for a rematch", DuoGlyph.closed)
        case (true, .accessory, _): ("Rematch from the inside", "arrow.counterclockwise")
        case (false, .closedPhone, .copycat): ("\(next) sets next. Open the phone.", DuoGlyph.closed)
        case (false, .closedPhone, _): ("Hand the phone to \(next) to open", DuoGlyph.handOver)
        // Copycat: the Setter outside copies next, and the phone stays where it is.
        case (false, .accessory, .copycat): ("\(outside) copies next. Close the phone.", DuoGlyph.close)
        case (false, .accessory, .hotCold): ("\(next) hunts next. Hand it over.", DuoGlyph.handOver)
        // This round's Reader folds next.
        case (false, .accessory, _): ("\(next) folds next. Hand it over.", DuoGlyph.handOver)
        }
        return Label {
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(Theme.accent)
        }
        .font(.title2.weight(.semibold))
    }
}
