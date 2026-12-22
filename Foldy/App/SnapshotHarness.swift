import SwiftUI

extension EnvironmentValues {
    /// True while rendering offscreen snapshots. Views should show their settled end state
    /// (no entry animations, no sweeps from zero). Always false outside DEBUG snapshot runs.
    @Entry var isSnapshot = false
}

#if DEBUG

/// Renders every phase of both screens to PNGs without touching the device display.
///
/// Launch with `-FoldySnapshots 1`. Files land in the app container's
/// `Documents/snapshots/` as `inner-<fixture>.png`, `cover-<fixture>.png` and `closed-<fixture>.png`.
/// Find them with `xcrun simctl get_app_container <udid> online.davidlam.Foldy data`.
/// Each inner fixture renders twice: `inner-` on its side (951×669) and `tall-` upright (669×951).
/// `-FoldySnapshotOnly <fixture>` renders just one. Red boxes are the system status items.
enum SnapshotHarness {
    static let fixtures = ["lobby", "protractor", "intro", "folding", "coach", "reading", "inside", "reveal", "coach-reveal", "swap", "recap",
                           "coach-intro", "coach-recap",
                           "copycat-intro", "copycat-setting", "copycat-study", "copycat-reset", "copycat", "copycat-reveal", "copycat-recap",
                           "hotcold-intro", "hotcold", "hotcold-reveal", "hotcold-recap"]
    static let innerSize = CGSize(width: 951, height: 669)
    /// The inner screen held upright (horizontal crease).
    static let tallInnerSize = CGSize(width: 669, height: 951)
    static let coverSize = CGSize(width: 466, height: 678)

    static func runIfRequested() {
        guard UserDefaults.standard.bool(forKey: "FoldySnapshots") else { return }
        let only = UserDefaults.standard.string(forKey: "FoldySnapshotOnly")
        let dir = URL.documentsDirectory.appending(path: "snapshots")
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        for name in fixtures where only == nil || only == name {
            render(name: name, dir: dir)
        }
        Log.engine.info("snapshots written to \(dir.path(percentEncoded: false))")
    }

    private static func render(name: String, dir: URL) {
        let hinge = HingeModel()
        hinge.simulatedDegrees = name == "protractor" ? 96 : 112
        let engine = MatchEngine()
        engine.loadDemo(name)
        let camera = ReactionCam()
        let cover = CoverPresence()
        cover.isAvailable = true
        cover.isPresenting = true

        for (prefix, size) in [("inner", innerSize), ("tall", tallInnerSize)] {
            let status = CGRect(x: size.width - 84, y: 0, width: 84, height: 124)
            let inner = InnerRoot()
                .environment(\.crease, CreaseGeometry.fallback(for: size))
                .environment(\.statusOcclusion, status)
                .environment(\.rootSize, size)
                .overlay { FakeStatusOverlay(rect: status) }
            write(inner, size: size, url: dir.appending(path: "\(prefix)-\(name).png"), hinge, engine, camera, cover)
        }

        let coverStatus = CGRect(x: coverSize.width - 84, y: 0, width: 84, height: 174)
        let coverView = CoverRoot(surface: .accessory)
            .environment(\.rootSize, coverSize)
            .environment(\.statusOcclusion, coverStatus)
            .overlay { FakeStatusOverlay(rect: coverStatus) }
        write(coverView, size: coverSize, url: dir.appending(path: "cover-\(name).png"), hinge, engine, camera, cover)

        if ["lobby", "swap", "recap", "intro"].contains(name) {
            let closed = HingeModel()
            closed.simulatedDegrees = 0
            let closedView = CoverRoot(surface: .closedPhone)
                .environment(\.rootSize, coverSize)
                .environment(\.statusOcclusion, coverStatus)
                .overlay { FakeStatusOverlay(rect: coverStatus) }
            write(closedView, size: coverSize, url: dir.appending(path: "closed-\(name).png"), closed, engine, camera, cover)
        }
    }

    private static func write(_ view: some View, size: CGSize, url: URL,
                              _ hinge: HingeModel, _ engine: MatchEngine, _ camera: ReactionCam, _ cover: CoverPresence) {
        let content = view
            .frame(width: size.width, height: size.height)
            .coordinateSpace(.root)
            .tint(Theme.accent)
            .environment(\.isSnapshot, true)
            .environment(hinge)
            .environment(engine)
            .environment(camera)
            .environment(cover)
        let renderer = ImageRenderer(content: content)
        renderer.scale = 2
        renderer.proposedSize = ProposedViewSize(size)
        guard let data = renderer.uiImage?.pngData() else {
            Log.engine.error("snapshot failed: \(url.lastPathComponent)")
            return
        }
        try? data.write(to: url)
    }
}
#endif
