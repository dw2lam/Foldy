import SwiftUI
import UIKit

/// End of the match: the winner and both scores (or the team total) on one page, every round as
/// a table on the other. Hot & Cold's table adds each find's time; Copycat's pairs each set fold
/// with its copy.
struct RecapView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.crease) private var crease
    @Environment(\.rootSize) private var rootSize
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var appeared = false

    private var shape: InnerPageShape { InnerPageShape(crease) }
    private var scale: CGFloat { InnerType.scale(crease: crease, rootSize: rootSize, typeSize: typeSize) }
    private var mode: GameMode { engine.config.mode }
    private var isCoach: Bool { mode == .coach }

    var body: some View {
        TwoPage {
            resultPage
        } trailing: {
            roundsPage
        }
        .innerSpread()
        .innerMatchExit()
        .onAppear { appeared = true }
    }

    // MARK: Result page

    private var resultPage: some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: summary)
                .innerEntrance(1)
        } hero: {
            if isCoach {
                headline
                    .innerEntrance(2)
            } else {
                let layout = shape.isWide
                    ? AnyLayout(HStackLayout(alignment: .center, spacing: 36))
                    : AnyLayout(VStackLayout(alignment: .center, spacing: 32 * scale))
                layout {
                    headline
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .innerEntrance(2)
                    InnerScoreboard(showsLeader: false)
                        .frame(maxWidth: shape.isWide ? 300 : .infinity)
                        .innerEntrance(3)
                }
            }
        } footer: {
            actions
                .innerEntrance(4)
        }
    }

    private var summary: String {
        "\(engine.completedRounds.count) rounds · \(mode.title)"
    }

    /// The winner (or the team total), as big as the page allows.
    @ViewBuilder
    private var headline: some View {
        if isCoach {
            VStack(spacing: 4) {
                Text("Team total")
                    .innerFont(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
                Text("\(engine.teamScore)")
                    .font(Theme.numeral(120 * scale, weight: .bold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(engine.teamScore)))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text("out of \(engine.completedRounds.count * InnerFmt.perfectRound)")
                    .font(.title3)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .accessibilityElement(children: .combine)
        } else {
            VStack(spacing: 16) {
                InnerRoom(minHeight: 72, maxHeight: 170) { room in
                    let side = min(room.width, room.height)
                    Image(systemName: "trophy.fill")
                        .font(.system(size: side * 0.5, weight: .semibold))
                        .foregroundStyle(engine.leader.map(Theme.seat) ?? Theme.accent)
                        .symbolEffect(.bounce, value: appeared)
                        .frame(width: side, height: side)
                        .background((engine.leader.map(Theme.seat) ?? Theme.accent).opacity(0.14), in: .circle)
                }
                .accessibilityHidden(true)
                Group {
                    if let winner = engine.leader {
                        Text("\(InnerFmt.name(winner, engine)) wins")
                    } else {
                        Text("Dead heat")
                    }
                }
                .innerFont(.largeTitle)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private var actions: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Button {
                    engine.rematch()
                } label: {
                    Label("Rematch", systemImage: "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)

                Button("Lobby") { engine.backToLobby() }
                    .buttonStyle(.glass)
                    .controlSize(.extraLarge)
            }
        }
    }

    // MARK: Rounds page

    private var roundsPage: some View {
        InnerPage {
            InnerHeader("Round by round")
                .innerEntrance(1)
        } hero: {
            InnerPageReader { room in
                table(spacing: rowSpacing(room))
            }
            .innerEntrance(2)
        }
    }

    /// The table at the largest type that fits the page's width, so every column steps down
    /// together instead of some cells shrinking on their own.
    private func table(spacing: CGFloat) -> some View {
        ViewThatFits(in: .horizontal) {
            table(spacing: spacing, level: 0)
            table(spacing: spacing, level: 1)
            table(spacing: spacing, level: 2)
            table(spacing: spacing, level: 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: Theme.corner))
    }

    /// Row text, a step at a time, as the page's width allows.
    private func rowFont(_ level: Int) -> Font {
        let styles: [Font] = [.title3, .body, .subheadline, .footnote]
        return styles[min(level, 3)]
    }

    private func headerFont(_ level: Int) -> Font {
        let styles: [Font] = [.body, .subheadline, .footnote, .caption]
        return styles[min(level, 3)].weight(.semibold)
    }

    private func table(spacing: CGFloat, level: Int) -> some View {
        Grid(alignment: .leading, horizontalSpacing: shape.isWide ? 20 : 10, verticalSpacing: spacing) {
            GridRow { headerCells }
                .font(headerFont(level))
                .accessibilityHidden(true)

            ForEach(engine.completedRounds) { round in
                Divider()
                row(round, level: level)
                    .font(rowFont(level))
            }
        }
        .lineLimit(1)
        // At the smallest step the numbers keep their size and only the target name truncates.
        .padding(.horizontal, 20)
        .padding(.vertical, 18)
    }

    @ViewBuilder
    private var headerCells: some View {
        header("#")
        switch mode {
        case .duel:
            header("Target")
            header("Fold").gridColumnAlignment(.trailing)
            header("Guess").gridColumnAlignment(.trailing)
            nameHeader(.a)
            nameHeader(.b)
        case .coach:
            header("Target")
            header("Fold").gridColumnAlignment(.trailing)
            header("Off by").gridColumnAlignment(.trailing)
            header("Points").gridColumnAlignment(.trailing)
        case .copycat:
            header("Copier")
            header("Set").gridColumnAlignment(.trailing)
            header("Copy").gridColumnAlignment(.trailing)
            header("Off by").gridColumnAlignment(.trailing)
            header("Points").gridColumnAlignment(.trailing)
        case .hotCold:
            header("Player")
            header("Target")
            header("Time").gridColumnAlignment(.trailing)
            header("Points").gridColumnAlignment(.trailing)
        }
    }

    /// Rows open up to fill the page's free area, which the table has to itself.
    private func rowSpacing(_ room: CGSize) -> CGFloat {
        let rows = CGFloat(engine.completedRounds.count + 1)
        // Free height, less the padding and each row's own line. A title3 line is about 24 pt
        // at the default size and grows with Dynamic Type.
        let line = (24 * UIFontMetrics(forTextStyle: .title3).scaledValue(for: 20, compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(typeSize))) / 20).rounded()
        let free = engine.completedRounds.isEmpty ? 0 : (room.height - 36 - rows * line)
        // Each row and its divider are separate grid rows: 2 gaps per round.
        return min(max(free / max(2 * rows - 2, 1), 6), 20).rounded(.down)
    }

    private func header(_ text: String) -> some View {
        Text(text)
            .foregroundStyle(.secondary)
            .lineLimit(1)
    }

    private func nameHeader(_ seat: Seat) -> some View {
        Text(engine.config.name(seat))
            .foregroundStyle(Theme.seat(seat))
            .lineLimit(1)
            .gridColumnAlignment(.trailing)
    }

    private func row(_ round: Round, level: Int) -> some View {
        GridRow {
            Text("\(round.index + 1)")
                .foregroundStyle(.secondary)
                .monospacedDigit()
                .fixedSize()
            switch mode {
            case .duel:
                targetCell(round, level: level)
                Text(round.lockedAngle.map { InnerFmt.fixed($0) } ?? "—").monospacedDigit()
                .fixedSize()
                Text(round.guess.map { InnerFmt.fixed($0) } ?? "—").monospacedDigit()
                .fixedSize()
                pointsCell(points(for: .a, in: round), highlight: points(for: .a, in: round) > 100)
                pointsCell(points(for: .b, in: round), highlight: points(for: .b, in: round) > 100)
            case .coach:
                targetCell(round, level: level)
                Text(round.lockedAngle.map { InnerFmt.fixed($0) } ?? "—").monospacedDigit()
                .fixedSize()
                offCell(round)
                pointsCell(round.folderPoints, highlight: round.folderPoints > 100)
            case .copycat:
                nameCell(round.folder, level: level)
                Text(InnerFmt.fixed(round.target.degrees)).monospacedDigit()
                .fixedSize()
                Text(round.lockedAngle.map { InnerFmt.fixed($0) } ?? "—").monospacedDigit()
                .fixedSize()
                offCell(round)
                pointsCell(round.folderPoints, highlight: round.folderPoints > 100)
            case .hotCold:
                // One flexible column per table, or the grid overruns its page.
                nameCell(round.folder, level: level, flexible: false)
                targetCell(round, level: level)
                Text(round.timedOut ? "Time's up" : (round.elapsed.map(InnerFmt.seconds) ?? "—"))
                    .monospacedDigit()
                .fixedSize()
                    .foregroundStyle(round.timedOut ? Color.orange : .primary)
                    .lineLimit(1)
                pointsCell(round.folderPoints, highlight: round.elapsed == fastestElapsed && !round.timedOut)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(rowLabel(round))
    }

    private var fastestElapsed: TimeInterval? {
        engine.completedRounds.filter { !$0.timedOut }.compactMap(\.elapsed).min()
    }

    /// Names keep their full width until the smallest step, so the table steps down a size
    /// instead of truncating them.
    private func targetCell(_ round: Round, level: Int) -> some View {
        Text(round.target.title)
            .lineLimit(1)
            .fixedSize(horizontal: level < 3, vertical: false)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func nameCell(_ seat: Seat, level: Int, flexible: Bool = true) -> some View {
        Text(engine.config.name(seat))
            .fontWeight(.medium)
            .foregroundStyle(Theme.seat(seat))
            .lineLimit(1)
            .fixedSize(horizontal: level < 3, vertical: false)
            .frame(maxWidth: flexible ? .infinity : nil, alignment: .leading)
    }

    private func offCell(_ round: Round) -> some View {
        Text(round.folderError.map { InnerFmt.signed($0) } ?? "—")
            .monospacedDigit()
                .fixedSize()
            .foregroundStyle(.secondary)
    }

    private func points(for seat: Seat, in round: Round) -> Int {
        var p = 0
        if round.folder == seat { p += round.folderPoints }
        if round.reader == seat { p += round.readerPoints }
        return p
    }

    private func pointsCell(_ points: Int, highlight: Bool) -> some View {
        Text("\(points)")
            .fontWeight(highlight ? .bold : .medium)
            .monospacedDigit()
                .fixedSize()
            .foregroundStyle(highlight ? Theme.accent : .primary)
    }

    private func rowLabel(_ round: Round) -> String {
        var parts = ["Round \(round.index + 1)"]
        switch mode {
        case .copycat:
            parts.append("\(engine.config.name(round.reader)) set \(InnerFmt.fixed(round.target.degrees))")
            if let a = round.lockedAngle { parts.append("\(engine.config.name(round.folder)) copied \(InnerFmt.fixed(a))") }
        case .hotCold:
            parts.append("\(engine.config.name(round.folder)), target \(round.target.title)")
            if round.timedOut { parts.append("time ran out") } else if let e = round.elapsed { parts.append("found in \(InnerFmt.seconds(e))") }
        default:
            parts.append("target \(round.target.title)")
            if let a = round.lockedAngle { parts.append("folded \(InnerFmt.fixed(a))") }
            if mode == .duel, let g = round.guess { parts.append("guessed \(InnerFmt.fixed(g))") }
        }
        parts.append("\(engine.config.name(round.folder)) \(round.folderPoints) points")
        if mode == .duel { parts.append("\(engine.config.name(round.reader)) \(round.readerPoints) points") }
        return parts.joined(separator: ", ")
    }
}
