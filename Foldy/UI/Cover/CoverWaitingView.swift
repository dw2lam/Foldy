import SwiftUI

// MARK: - Intro

/// Round card, outside: tells the person across the table what their job is this round.
struct CoverIntroView: View {
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        let card = IntroCard(engine: engine)
        CoverStage(header: CoverHeader(engine.coverRoundLabel, detail: engine.config.mode.title, systemImage: "angle"),
                   title: card.title, line: Text(card.line)) {
            // Apple's iPhone Duo from outside: whoever reads this is across the table.
            CoverGlyph(name: DuoGlyph.openOutside, color: card.color)
        }
    }

    /// The wording for each mode. The cover always faces the player outside the fold.
    private struct IntroCard {
        var color: Color
        var title: Text
        var line: String

        @MainActor
        init(engine: MatchEngine) {
            let folder = engine.current?.folder ?? .a
            let reader = folder.other
            let folderName = engine.config.name(folder)
            let readerName = engine.config.name(reader)
            let readerText = Text(readerName).foregroundStyle(Theme.seat(reader))

            switch engine.config.mode {
            case .duel:
                color = Theme.seat(reader)
                title = Text("\(readerText), watch the fold")
                line = "Then guess the angle here."
            case .coach:
                color = Theme.seat(reader)
                title = Text("\(readerText), you're the coach")
                line = "Talk \(folderName) to the target."
            case .copycat:
                // The Copier is outside; the Setter holds the phone.
                let copier = Text(folderName).foregroundStyle(Theme.seat(folder))
                color = Theme.seat(folder)
                title = Text("\(copier), you copy this round")
                line = "Study \(readerName)'s fold, then refold it."
            case .hotCold:
                let hunter = Text(folderName).foregroundStyle(Theme.seat(folder))
                color = Theme.seat(reader)
                title = Text("Watch \(hunter) hunt")
                line = "\(folderName) finds the target by warmth."
            }
        }
    }
}

// MARK: - Folding (duel)

/// The Reader waits while the Folder folds. Deliberately shows no angle at all.
struct CoverFoldingView: View {
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        let folder = engine.current?.folder ?? .a
        let reader = folder.other
        CoverStage(header: CoverHeader(engine.coverRoundLabel, detail: "Fold & Read", systemImage: "angle"),
                   title: Text("Watch the fold"),
                   line: Text("You'll guess once \(engine.config.name(folder)) locks it.")) {
            CoverGlyph(name: DuoGlyph.openOutside, color: Theme.seat(reader))
        }
    }
}

// MARK: - Inside reading

/// Inside play: the Reader guesses on the inner screen, so the cover only says so.
struct CoverInsideReadingView: View {
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        let reader = engine.current?.reader ?? .b
        CoverStage(header: CoverHeader(engine.coverRoundLabel, detail: "Inside play", systemImage: "angle"),
                   title: Text("\(Text(engine.config.name(reader)).foregroundStyle(Theme.seat(reader))) is guessing inside"),
                   line: Text("Leave the hinge as it is.")) {
            // The phone was passed over still folded.
            CoverGlyph(name: DuoGlyph.partial, color: Theme.seat(reader))
        }
    }
}

// MARK: - Closed phone, mid-round

/// The phone was shut in the middle of a round.
struct CoverClosedView: View {
    var title: String
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        CoverStage(header: header, title: Text(title), line: detail.map { Text($0) }) {
            CoverGlyph(name: DuoGlyph.closed)
        }
    }

    private var header: CoverHeader {
        engine.phase == .protractor
            ? CoverHeader("Protractor", systemImage: "angle")
            : CoverHeader(engine.coverRoundLabel, detail: engine.config.mode.title, systemImage: "angle")
    }

    /// Where the round was when the phone was shut, in a few words.
    private var detail: String? {
        guard engine.phase != .protractor else { return nil }
        // In Copycat the folder is the Copier and the reader is the Setter.
        let folder = engine.folderName
        let reader = engine.readerName
        switch (engine.config.mode, engine.phase) {
        case (_, .reveal):
            return "The reveal is waiting inside."
        case (.duel, .reading):
            return "\(reader) reads \(folder)'s fold next."
        case (.duel, _):
            return "\(folder) folds and \(reader) reads."
        case (.coach, _):
            return "\(folder) folds and \(reader) coaches."
        case (.copycat, .study):
            return "\(folder) is studying \(reader)'s fold."
        case (.copycat, .reset):
            return "Open it flat for \(folder)."
        case (.copycat, .folding):
            return "\(folder) is copying from memory."
        case (.copycat, _):
            return "\(reader) sets a fold, \(folder) copies it."
        case (.hotCold, .folding):
            return "\(folder)'s clock is still running."
        case (.hotCold, _):
            return "\(folder) hunts and \(reader) watches."
        }
    }
}
