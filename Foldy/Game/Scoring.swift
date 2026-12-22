import Foundation

nonisolated enum Scoring {
    /// Error at or under this many degrees is a bullseye.
    static let bullseyeTolerance = 1.0
    static let bullseyeBonus = 25

    /// `round(100 · e^(−|err|/12))`, plus a bonus for a bullseye.
    /// 0° → 125, 3° → 78, 5° → 66, 10° → 43, 20° → 19, 30° → 8.
    static func points(forError error: Double) -> Int {
        let e = abs(error)
        let base = Int((100 * exp(-e / 12)).rounded())
        return e <= bullseyeTolerance ? base + bullseyeBonus : base
    }

    /// Hot & Cold: points for finding the target fast. 120 at 0 s, 4 fewer per second, at least 10.
    static func speedPoints(seconds: Double) -> Int {
        max(10, Int(((MatchEngine.hotColdLimit - seconds) * 4).rounded()))
    }

    enum Verdict: String, Sendable {
        case bullseye, sharp, close, near, wide

        var title: String {
            switch self {
            case .bullseye: "Bullseye"
            case .sharp: "Sharp"
            case .close: "Close"
            case .near: "Near"
            case .wide: "Wide"
            }
        }
    }

    static func verdict(forError error: Double) -> Verdict {
        switch abs(error) {
        case ...bullseyeTolerance: .bullseye
        case ...3: .sharp
        case ...7: .close
        case ...15: .near
        default: .wide
        }
    }
}
