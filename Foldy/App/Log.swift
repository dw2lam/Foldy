import os

/// Unified logging. Read from the simulator with:
/// `xcrun simctl spawn booted log show --last 5m --predicate 'subsystem == "com.davidlam.Foldy"'`
nonisolated enum Log {
    static let hinge = Logger(subsystem: "com.davidlam.Foldy", category: "hinge")
    static let accessory = Logger(subsystem: "com.davidlam.Foldy", category: "accessory")
    static let engine = Logger(subsystem: "com.davidlam.Foldy", category: "engine")
    static let camera = Logger(subsystem: "com.davidlam.Foldy", category: "camera")
}
