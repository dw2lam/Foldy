import Foundation
import Observation

nonisolated enum GameMode: String, CaseIterable, Codable, Sendable {
    /// Fold & Read: the Folder folds blind to a target, the Reader judges the fold by eye. Competitive.
    case duel
    /// The outside player sees the target and the live angle and talks the Folder in. Co-op.
    case coach
    /// One player sets any fold, the other studies it from outside, then refolds it from memory.
    case copycat
    /// Fold to a target against the clock with no numbers, only warmth and haptics. Fastest wins.
    case hotCold

    var title: String {
        switch self {
        case .duel: "Fold & Read"
        case .coach: "Coach"
        case .copycat: "Copycat"
        case .hotCold: "Hot & Cold"
        }
    }

    /// One line for the mode picker.
    var summary: String {
        switch self {
        case .duel: "One folds blind to a target. The other reads the fold by eye."
        case .coach: "Work together. The outside player sees the angle and talks the folder in."
        case .copycat: "One sets a fold, the other studies it, then refolds it from memory."
        case .hotCold: "Fold to the target with no numbers. It warms up as you get close. Be quick."
        }
    }

    /// SF Symbol for the mode.
    var symbol: String {
        switch self {
        case .duel: "eye"
        case .coach: "megaphone"
        case .copycat: "square.on.square"
        case .hotCold: "flame"
        }
    }

    /// Co-op modes share one score.
    var isCoop: Bool { self == .coach }
}

nonisolated enum Phase: String, Sendable {
    case lobby
    /// Free measuring, outside any match.
    case protractor
    /// Round card: who does what.
    case intro
    /// Copycat: the Setter folds any angle and locks it.
    case setting
    /// Copycat: the Copier studies the Setter's fold for a few seconds.
    case study
    /// Copycat: the Setter opens the phone flat and hands it to the Copier.
    case reset
    /// The Folder (or Copier) folds and locks. Coach: the coach talks them in. Hot & Cold: against the clock.
    case folding
    /// Fold & Read only: the fold is locked and the Reader judges it.
    case reading
    case reveal
    /// Close the phone and hand it over.
    case swap
    case recap
}

nonisolated enum Seat: Int, CaseIterable, Codable, Sendable {
    case a = 0, b = 1
    var other: Seat { self == .a ? .b : .a }
}

nonisolated struct MatchConfig: Equatable, Sendable {
    var mode: GameMode = .duel
    /// 5, 7 or 10.
    var roundCount = 5
    var names = ["Player 1", "Player 2"]
    /// Use the cover screen for the player outside. Off = Inside play: in Fold & Read the phone is
    /// passed, still folded, and the Reader guesses on the inner screen.
    var readerOnCover = true
    /// Show live degrees on the inner screen all the time (practice / casual).
    var numbersInside = false
    var coachSeconds: TimeInterval = 20

    static let roundChoices = [5, 7, 10]

    func name(_ seat: Seat) -> String {
        let n = names[seat.rawValue].trimmingCharacters(in: .whitespaces)
        return n.isEmpty ? (seat == .a ? "Player 1" : "Player 2") : n
    }
}

nonisolated struct Round: Identifiable, Equatable, Sendable {
    let index: Int
    let mode: GameMode
    /// The scored player: Folder in Fold & Read, Coach and Hot & Cold; the Copier in Copycat.
    let folder: Seat
    /// In Copycat this is set when the Setter locks their fold.
    var target: Target
    var lockedAngle: Double?
    var guess: Double?
    /// Seconds from the start of the fold to the lock.
    var elapsed: TimeInterval?

    var id: Int { index }
    /// The other player: Reader, Coach, Setter, or the spectator in Hot & Cold.
    var reader: Seat { folder.other }

    /// Signed: positive means the fold went past the target.
    var folderError: Double? { lockedAngle.map { $0 - target.degrees } }
    /// Signed: positive means the Reader guessed too wide.
    var readerError: Double? {
        guard let lockedAngle, let guess else { return nil }
        return guess - lockedAngle
    }
    /// Hot & Cold only: the clock ran out before the fold found the target.
    var timedOut: Bool {
        guard mode == .hotCold, let elapsed else { return false }
        return elapsed >= MatchEngine.hotColdLimit
    }
    var folderPoints: Int {
        guard let folderError else { return 0 }
        if mode == .hotCold, let elapsed {
            return timedOut ? Scoring.points(forError: folderError) / 2 : Scoring.speedPoints(seconds: elapsed)
        }
        return Scoring.points(forError: folderError)
    }
    var readerPoints: Int {
        guard mode == .duel else { return 0 }
        return readerError.map(Scoring.points(forError:)) ?? 0
    }
    var isComplete: Bool { lockedAngle != nil }
}

/// The whole game as a small state machine. No UI, so it can be unit tested.
///
/// lobby → intro → [setting → study → reset →] folding → (reading) → reveal → swap → intro … → recap
@Observable
final class MatchEngine {
    var config = MatchConfig()
    private(set) var phase: Phase = .lobby
    private(set) var rounds: [Round] = []
    private(set) var currentIndex = 0
    /// When the current fold started; drives the coach and Hot & Cold clocks.
    private(set) var foldStartedAt: Date?
    /// When the Copycat study window opened.
    private(set) var studyStartedAt: Date?

    private var deck = TargetDeck()
    /// Set once the phone has been shut during `.swap`; opening it again starts the next round.
    private var sawCloseDuringSwap = false

    /// How far the hinge may wander after a lock before the Folder is told to hold still.
    static let driftTolerance = 3.0
    /// Hot & Cold: the clock, the on-target window, and how long the fold must sit in it to lock.
    nonisolated static let hotColdLimit: TimeInterval = 30
    static let hotColdWindow = 2.0
    static let hotColdHold: TimeInterval = 0.6
    /// Copycat: how long the Copier gets to study the fold.
    static let studySeconds: TimeInterval = 4
    /// Copycat: the fold counts as "opened flat" from here.
    static let flatThreshold = 170.0

    var current: Round? { rounds.indices.contains(currentIndex) ? rounds[currentIndex] : nil }
    var roundNumber: Int { currentIndex + 1 }
    var isLastRound: Bool { roundNumber >= config.roundCount }
    var completedRounds: [Round] { rounds.filter(\.isComplete) }

    var folderName: String { current.map { config.name($0.folder) } ?? "" }
    var readerName: String { current.map { config.name($0.reader) } ?? "" }

    /// Who should be holding the phone next (the next round's Folder; in Copycat, its Setter).
    var nextFolder: Seat {
        let next = (current?.folder ?? .b).other
        return config.mode == .copycat ? next.other : next
    }

    /// The camera (and therefore the cover screen) should run during these phases.
    var wantsOutsideScreen: Bool {
        switch phase {
        case .protractor: true
        case .intro, .setting, .study, .reset, .folding, .reading, .reveal:
            config.mode == .coach || config.readerOnCover
        case .lobby, .swap, .recap: false
        }
    }

    // MARK: Scores

    func score(for seat: Seat) -> Int {
        completedRounds.reduce(0) { total, r in
            var t = total
            if r.folder == seat { t += r.folderPoints }
            if r.reader == seat { t += r.readerPoints }
            return t
        }
    }

    /// Coach mode is co-op: one shared total.
    var teamScore: Int { completedRounds.reduce(0) { $0 + $1.folderPoints } }

    /// nil on a tie.
    var leader: Seat? {
        let a = score(for: .a), b = score(for: .b)
        return a == b ? nil : (a > b ? .a : .b)
    }

    var bullseyes: Int {
        completedRounds.reduce(0) { n, r in
            var n = n
            if let e = r.folderError, Scoring.verdict(forError: e) == .bullseye { n += 1 }
            if r.mode == .duel, let e = r.readerError, Scoring.verdict(forError: e) == .bullseye { n += 1 }
            return n
        }
    }

    /// Hot & Cold: total seconds a player spent folding.
    func totalTime(for seat: Seat) -> TimeInterval {
        completedRounds.filter { $0.folder == seat }.reduce(0) { $0 + ($1.elapsed ?? 0) }
    }

    /// Reading phase: how far the hinge has moved since the lock.
    func drift(currentDegrees: Double) -> Double? {
        guard phase == .reading, let locked = current?.lockedAngle else { return nil }
        return currentDegrees - locked
    }

    /// Copycat study phase: how far the hinge has moved from the Setter's fold.
    func studyDrift(currentDegrees: Double) -> Double? {
        guard phase == .study, let current else { return nil }
        return currentDegrees - current.target.degrees
    }

    func coachRemaining(now: Date = .now) -> TimeInterval? {
        guard config.mode == .coach, phase == .folding, let foldStartedAt else { return nil }
        return max(0, config.coachSeconds - now.timeIntervalSince(foldStartedAt))
    }

    /// Hot & Cold: seconds left on the clock.
    func hotColdRemaining(now: Date = .now) -> TimeInterval? {
        guard config.mode == .hotCold, phase == .folding, let foldStartedAt else { return nil }
        return max(0, Self.hotColdLimit - now.timeIntervalSince(foldStartedAt))
    }

    /// Seconds since the current fold started.
    func foldElapsed(now: Date = .now) -> TimeInterval? {
        guard phase == .folding, let foldStartedAt else { return nil }
        return max(0, now.timeIntervalSince(foldStartedAt))
    }

    /// Copycat: seconds left to study.
    func studyRemaining(now: Date = .now) -> TimeInterval? {
        guard phase == .study, let studyStartedAt else { return nil }
        return max(0, Self.studySeconds - now.timeIntervalSince(studyStartedAt))
    }

    /// Hot & Cold warmth for a hinge reading: 1 on target, falling to 0 at 60° away.
    /// Eased so the last few degrees feel distinctly warmer.
    func warmth(currentDegrees: Double) -> Double? {
        guard config.mode == .hotCold, phase == .folding, let target = current?.target.degrees else { return nil }
        return Self.warmth(error: currentDegrees - target)
    }

    nonisolated static func warmth(error: Double) -> Double {
        let x = min(abs(error) / 60, 1)
        return pow(1 - x, 2.2)
    }

    // MARK: Flow

    func openProtractor() { go(.protractor) }

    func backToLobby() {
        rounds = []
        currentIndex = 0
        foldStartedAt = nil
        studyStartedAt = nil
        go(.lobby)
    }

    func startMatch(_ config: MatchConfig, seed: UInt64? = nil) {
        self.config = config
        deck = seed.map(TargetDeck.init(seed:)) ?? TargetDeck()
        rounds = []
        currentIndex = 0
        appendRound(index: 0)
        Log.engine.info("match start mode=\(config.mode.rawValue) rounds=\(config.roundCount) cover=\(config.readerOnCover)")
        go(.intro)
    }

    func rematch() { startMatch(config) }

    /// intro → folding, or intro → setting in Copycat
    func beginFolding(now: Date = .now) {
        guard phase == .intro else { return }
        if config.mode == .copycat {
            go(.setting)
        } else {
            foldStartedAt = now
            go(.folding)
        }
    }

    /// Copycat, setting → study: the Setter's fold becomes the target.
    func lockSetting(at degrees: Double, now: Date = .now) {
        guard phase == .setting, rounds.indices.contains(currentIndex) else { return }
        let d = min(max(degrees, 0), 180)
        rounds[currentIndex].target = Target(degrees: d, kind: .copy(of: rounds[currentIndex].reader))
        studyStartedAt = now
        Log.engine.info("round \(self.roundNumber) setter locked \(d, format: .fixed(precision: 1))°")
        go(.study)
    }

    /// Copycat, study → reset
    func finishStudy() {
        guard phase == .study else { return }
        go(.reset)
    }

    /// Copycat, reset → folding: the Copier has the phone.
    func beginCopy(now: Date = .now) {
        guard phase == .reset else { return }
        foldStartedAt = now
        go(.folding)
    }

    /// folding → reading (Fold & Read) or reveal (everything else)
    func lockFold(at degrees: Double, now: Date = .now) {
        guard phase == .folding, rounds.indices.contains(currentIndex) else { return }
        rounds[currentIndex].lockedAngle = min(max(degrees, 0), 180)
        if let foldStartedAt {
            rounds[currentIndex].elapsed = min(max(now.timeIntervalSince(foldStartedAt), 0), Self.hotColdLimit)
        }
        Log.engine.info("round \(self.roundNumber) fold locked \(degrees, format: .fixed(precision: 1))° target \(self.rounds[self.currentIndex].target.degrees, format: .fixed(precision: 1))°")
        go(config.mode == .duel ? .reading : .reveal)
    }

    /// reading → reveal
    func lockGuess(_ degrees: Double) {
        guard phase == .reading, rounds.indices.contains(currentIndex) else { return }
        rounds[currentIndex].guess = min(max(degrees, 0), 180)
        Log.engine.info("round \(self.roundNumber) guess \(degrees, format: .fixed(precision: 1))°")
        go(.reveal)
    }

    /// reveal → swap, or recap after the last round
    func advanceFromReveal() {
        guard phase == .reveal else { return }
        if isLastRound {
            go(.recap)
        } else {
            sawCloseDuringSwap = false
            go(.swap)
        }
    }

    /// swap → intro for the next round
    func nextRound() {
        guard phase == .swap else { return }
        let prev = current
        currentIndex += 1
        appendRound(index: currentIndex, previous: prev)
        go(.intro)
    }

    /// The hinge drives the game in two places: closing and reopening the phone during the swap
    /// starts the next round, and opening it flat during a Copycat reset hands it to the Copier.
    func handlePosture(_ posture: Posture) {
        switch phase {
        case .swap:
            if posture == .closed {
                sawCloseDuringSwap = true
            } else if sawCloseDuringSwap {
                sawCloseDuringSwap = false
                nextRound()
            }
        case .reset:
            if posture == .flat { beginCopy() }
        default:
            break
        }
    }

    private func appendRound(index: Int, previous: Round? = nil) {
        let folder: Seat = index.isMultiple(of: 2) ? .a : .b
        let target: Target
        switch config.mode {
        case .copycat:
            // A placeholder until the Setter locks their fold.
            target = Target(degrees: 90, kind: .copy(of: folder.other))
        case .duel:
            target = deck.next(previousFold: previous?.lockedAngle, previousRound: previous?.index, allowGhost: true)
        case .coach, .hotCold:
            target = deck.next(allowGhost: false)
        }
        rounds.append(Round(index: index, mode: config.mode, folder: folder, target: target))
    }

    private func go(_ next: Phase) {
        guard next != phase else { return }
        Log.engine.info("phase \(self.phase.rawValue) → \(next.rawValue)")
        phase = next
    }

    // MARK: Fixtures

    /// Jumps straight to a phase with a believable match behind it, for screenshots and previews.
    ///
    /// Launch with `-FoldyDemo <name>`. A name is an optional mode prefix plus a phase:
    /// `reveal`, `coach-reveal`, `copycat-study`, `hotcold-recap`… A bare mode means its main
    /// playing phase (`coach`, `copycat`, `hotcold` → folding). Also `lobby`, `protractor`, and
    /// `inside` (Fold & Read reading phase with the Reader inside).
    func loadDemo(_ name: String) {
        let parts = name.split(separator: "-", maxSplits: 1).map(String.init)
        let modes: [String: GameMode] = ["coach": .coach, "copycat": .copycat, "hotcold": .hotCold]
        let mode = parts.first.flatMap { modes[$0] }
        var phaseName = mode == nil ? name : (parts.count > 1 ? parts[1] : "folding")

        var cfg = MatchConfig()
        cfg.names = ["Mia", "Leo"]
        cfg.roundCount = 5
        cfg.mode = mode ?? .duel
        if name == "inside" {
            cfg.readerOnCover = false
            phaseName = "reading"
        }
        startMatch(cfg, seed: 7)

        // Two finished rounds behind us, with the same numbers every time.
        let history: [(fold: Double, guess: Double, set: Double, seconds: Double)] = [(68.4, 75, 64, 7.2), (121.0, 118, 126, 11.8)]
        for h in history {
            playDemoStep(until: .swap, fold: h.fold, guess: h.guess, set: h.set, seconds: h.seconds)
            nextRound()
        }

        switch phaseName {
        case "lobby": backToLobby()
        case "protractor": backToLobby(); openProtractor()
        case "recap":
            var n = 0
            while phase != .recap, n < 200 {
                let r = Double(roundNumber)
                switch phase {
                case .intro: beginFolding()
                case .setting: lockSetting(at: 40 + r * 21)
                case .study: finishStudy()
                case .reset: beginCopy()
                case .folding:
                    let start = foldStartedAt ?? .now
                    lockFold(at: (current?.target.degrees ?? 90) + r * 1.7 - 3, now: start.addingTimeInterval(5 + r * 2.3))
                case .reading: lockGuess((current?.lockedAngle ?? 90) + 5 - r)
                case .reveal: advanceFromReveal()
                case .swap: nextRound()
                default: n = 200
                }
                n += 1
            }
        default:
            if let target = Phase(rawValue: phaseName) {
                // The current round: values that read well on screen (+4.2° fold, −6° guess).
                let swapValues = target == .swap
                playDemoStep(until: target,
                             fold: (current?.target.degrees ?? 90) + (swapValues ? -2.6 : (cfg.mode == .coach ? 3.1 : 4.2)),
                             guess: nil, guessOffset: swapValues ? 1.5 : -6,
                             set: 112.4, seconds: 6.4)
            }
        }
        Log.engine.info("demo fixture '\(name)' loaded at phase \(self.phase.rawValue)")
    }

    /// Steps the state machine until it reaches `target` (or the round ends).
    private func playDemoStep(until target: Phase, fold: Double, guess: Double?, guessOffset: Double = 0, set: Double, seconds: Double) {
        var n = 0
        while phase != target, n < 20 {
            switch phase {
            case .intro: beginFolding()
            case .setting: lockSetting(at: set)
            case .study: finishStudy()
            case .reset: beginCopy()
            case .folding:
                // The current round's Copycat copy lands 4.2° off the Setter's fold; history uses `fold`.
                let angle = config.mode == .copycat && guess == nil ? (current?.target.degrees ?? set) + 4.2 : fold
                lockFold(at: angle, now: (foldStartedAt ?? .now).addingTimeInterval(seconds))
            case .reading: lockGuess(guess ?? (current?.lockedAngle ?? 90) + guessOffset)
            case .reveal: advanceFromReveal()
            default: return
            }
            n += 1
        }
    }
}
