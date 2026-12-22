import Testing
@testable import Foldy

@MainActor
struct HingeModelTests {
    @Test func timeWeightedAverageHoldsValuesBetweenSamples() {
        // 60° until t=10.0, then 90° from t=10.2. Window [10.0, 10.3]: 0.2 s at 60 + 0.1 s at 90 = 70.
        let samples: [(t: Double, deg: Double)] = [(9.0, 60), (10.2, 90)]
        let avg = HingeModel.timeWeightedAverage(samples: samples, window: 0.3, now: 10.3)
        #expect(abs((avg ?? 0) - 70) < 0.0001)
    }

    @Test func stillPhoneReturnsItsRestingValue() {
        let samples: [(t: Double, deg: Double)] = [(1.0, 40), (1.1, 72.5)]
        #expect(HingeModel.timeWeightedAverage(samples: samples, window: 0.3, now: 5) == 72.5)
        #expect(HingeModel.timeWeightedAverage(samples: [], window: 0.3, now: 5) == nil)
    }

    @Test func medianSmoothingRejectsASpike() {
        let h = HingeModel()
        h.simulatedDegrees = nil
        h.record(100, at: 1.00)
        h.record(100.4, at: 1.03)
        h.record(160, at: 1.06)      // one bad sample
        #expect(h.degrees == 100.4)
        #expect(h.rawDegrees == 160)
    }

    @Test func readingsAreClampedAndPostureFollows() {
        let h = HingeModel()
        h.simulatedDegrees = nil
        h.record(-8, at: 1)
        #expect(h.rawDegrees == 0)
        #expect(h.posture == .closed)
        h.record(240, at: 2)
        #expect(h.rawDegrees == 180)
    }

    @Test func simulationOverridesAndClamps() {
        let h = HingeModel()
        h.simulatedDegrees = 250
        #expect(h.simulatedDegrees == 180)
        #expect(h.degrees == 180)
        #expect(h.lockReading() == 180)
        h.simulatedDegrees = 90
        #expect(h.posture == .tent)
        #expect(h.exteriorDegrees == 270)
        #expect(h.hasHinge)
    }

    @Test(arguments: [(5.0, Posture.closed), (60, .tent), (124.9, .tent), (125, .book), (171, .book), (172, .flat)])
    func postureBands(degrees: Double, expected: Posture) {
        #expect(Posture(degrees: degrees, status: .partiallyOpen) == expected)
    }
}
