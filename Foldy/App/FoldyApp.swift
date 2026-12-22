import SwiftUI

@main
struct FoldyApp: App {
    @UIApplicationDelegateAdaptor(FoldyAppDelegate.self) private var appDelegate
    @State private var hinge = HingeModel()
    @State private var engine = MatchEngine()
    @State private var camera = ReactionCam()
    @State private var cover = CoverPresence()

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(Theme.accent)
                .environment(hinge)
                .environment(engine)
                .environment(camera)
                .environment(cover)
                .onHingeChange { _, new in hinge.ingest(new) }
                // The cover screen while the phone is open. The system only shows this while a camera
                // capture session is running, which is the Reaction Cam's other job.
                .sceneAccessory {
                    CameraCaptureAccessory {
                        CoverRoot(surface: .accessory)
                            .tint(Theme.accent)
                            .environment(hinge)
                            .environment(engine)
                            .environment(camera)
                            .environment(cover)
                            .onAppear {
                                cover.isPresenting = true
                                #if DEBUG
                                Self.logScenes()
                                #endif
                            }
                            .onDisappear { cover.isPresenting = false }
                    }
                    .onAvailabilityChange { available in
                        cover.isAvailable = available
                        Log.accessory.info("cover accessory available=\(available)")
                    }
                }
        }
    }

    #if DEBUG
    /// Logs every connected scene's role, size and interface orientation, to see how the system
    /// presents the cover accessory while the phone is open.
    static func logScenes() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
                let g = scene.effectiveGeometry
                Log.accessory.info("scene role=\(scene.session.role.rawValue, privacy: .public) bounds=\(NSCoder.string(for: scene.coordinateSpace.bounds), privacy: .public) orientation=\(g.interfaceOrientation.rawValue) screen=\(NSCoder.string(for: scene.screen.bounds), privacy: .public)")
            }
        }
    }
    #endif
}
