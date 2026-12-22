import Testing
import Foundation
@testable import Foldy

@MainActor
struct MatchEngineTests {
    private func duel(rounds: Int = 5, cover: Bool = true) -> MatchEngine {
        let e = MatchEngine()
        var c = MatchConfig()
        c.names = ["Mia", "Leo"]
        c.roundCount = rounds
        c.readerOnCover = cover
        e.startMatch(c, seed: 1)
        return e
    }

    @Test func startsAtIntroWithPlayerOneFolding() {
        let e = duel()
        #expect(e.phase == .intro)
        #expect(e.current?.folder == .a)
        #expect(e.folderName == "Mia")
        #expect(e.readerName == "Leo")
    }

    @Test func fullDuelRoundFlowsThroughEveryPhase() throws {
        let e = duel()
        e.beginFolding()
        #expect(e.phase == .folding)
        let target = try #require(e.current?.target.degrees)
        e.lockFold(at: target + 4)
        #expect(e.phase == .reading)
        e.lockGuess(target + 4 - 6)
        #expect(e.phase == .reveal)
        let r = try #require(e.current)
        #expect(r.folderError == 4)
        #expect(r.readerError == -6)
        #expect(e.score(for: .a) == Scoring.points(forError: 4))
        #expect(e.score(for: .b) == Scoring.points(forError: 6))
        e.advanceFromReveal()
        #expect(e.phase == .swap)
        #expect(e.nextFolder == .b)
        e.nextRound()
        #expect(e.phase == .intro)
        #expect(e.current?.folder == .b)
        #expect(e.roundNumber == 2)
    }

    @Test func outOfOrderCallsAreIgnored() {
        let e = duel()
        e.lockGuess(50)                 // not reading yet
        e.lockFold(at: 50)              // not folding yet
        #expect(e.phase == .intro)
        #expect(e.current?.lockedAngle == nil)
        e.beginFolding()
        e.lockGuess(50)
        #expect(e.phase == .folding)
        e.advanceFromReveal()
        e.nextRound()
        #expect(e.phase == .folding)
    }

    @Test func lockedAnglesAreClampedToTheHingeRange() {
        let e = duel()
        e.beginFolding()
        e.lockFold(at: 200)
        #expect(e.current?.lockedAngle == 180)
        e.lockGuess(-5)
        #expect(e.current?.guess == 0)
    }

    @Test func lastRoundEndsInRecapAndRolesAlternate() {
        let e = duel(rounds: 5)
        var folders: [Seat] = []
        while e.phase != .recap {
            switch e.phase {
            case .intro: folders.append(e.current!.folder); e.beginFolding()
            case .folding: e.lockFold(at: 90)
            case .reading: e.lockGuess(92)
            case .reveal: e.advanceFromReveal()
            case .swap: e.nextRound()
            default: Issue.record("unexpected phase \(e.phase)"); return
            }
        }
        #expect(folders == [.a, .b, .a, .b, .a])
        #expect(e.completedRounds.count == 5)
    }

    @Test func coachSkipsReadingAndScoresAsATeam() throws {
        let e = MatchEngine()
        var c = MatchConfig()
        c.mode = .coach
        e.startMatch(c, seed: 5)
        let start = Date(timeIntervalSinceReferenceDate: 1000)
        e.beginFolding(now: start)
        #expect(e.coachRemaining(now: start.addingTimeInterval(5)) == 15)
        #expect(e.coachRemaining(now: start.addingTimeInterval(60)) == 0)
        let target = try #require(e.current?.target.degrees)
        e.lockFold(at: target)
        #expect(e.phase == .reveal)
        #expect(e.teamScore == 125)
        #expect(e.score(for: .b) == 0)     // the coach doesn't earn reader points
    }

    @Test func coachDecksNeverDealGhosts() {
        let e = MatchEngine()
        var c = MatchConfig()
        c.mode = .coach
        c.roundCount = 10
        e.startMatch(c, seed: 77)
        while e.phase != .recap {
            if case .ghost = e.current!.target.kind { Issue.record("ghost in coach mode") }
            switch e.phase {
            case .intro: e.beginFolding()
            case .folding: e.lockFold(at: 100)
            case .reveal: e.advanceFromReveal()
            case .swap: e.nextRound()
            default: return
            }
        }
    }

    @Test func closingThenOpeningThePhoneStartsTheNextRound() {
        let e = duel()
        e.beginFolding(); e.lockFold(at: 80); e.lockGuess(80); e.advanceFromReveal()
        #expect(e.phase == .swap)
        e.handlePosture(.book)          // opening without closing first does nothing
        #expect(e.phase == .swap)
        e.handlePosture(.closed)
        #expect(e.phase == .swap)
        e.handlePosture(.tent)
        #expect(e.phase == .intro)
        #expect(e.roundNumber == 2)
    }

    @Test func driftOnlyCountsWhileReading() {
        let e = duel()
        e.beginFolding()
        #expect(e.drift(currentDegrees: 100) == nil)
        e.lockFold(at: 90)
        #expect(e.drift(currentDegrees: 94.5) == 4.5)
        e.lockGuess(90)
        #expect(e.drift(currentDegrees: 120) == nil)
    }

    @Test func outsideScreenIsWantedOnlyWhenSomeoneIsOutside() {
        let e = duel(cover: true)
        #expect(e.wantsOutsideScreen)                    // intro
        let inside = duel(cover: false)
        #expect(!inside.wantsOutsideScreen)
        inside.backToLobby()
        inside.openProtractor()
        #expect(inside.wantsOutsideScreen)
        inside.backToLobby()
        #expect(!inside.wantsOutsideScreen)
    }

    @Test func leaderAndTies() {
        let e = duel()
        #expect(e.leader == nil)
        e.beginFolding()
        let t = e.current!.target.degrees
        e.lockFold(at: t)               // Mia bullseye
        e.lockGuess(t + 20)             // Leo wide
        #expect(e.leader == .a)
        #expect(e.bullseyes == 1)
    }

    @Test func blankNamesFallBackToDefaults() {
        var c = MatchConfig()
        c.names = ["  ", "Leo"]
        #expect(c.name(.a) == "Player 1")
        #expect(c.name(.b) == "Leo")
    }

    @Test(arguments: ["lobby", "protractor", "intro", "folding", "coach", "reading", "inside", "reveal", "coach-reveal", "swap", "recap",
                      "copycat-setting", "copycat-study", "copycat-reset", "copycat", "copycat-reveal", "copycat-recap",
                      "hotcold", "hotcold-reveal", "hotcold-recap", "coach-recap"])
    func demoFixturesLandOnTheirPhase(name: String) {
        let e = MatchEngine()
        e.loadDemo(name)
        let expected: [String: Phase] = [
            "lobby": .lobby, "protractor": .protractor, "intro": .intro, "folding": .folding,
            "coach": .folding, "reading": .reading, "inside": .reading, "reveal": .reveal,
            "swap": .swap, "recap": .recap, "coach-reveal": .reveal,
            "copycat-setting": .setting, "copycat-study": .study, "copycat-reset": .reset, "copycat": .folding,
            "copycat-reveal": .reveal, "copycat-recap": .recap, "hotcold": .folding, "hotcold-reveal": .reveal,
            "hotcold-recap": .recap, "coach-recap": .recap,
        ]
        #expect(e.phase == expected[name])
    }
}
