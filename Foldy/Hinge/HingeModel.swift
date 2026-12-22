import SwiftUI
import Observation

/// Our own copy of the hinge status so the rest of the app never touches SwiftUI's struct-with-statics.
enum HingeStatus: String, Sendable {
    case unknown, closed, partiallyOpen, fullyOpen

    init(_ status: DeviceHinge.Status) {
        switch status {
        case .closed: self = .closed
        case .partiallyOpen: self = .partiallyOpen
        case .fullyOpen: self = .fullyOpen
        default: self = .unknown
        }
    }
}

/// How the phone is being held, derived from the fold angle.
enum Posture: String, Sendable {
    /// Under 15°: effectively shut, the app lives on the cover screen.
    case closed
    /// 15°–125°: a tent or laptop shape.
    case tent
    /// 125°–172°: open like a book.
    case book
    /// 172° and up: flat.
    case flat

    init(degrees: Double, status: HingeStatus) {
        if status == .closed || degrees < 15 { self = .closed }
        else if status == .fullyOpen || degrees >= 172 { self = .flat }
        else if degrees < 125 { self = .tent }
        else { self = .book }
    }

    var label: String {
        switch self {
        case .closed: "Closed"
        case .tent: "Tent"
        case .book: "Book"
        case .flat: "Flat"
        }
    }
}

/// Live fold angle for the whole app.
///
/// Fed by `.onHingeChange` on the root view. Degrees run from 0 (shut) to 180 (flat).
/// The system sets the update rate, so `degrees` takes a short median to kill jitter and
/// `lockReading()` takes a time-weighted average of the last moments before a lock.
@Observable
final class HingeModel {
    /// True once the system has delivered a real hinge.
    private(set) var isAvailable = false
    private(set) var status: HingeStatus = .unknown
    /// Latest real reading, unsmoothed.
    private(set) var rawDegrees: Double = 180
    /// Degrees per second, signed (positive = opening).
    private(set) var velocity: Double = 0
    private(set) var smoothedDegrees: Double = 180

    /// DEBUG/simulator override. When set it wins over real hinge updates.
    var simulatedDegrees: Double? {
        didSet {
            if let simulatedDegrees {
                simulatedDegrees.clamped(to: 0...180).map { self.simulatedDegrees = $0 }
            }
        }
    }

    private var samples: [(t: TimeInterval, deg: Double)] = []

    init() {
        #if DEBUG
        if UserDefaults.standard.object(forKey: "FoldySimHinge") != nil {
            simulatedDegrees = UserDefaults.standard.double(forKey: "FoldySimHinge")
            Log.hinge.info("sim hinge override from launch args: \(self.simulatedDegrees ?? -1)")
        }
        #endif
    }

    var isSimulated: Bool { simulatedDegrees != nil }
    /// A hinge exists, real or simulated.
    var hasHinge: Bool { isAvailable || isSimulated }

    /// The angle to show and play with.
    var degrees: Double { simulatedDegrees ?? smoothedDegrees }
    /// The reflex angle seen from the outside of the fold.
    var exteriorDegrees: Double { 360 - degrees }

    var posture: Posture {
        Posture(degrees: degrees, status: isSimulated ? .unknown : status)
    }

    // MARK: Feeding

    func ingest(_ context: DeviceHingeContext) {
        guard let hinge = context.hinge else {
            if isAvailable { Log.hinge.info("hinge left hierarchy / unavailable") }
            isAvailable = false
            status = .unknown
            return
        }
        if !isAvailable { Log.hinge.info("hinge available") }
        isAvailable = true
        status = HingeStatus(hinge.status)
        record(hinge.angle.degrees, at: Date.timeIntervalSinceReferenceDate)
    }

    func record(_ degrees: Double, at t: TimeInterval) {
        let deg = min(max(degrees, 0), 180)
        if let last = samples.last, t > last.t {
            velocity = (deg - last.deg) / (t - last.t)
        }
        rawDegrees = deg
        samples.append((t, deg))
        samples.removeAll { t - $0.t > 1.5 }

        // Median of the last ~150 ms. A median, not a mean, so one bad sample can't pull it.
        let recent = samples.filter { t - $0.t <= 0.15 }.map(\.deg).sorted()
        smoothedDegrees = recent.count >= 3 ? recent[recent.count / 2] : deg
        Log.hinge.debug("hinge \(deg, format: .fixed(precision: 1))° status=\(self.status.rawValue)")
    }

    // MARK: Locking

    /// The angle to record when a player taps Lock: a time-weighted average of the
    /// reading over the last `window` seconds. The signal is held between updates, so a
    /// phone that has been still for a while returns exactly its resting value.
    func lockReading(window: TimeInterval = 0.3, now: TimeInterval = Date.timeIntervalSinceReferenceDate) -> Double {
        if let simulatedDegrees { return simulatedDegrees }
        return HingeModel.timeWeightedAverage(samples: samples, window: window, now: now) ?? rawDegrees
    }

    nonisolated static func timeWeightedAverage(samples: [(t: TimeInterval, deg: Double)], window: TimeInterval, now: TimeInterval) -> Double? {
        guard let last = samples.last else { return nil }
        let start = now - window
        if last.t <= start { return last.deg }

        // The value already in force when the window opens.
        var held = samples.last(where: { $0.t <= start })?.deg ?? samples.first(where: { $0.t > start })!.deg
        var cursor = start
        var total = 0.0
        for s in samples where s.t > start && s.t <= now {
            total += held * (s.t - cursor)
            held = s.deg
            cursor = s.t
        }
        total += held * (now - cursor)
        return total / window
    }
}

private extension Double {
    /// Returns the clamped value only when clamping changed it, so the `didSet` above doesn't recurse forever.
    func clamped(to range: ClosedRange<Double>) -> Double? {
        let c = Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
        return c == self ? nil : c
    }
}
