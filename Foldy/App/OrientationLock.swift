import UIKit

/// Which interface orientations Foldy allows, per screen and per game phase.
///
/// - **Cover screen** (the phone shut): portrait only. The cover is a small upright screen; turning
///   the shut phone on its side must never re-flow the scoreboard sideways.
/// - **Inner screen**, between rounds (lobby, swap, recap): any orientation, so the phone can be
///   held as a book (vertical crease) or upright (horizontal crease).
/// - **Inner screen, during play** (intro through reveal, and the protractor): locked to whatever
///   orientation the round started in. Folding the phone tilts it, and without the lock the
///   accelerometer flips the interface mid-fold.
///
/// The scene delegate below asks `mask(for:)` whenever the system re-reads supported orientations.
/// `RootView` sets `wantsLock` from the engine's phase.
@MainActor
final class OrientationLock {
    static let shared = OrientationLock()

    enum Display: String { case inner, cover }

    /// The game wants the orientation held still.
    var wantsLock = false {
        didSet {
            guard wantsLock != oldValue else { return }
            if wantsLock { captureAll() } else { held.removeAll() }
            refreshAll()
        }
    }

    /// The orientation being held, per scene, and the display it was captured on. A hold only
    /// applies on the display it was captured on, so moving between the cover and the inner screen
    /// (closing or opening the phone) never forces the inner screen into the cover's portrait.
    private var held: [ObjectIdentifier: (display: Display, orientation: UIInterfaceOrientation)] = [:]

    /// The iPhone Duo inner display is 669×951 pt; the cover is 466×678. Ordinary iPhones are well
    /// under 560 pt on their short side, so they are treated like the cover (portrait only).
    nonisolated static func display(forScreenSize size: CGSize) -> Display {
        min(size.width, size.height) >= 560 ? .inner : .cover
    }

    func display(of scene: UIWindowScene) -> Display {
        Self.display(forScreenSize: scene.screen.bounds.size)
    }

    func mask(for scene: UIWindowScene) -> UIInterfaceOrientationMask {
        let display = display(of: scene)
        let mask: UIInterfaceOrientationMask
        switch display {
        case .cover:
            mask = .portrait
        case .inner:
            if wantsLock, let hold = held[ObjectIdentifier(scene)], hold.display == .inner, let one = Self.mask(for: hold.orientation) {
                mask = one
            } else {
                mask = .allButUpsideDown
            }
        }
        GeometryJournal.note("mask \(display.rawValue) lock=\(wantsLock) → \(Self.describe(mask)) now=\(scene.effectiveGeometry.interfaceOrientation.rawValue)")
        return mask
    }

    /// Called when a scene's geometry changes (rotation, or moving between screens).
    func sceneDidChangeGeometry(_ scene: UIWindowScene) {
        let display = display(of: scene)
        let g = scene.effectiveGeometry
        GeometryJournal.note("geometry \(display.rawValue) bounds=\(NSCoder.string(for: scene.coordinateSpace.bounds)) orientation=\(g.interfaceOrientation.rawValue) screen=\(NSCoder.string(for: scene.screen.bounds))")
        let id = ObjectIdentifier(scene)
        if wantsLock, held[id]?.display != display {
            // Moved to another screen while a round is on: hold what this screen settled on.
            capture(scene)
            refresh(scene)
        } else if display == .cover, g.interfaceOrientation != .portrait {
            refresh(scene)
        }
    }

    private func captureAll() {
        for scene in Self.appScenes { capture(scene) }
    }

    private func capture(_ scene: UIWindowScene) {
        let orientation = scene.effectiveGeometry.interfaceOrientation
        guard orientation != .unknown else { return }
        held[ObjectIdentifier(scene)] = (display(of: scene), orientation)
        GeometryJournal.note("hold \(display(of: scene).rawValue) orientation=\(orientation.rawValue)")
    }

    private func refreshAll() {
        for scene in Self.appScenes { refresh(scene) }
    }

    private func refresh(_ scene: UIWindowScene) {
        for window in scene.windows {
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }

    private static var appScenes: [UIWindowScene] {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .filter { $0.session.role == .windowApplication }
    }

    private static func mask(for orientation: UIInterfaceOrientation) -> UIInterfaceOrientationMask? {
        switch orientation {
        case .portrait: .portrait
        case .portraitUpsideDown: .portraitUpsideDown
        case .landscapeLeft: .landscapeLeft
        case .landscapeRight: .landscapeRight
        default: nil
        }
    }

    private static func describe(_ mask: UIInterfaceOrientationMask) -> String {
        var parts: [String] = []
        if mask.contains(.portrait) { parts.append("portrait") }
        if mask.contains(.portraitUpsideDown) { parts.append("upsideDown") }
        if mask.contains(.landscapeLeft) { parts.append("landscapeLeft") }
        if mask.contains(.landscapeRight) { parts.append("landscapeRight") }
        return parts.joined(separator: "+")
    }
}

/// Gives the main app scene Foldy's scene delegate, which answers the orientation questions.
final class FoldyAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let role = connectingSceneSession.role
        let config = UISceneConfiguration(name: connectingSceneSession.configuration.name, sessionRole: role)
        if role == .windowApplication {
            config.delegateClass = FoldySceneDelegate.self
        }
        GeometryJournal.note("connect scene role=\(role.rawValue)")
        return config
    }
}

final class FoldySceneDelegate: NSObject, UIWindowSceneDelegate {
    func supportedInterfaceOrientations(for windowScene: UIWindowScene) -> UIInterfaceOrientationMask {
        OrientationLock.shared.mask(for: windowScene)
    }

    func windowScene(_ windowScene: UIWindowScene, didUpdateEffectiveGeometry previousEffectiveGeometry: UIWindowScene.Geometry) {
        OrientationLock.shared.sceneDidChangeGeometry(windowScene)
    }
}

/// DEBUG: a plain-text log of scene geometry and orientation decisions, written to
/// `Documents/geometry.log` in the app container so it can be pulled off a real device with
/// `xcrun devicectl device copy from --domain-type appDataContainer --domain-identifier online.davidlam.Foldy --source Documents/geometry.log`.
enum GeometryJournal {
    static func note(_ line: String) {
        Log.accessory.info("\(line, privacy: .public)")
        #if DEBUG
        let stamp = Date.now.formatted(.iso8601.time(includingFractionalSeconds: true))
        guard let data = "\(stamp) \(line)\n".data(using: .utf8) else { return }
        let url = URL.documentsDirectory.appending(path: "geometry.log")
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
        } else {
            try? data.write(to: url)
        }
        #endif
    }
}
