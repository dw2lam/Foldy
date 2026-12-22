import Testing
@testable import Foldy

struct ScoringTests {
    @Test func pointsFallOffWithError() {
        #expect(Scoring.points(forError: 0) == 125)       // 100 + bullseye bonus
        #expect(Scoring.points(forError: 1) == 92 + 25)   // still a bullseye
        #expect(Scoring.points(forError: 3) == 78)
        #expect(Scoring.points(forError: 10) == 43)
        #expect(Scoring.points(forError: 30) == 8)
        #expect(Scoring.points(forError: 180) == 0)
    }

    @Test func pointsIgnoreSign() {
        #expect(Scoring.points(forError: -7.5) == Scoring.points(forError: 7.5))
    }

    @Test(arguments: [(0.4, Scoring.Verdict.bullseye), (-2.9, .sharp), (6, .close), (-15, .near), (15.1, .wide)])
    func verdicts(error: Double, expected: Scoring.Verdict) {
        #expect(Scoring.verdict(forError: error) == expected)
    }
}
