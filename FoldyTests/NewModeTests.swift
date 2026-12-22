import Testing
import Foundation
@testable import Foldy

@MainActor
struct CopycatTests {
    private func copycat() -> MatchEngine {
        let e = MatchEngine()
        var c = MatchConfig()
        c.mode = .copycat
        c.names = ["Mia", "Leo"]
        e.startMatch(c, seed: 2)
        return e
    }

    @Test func setterSetsStudyResetThenCopierFolds() throws {
        let e = copycat()
        #expect(e.current?.folder == .a)          // Mia copies round 1
        #expect(e.current?.reader == .b)          // Leo sets it
        e.beginFolding()
        #expect(e.phase == .setting)
        let t0 = Date(timeIntervalSinceReferenceDate: 500)
        e.lockSetting(at: 117.3, now: t0)
        #expect(e.phase == .study)
        #expect(e.current?.target.degrees == 117.3)
        #expect(e.current?.target.kind == .copy(of: .b))
        #expect(e.studyRemaining(now: t0.addingTimeInterval(1)) == MatchEngine.studySeconds - 1)
        #expect(e.studyDrift(currentDegrees: 120.3) == 3)
        e.finishStudy()
        #expect(e.phase == .reset)
        e.handlePosture(.book)                    // not flat yet
        #expect(e.phase == .reset)
        e.handlePosture(.flat)                    // opened flat: hand-over done
        #expect(e.phase == .folding)
        e.lockFold(at: 112.3)
        #expect(e.phase == .reveal)               // no reading phase
        let r = try #require(e.current)
        #expect(r.folderError == -5)
        #expect(e.score(for: .a) == Scoring.points(forError: 5))
        #expect(e.score(for: .b) == 0)            // the Setter doesn't score
    }

    @Test func rolesAlternateAndTheSetterHoldsThePhoneNext() {
        let e = copycat()
        e.beginFolding(); e.lockSetting(at: 80); e.finishStudy(); e.beginCopy(); e.lockFold(at: 82)
        e.advanceFromReveal()
        // Round 2: Leo copies, so Mia sets — and Mia needs the phone first.
        #expect(e.nextFolder == .a)
        e.nextRound()
        #expect(e.current?.folder == .b)
        #expect(e.current?.reader == .a)
    }

    @Test func outOfOrderCopycatCallsAreIgnored() {
        let e = copycat()
        e.lockSetting(at: 90)
        e.finishStudy()
        e.beginCopy()
        #expect(e.phase == .intro)
        e.beginFolding()
        e.lockFold(at: 90)                        // can't lock a copy while setting
        #expect(e.phase == .setting)
        #expect(e.current?.lockedAngle == nil)
    }
}

@MainActor
struct HotColdTests {
    private func hotCold() -> MatchEngine {
        let e = MatchEngine()
        var c = MatchConfig()
        c.mode = .hotCold
        c.roundCount = 10
        e.startMatch(c, seed: 4)
        return e
    }

    @Test func speedScoresTheFoldAndTheClockRunsOut() throws {
        let e = hotCold()
        let start = Date(timeIntervalSinceReferenceDate: 100)
        e.beginFolding(now: start)
        #expect(e.hotColdRemaining(now: start.addingTimeInterval(12)) == 18)
        #expect(e.foldElapsed(now: start.addingTimeInterval(12)) == 12)
        let target = try #require(e.current?.target.degrees)
        e.lockFold(at: target + 1, now: start.addingTimeInterval(7.5))
        let r = try #require(e.current)
        #expect(r.elapsed == 7.5)
        #expect(!r.timedOut)
        #expect(r.folderPoints == Scoring.speedPoints(seconds: 7.5))
        #expect(e.phase == .reveal)
    }

    @Test func timingOutHalvesTheAccuracyPoints() throws {
        let e = hotCold()
        let start = Date(timeIntervalSinceReferenceDate: 100)
        e.beginFolding(now: start)
        let target = try #require(e.current?.target.degrees)
        e.lockFold(at: target + 10, now: start.addingTimeInterval(45))
        let r = try #require(e.current)
        #expect(r.elapsed == MatchEngine.hotColdLimit)
        #expect(r.timedOut)
        #expect(r.folderPoints == Scoring.points(forError: 10) / 2)
    }

    @Test func noGhostTargetsAndTimesAddUp() {
        let e = hotCold()
        var total = 0.0
        while e.phase != .recap {
            if case .ghost = e.current!.target.kind { Issue.record("ghost in Hot & Cold") }
            switch e.phase {
            case .intro: e.beginFolding(now: Date(timeIntervalSinceReferenceDate: 0))
            case .folding:
                e.lockFold(at: e.current!.target.degrees, now: Date(timeIntervalSinceReferenceDate: 5))
                if e.current!.folder == .a { total += 5 }
            case .reveal: e.advanceFromReveal()
            case .swap: e.nextRound()
            default: return
            }
        }
        #expect(e.totalTime(for: .a) == total)
    }

    @Test func warmthPeaksOnTargetAndFadesWithDistance() {
        #expect(MatchEngine.warmth(error: 0) == 1)
        #expect(MatchEngine.warmth(error: 60) == 0)
        #expect(MatchEngine.warmth(error: -90) == 0)
        #expect(MatchEngine.warmth(error: 5) > MatchEngine.warmth(error: 15))
        #expect(MatchEngine.warmth(error: -5) == MatchEngine.warmth(error: 5))
    }

    @Test func speedPointsFallOffPerSecond() {
        #expect(Scoring.speedPoints(seconds: 0) == 120)
        #expect(Scoring.speedPoints(seconds: 10) == 80)
        #expect(Scoring.speedPoints(seconds: 29.9) == 10)   // never below 10 for a find
    }
}
