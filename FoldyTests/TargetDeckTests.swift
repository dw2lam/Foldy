import Testing
@testable import Foldy

struct TargetDeckTests {
    @Test func everyShapeIsAPlayableAngle() {
        for shape in ShapeCall.allCases {
            #expect(Target.range.contains(shape.degrees), "\(shape) out of range")
        }
    }

    @Test func shapeAnglesAreTheRealGeometry() {
        #expect(ShapeCall.pentagon.degrees == 108)      // (5-2)·180/5
        #expect(ShapeCall.hexagon.degrees == 120)
        #expect(ShapeCall.octagon.degrees == 135)
        #expect(ShapeCall.pizzaFifth.degrees == 72)     // 360/5
        #expect(ShapeCall.clockFive.degrees == 150)     // 5 × 30
        #expect(ShapeCall.pentagramTip.degrees == 36)
    }

    @Test func targetsStayInRangeAndNeverHugTheLastOne() {
        var deck = TargetDeck(seed: 42)
        var previous: Target?
        var fold = 90.0
        for round in 0..<400 {
            let t = deck.next(previousFold: fold, previousRound: round - 1)
            #expect(Target.range.contains(t.degrees))
            if let previous { #expect(abs(previous.degrees - t.degrees) >= 10) }
            previous = t
            fold = Double((round * 37) % 160 + 15)
        }
    }

    @Test func shapesDoNotRepeatUntilAllAreUsed() {
        var deck = TargetDeck(seed: 3)
        var seen: [ShapeCall] = []
        var draws = 0
        while seen.count < ShapeCall.allCases.count, draws < 500 {
            if case .shape(let s) = deck.next(allowGhost: false).kind { seen.append(s) }
            draws += 1
        }
        #expect(Set(seen).count == seen.count)
        #expect(seen.count == ShapeCall.allCases.count)
    }

    @Test func sameSeedSameDeck() {
        var a = TargetDeck(seed: 99), b = TargetDeck(seed: 99)
        for _ in 0..<20 { #expect(a.next() == b.next()) }
    }

    @Test func ghostsNeedAnEarlierFoldAndCanBeTurnedOff() {
        var deck = TargetDeck(seed: 11)
        for _ in 0..<300 {
            if case .ghost = deck.next().kind { Issue.record("ghost without a previous fold") }
        }
        var coach = TargetDeck(seed: 11)
        for i in 0..<300 {
            if case .ghost = coach.next(previousFold: 80, previousRound: i, allowGhost: false).kind {
                Issue.record("ghost while disallowed")
            }
        }
        var duel = TargetDeck(seed: 11)
        var ghosts = 0
        for i in 0..<300 {
            if case .ghost(let r) = duel.next(previousFold: Double(20 + (i * 53) % 150), previousRound: i).kind {
                ghosts += 1
                #expect(r == i)
            }
        }
        #expect(ghosts > 0)
    }

    @Test func cardsOnlyShowNumbersForNumberTargets() {
        #expect(Target(degrees: 73, kind: .number).showsNumber)
        #expect(!Target(degrees: 108, kind: .shape(.pentagon)).showsNumber)
        #expect(!Target(degrees: 64, kind: .ghost(fromRound: 0)).showsNumber)
        #expect(Target(degrees: 73, kind: .number).title == "73°")
    }
}
