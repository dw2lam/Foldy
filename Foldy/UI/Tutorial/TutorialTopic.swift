import SwiftUI

/// What a tutorial teaches: one of the four game modes, the Protractor tool, or `tour`, a short
/// live tour of the iPhone Duo hardware Foldy plays with (two screens, the hinge, its postures).
nonisolated enum TutorialTopic: String, CaseIterable, Identifiable, Sendable {
    case duel, coach, copycat, hotCold, protractor, tour

    var id: String { rawValue }

    init(_ mode: GameMode) {
        switch mode {
        case .duel: self = .duel
        case .coach: self = .coach
        case .copycat: self = .copycat
        case .hotCold: self = .hotCold
        }
    }

    /// The launch-argument spelling: `duel`, `coach`, `copycat`, `hotcold`, `protractor`, `tour`.
    init?(argument: String) {
        switch argument.lowercased() {
        case "duel", "foldread", "fold-read": self = .duel
        case "coach": self = .coach
        case "copycat": self = .copycat
        case "hotcold", "hot-cold": self = .hotCold
        case "protractor": self = .protractor
        case "tour", "duo", "meet": self = .tour
        default: return nil
        }
    }

    var mode: GameMode? {
        switch self {
        case .duel: .duel
        case .coach: .coach
        case .copycat: .copycat
        case .hotCold: .hotCold
        case .protractor, .tour: nil
        }
    }

    var title: String {
        switch self {
        case .protractor: "Protractor"
        case .tour: "Meet iPhone Duo"
        default: mode?.title ?? ""
        }
    }

    var symbol: String {
        switch self {
        case .protractor: "angle"
        case .tour: "iphone.duo.open.landscape" // DuoGlyph.open (DuoGlyph is main-actor)
        default: mode?.symbol ?? "questionmark"
        }
    }

    /// `@AppStorage` key that records the tutorial was seen (or skipped) once.
    var seenKey: String { "foldy.tutorialSeen.\(rawValue)" }

    var steps: [TutorialStep] {
        switch self {
        case .duel:
            [
                TutorialStep(.duelSeats, "Sit across from each other",
                             "The folder holds it open; the reader faces the cover."),
                TutorialStep(.duelFold, "Fold to the target",
                             "Fold by feel, with no numbers, then tap Lock."),
                TutorialStep(.duelRead, "Read the fold",
                             "The reader guesses the angle on the cover screen."),
                TutorialStep(.duelReveal, "See how close you were",
                             "Both screens sweep to the true angle and score it."),
                TutorialStep(.swap, "Close it and swap",
                             "Hand it over. Opening it starts the next round."),
            ]
        case .coach:
            [
                TutorialStep(.coachTeam, "Play as a team",
                             "One folds and one coaches, for one shared score."),
                TutorialStep(.coachCover, "The coach sees the numbers",
                             "The cover shows the target and the live angle."),
                TutorialStep(.coachTalk, "Talk the folder in",
                             "The folder sees no numbers, so call it: open, close, stop."),
                TutorialStep(.coachClock, "Lock before time runs out",
                             "Lock on the call, or it locks itself at zero."),
            ]
        case .copycat:
            [
                TutorialStep(.copySet, "Set a fold",
                             "The setter folds to any angle and locks it."),
                TutorialStep(.copyStudy, "Study it",
                             "The copier studies it from outside for four seconds."),
                TutorialStep(.copyFlat, "Open it flat",
                             "Open it flat and hand it to the copier."),
                TutorialStep(.copyRefold, "Copy it from memory",
                             "Refold it with no numbers, then tap Lock."),
            ]
        case .hotCold:
            [
                TutorialStep(.hotTarget, "Get a target",
                             "You see the target, but never a number."),
                TutorialStep(.hotWarmth, "Feel the warmth",
                             "The screen warms up as you get close."),
                TutorialStep(.hotHold, "Hold it to lock",
                             "Stay within 2° for a moment and it locks itself."),
                TutorialStep(.hotClock, "Beat the clock",
                             "Find it in 30 seconds, or tap Give up."),
            ]
        case .protractor:
            [
                TutorialStep(.protractorLive, "Measure any fold",
                             "The protractor reads the hinge live, to the degree."),
                TutorialStep(.protractorOutside, "Inside and outside",
                             "The cover shows the inside angle and 360° minus it."),
                TutorialStep(.protractorPins, "Pin a reading",
                             "Tap Pin to keep up to four readings."),
            ]
        case .tour:
            [
                TutorialStep(.tourScreens, "Two screens",
                             "The inside faces you; the cover faces the player across."),
                TutorialStep(.tourHinge, "The hinge is the controller",
                             "Fold it and watch: Foldy reads the angle live."),
                TutorialStep(.tourPostures, "Four postures",
                             "The one you’re holding lights up."),
            ]
        }
    }
}

/// One step: an illustration, a short title and one sentence.
nonisolated struct TutorialStep: Identifiable, Sendable {
    let scene: TutorialScene
    let title: String
    let line: String

    var id: TutorialScene { scene }

    init(_ scene: TutorialScene, _ title: String, _ line: String) {
        self.scene = scene
        self.title = title
        self.line = line
    }
}

/// Every illustration a tutorial step can show.
nonisolated enum TutorialScene: String, Sendable, Hashable {
    case duelSeats, duelFold, duelRead, duelReveal, swap
    case coachTeam, coachCover, coachTalk, coachClock
    case copySet, copyStudy, copyFlat, copyRefold
    case hotTarget, hotWarmth, hotHold, hotClock
    case protractorLive, protractorOutside, protractorPins
    case tourScreens, tourHinge, tourPostures
}
