import Observation

/// Whether the system is currently able to show (and is showing) our content on the cover screen
/// while the phone is open.
@Observable
final class CoverPresence {
    /// The camera-capture accessory can be presented right now.
    var isAvailable = false
    /// Our cover view is actually on screen.
    var isPresenting = false
}

/// Which situation a cover view is drawn for.
enum CoverSurface: Sendable {
    /// Phone open, cover lit by the camera-capture accessory, facing the player across the table.
    case accessory
    /// Phone shut, the whole app is running on the cover screen.
    case closedPhone
}
