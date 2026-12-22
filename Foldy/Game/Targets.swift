import Foundation

/// A geometry call: the target is a real shape's angle, not a number.
nonisolated enum ShapeCall: String, CaseIterable, Sendable {
    case clockOne, pentagramTip, pizzaEighth, equilateral, pizzaFifth, squareCorner
    case pentagon, tetrahedral, hexagon, octagon, goldenAngle, clockFive

    var degrees: Double {
        switch self {
        case .clockOne: 30
        case .pentagramTip: 36
        case .pizzaEighth: 45
        case .equilateral: 60
        case .pizzaFifth: 72
        case .squareCorner: 90
        case .pentagon: 108
        case .tetrahedral: 109.5
        case .hexagon: 120
        case .octagon: 135
        case .goldenAngle: 137.5
        case .clockFive: 150
        }
    }

    var title: String {
        switch self {
        case .clockOne: "Clock at 1:00"
        case .pentagramTip: "Star point"
        case .pizzaEighth: "Pizza slice, ⅛"
        case .equilateral: "Triangle corner"
        case .pizzaFifth: "Pizza slice, ⅕"
        case .squareCorner: "Square corner"
        case .pentagon: "Pentagon corner"
        case .tetrahedral: "Methane bond"
        case .hexagon: "Honeycomb corner"
        case .octagon: "Stop sign corner"
        case .goldenAngle: "Golden angle"
        case .clockFive: "Clock at 5:00"
        }
    }

    var detail: String {
        switch self {
        case .clockOne: "The gap between the hands"
        case .pentagramTip: "The tip of a five-pointed star"
        case .pizzaEighth: "One of eight equal slices"
        case .equilateral: "Any corner of an equilateral triangle"
        case .pizzaFifth: "One of five equal slices"
        case .squareCorner: "The corner of a sheet of paper"
        case .pentagon: "Inside a regular pentagon"
        case .tetrahedral: "Between two bonds of a tetrahedron"
        case .hexagon: "Inside a regular hexagon"
        case .octagon: "Inside a regular octagon"
        case .goldenAngle: "How sunflower seeds spiral"
        case .clockFive: "The gap between the hands"
        }
    }

    /// SF Symbol for the card.
    var symbol: String {
        switch self {
        case .clockOne, .clockFive: "clock"
        case .pentagramTip: "star"
        case .pizzaEighth, .pizzaFifth: "chart.pie"
        case .equilateral: "triangle"
        case .squareCorner: "square"
        case .pentagon: "pentagon"
        case .tetrahedral: "atom"
        case .hexagon: "hexagon"
        case .octagon: "octagon"
        case .goldenAngle: "camera.macro"
        }
    }
}

nonisolated struct Target: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        /// "Fold to 73°".
        case number
        /// A real shape's angle.
        case shape(ShapeCall)
        /// Repeat an earlier round's true fold from memory. Shown only as a fading wedge.
        case ghost(fromRound: Int)
        /// Copycat: the other player's fold, refolded from memory.
        case copy(of: Seat)
    }

    let degrees: Double
    let kind: Kind

    var title: String {
        switch kind {
        case .number: "\(Int(degrees.rounded()))°"
        case .shape(let s): s.title
        case .ghost: "Last fold"
        case .copy: "Copy the fold"
        }
    }

    var detail: String {
        switch kind {
        case .number: "Fold to this angle"
        case .shape(let s): s.detail
        case .ghost(let r): "Match round \(r + 1)'s fold from memory"
        case .copy: "Refold it from memory"
        }
    }

    /// Whether the card shows a number. Shape and ghost cards never do.
    var showsNumber: Bool { kind == .number }

    static let range: ClosedRange<Double> = 15...175
}

/// Small, fast, seedable RNG so matches and tests are reproducible.
nonisolated struct SplitMix64: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Deals one target per round: ~40% numbers, ~45% shapes, ~15% ghosts (once there's a fold to remember).
/// Shapes don't repeat within a match until they've all been used, and no target lands within 10° of the last one.
nonisolated struct TargetDeck: Sendable {
    private var rng: SplitMix64
    private var unusedShapes: [ShapeCall] = []
    private(set) var last: Target?

    init(seed: UInt64 = UInt64.random(in: .min ... .max)) {
        rng = SplitMix64(seed: seed)
    }

    /// - Parameters:
    ///   - previousFold: the most recent round's true locked angle, if any, for ghost cards.
    ///   - previousRound: that round's index.
    ///   - allowGhost: coach mode turns ghosts off (the coach would just say the number).
    mutating func next(previousFold: Double? = nil, previousRound: Int? = nil, allowGhost: Bool = true) -> Target {
        let roll = Double.random(in: 0..<1, using: &rng)
        let target: Target
        if allowGhost, roll < 0.15, let fold = previousFold, let round = previousRound,
           Target.range.contains(fold), !isNearLast(fold) {
            target = Target(degrees: fold, kind: .ghost(fromRound: round))
        } else if roll < 0.60 {
            target = nextShape() ?? nextNumber()
        } else {
            target = nextNumber()
        }
        last = target
        return target
    }

    private func isNearLast(_ degrees: Double) -> Bool {
        guard let last else { return false }
        return abs(last.degrees - degrees) < 10
    }

    private mutating func nextNumber() -> Target {
        for _ in 0..<32 {
            let d = Double(Int.random(in: Int(Target.range.lowerBound)...Int(Target.range.upperBound), using: &rng))
            if !isNearLast(d) { return Target(degrees: d, kind: .number) }
        }
        return Target(degrees: Double(Int.random(in: 15...175, using: &rng)), kind: .number)
    }

    private mutating func nextShape() -> Target? {
        if unusedShapes.isEmpty { unusedShapes = ShapeCall.allCases.shuffled(using: &rng) }
        guard let i = unusedShapes.firstIndex(where: { !isNearLast($0.degrees) }) else { return nil }
        let shape = unusedShapes.remove(at: i)
        return Target(degrees: shape.degrees, kind: .shape(shape))
    }
}
