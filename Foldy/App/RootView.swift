import SwiftUI

/// Measures the screen and the crease, then routes to the inner-display game or the cover-sized view.
struct RootView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(ReactionCam.self) private var camera

    var body: some View {
        GeometryReader { proxy in
            let crease = CreaseGeometry.resolve(proxy)
            let status = StatusOcclusion.resolve(proxy)
            content(size: proxy.size)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .environment(\.crease, crease)
                .environment(\.statusOcclusion, status)
                .environment(\.rootSize, proxy.size)
                .onChange(of: crease, initial: true) { _, c in
                    Log.hinge.info("crease \(c.map { "\($0.axis) \(NSCoder.string(for: $0.frame)) system=\($0.isFromSystem)" } ?? "none") in \(NSCoder.string(for: proxy.size))")
                }
                .onChange(of: status, initial: true) { _, s in
                    Log.hinge.info("status occlusion \(s.map { NSCoder.string(for: $0) } ?? "none") in \(NSCoder.string(for: proxy.size))")
                }
                .animation(.smooth(duration: 0.45), value: crease?.axis)
                #if DEBUG
                .overlay { FakeStatusOverlay(rect: UserDefaults.standard.bool(forKey: "FoldyFakeStatus") ? status : nil) }
                #endif
        }
        .coordinateSpace(.root)
        .ignoresSafeArea()
        .modifier(GameSounds())
        .onChange(of: hinge.posture) { _, posture in engine.handlePosture(posture) }
        .onChange(of: engine.wantsOutsideScreen, initial: true) { _, wants in camera.setWanted(wants) }
        .onChange(of: orientationHold, initial: true) { _, hold in OrientationLock.shared.wantsLock = hold }
        .onChange(of: engine.phase) { _, phase in
            switch phase {
            case .reveal: camera.captureReaction(round: engine.currentIndex)
            case .lobby: camera.clearReactions()
            default: break
            }
        }
        .task {
            #if DEBUG
            SnapshotHarness.runIfRequested()
            if let demo = UserDefaults.standard.string(forKey: "FoldyDemo") { engine.loadDemo(demo) }
            #endif
        }
        #if DEBUG
        .overlay(alignment: .bottomLeading) { SimHingeOverlay() }
        #endif
    }

    /// Hold the inner screen's orientation still while someone is folding or reading the fold.
    /// Released when the phone changes hands (intro, Copycat reset, Inside play's reading) so it
    /// turns to face whoever holds it now.
    private var orientationHold: Bool {
        switch engine.phase {
        case .protractor, .setting, .study, .folding, .reveal: true
        case .reading: engine.config.readerOnCover
        case .lobby, .intro, .reset, .swap, .recap: false
        }
    }

    @ViewBuilder
    private func content(size: CGSize) -> some View {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "FoldyCoverPreview") {
            // Shows the open-phone cover views at whatever size the window is, for checking layouts.
            CoverRoot(surface: .accessory)
        } else {
            routed(size: size)
        }
        #else
        routed(size: size)
        #endif
    }

    @ViewBuilder
    private func routed(size: CGSize) -> some View {
        // By the short side, not the width: the shut phone turned sideways is 678 wide but is
        // still the cover.
        if OrientationLock.display(forScreenSize: size) == .inner {
            InnerRoot()
        } else if hinge.hasHinge {
            // Shut: the app is on the cover screen.
            CoverRoot(surface: .closedPhone)
        } else {
            UnsupportedView()
        }
    }
}

/// The inner display, one screen per phase.
struct InnerRoot: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            CreaseStitch()
            Group {
                switch engine.phase {
                case .lobby: LobbyView()
                case .protractor: ProtractorView()
                case .intro: RoundIntroView()
                case .setting: SetterView()
                case .study: StudyView()
                case .reset: ResetView()
                case .folding: FolderView()
                case .reading:
                    if engine.config.readerOnCover { HoldSteadyView() } else { InsideReaderView() }
                case .reveal: RevealView()
                case .swap: SwapView()
                case .recap: RecapView()
                }
            }
            .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace).combined(with: .scale(scale: 0.97)))
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.25) : .smooth(duration: 0.55, extraBounce: 0.04), value: engine.phase)
    }
}

/// Shown on a phone without a hinge.
struct UnsupportedView: View {
    @Environment(HingeModel.self) private var hinge

    var body: some View {
        ContentUnavailableView {
            Label("Foldy needs iPhone Duo", systemImage: DuoGlyph.unsupported)
        } description: {
            Text("The game is played with the hinge: one player folds, the other reads the fold.")
        } actions: {
            #if DEBUG
            Button("Simulate a hinge") { hinge.simulatedDegrees = 120 }
                .buttonStyle(.glassProminent)
            #endif
        }
    }
}

#if DEBUG
/// Draws a stand-in for the system status items (clock, battery, Wi-Fi) where `-FoldyFakeStatus 1`
/// places them, so resizable-window captures show any collision.
struct FakeStatusOverlay: View {
    var rect: CGRect?
    var body: some View {
        if let rect {
            VStack(spacing: 6) {
                Text("9:41").font(.subheadline.weight(.semibold))
                Image(systemName: "wifi")
                Image(systemName: "battery.75percent")
            }
            .foregroundStyle(.secondary)
            .frame(width: rect.width, height: rect.height)
            .background(.red.opacity(0.18), in: .rect(cornerRadius: 12))
            .position(x: rect.midX, y: rect.midY)
            .allowsHitTesting(false)
        }
    }
}

/// A small pill to scrub a fake hinge when there's no real one (or to override it).
/// Shows only when no real hinge is reporting (so it stays out of captures and real-hinge runs).
struct SimHingeOverlay: View {
    @Environment(HingeModel.self) private var hinge
    @State private var expanded = false

    var body: some View {
        if !hinge.isAvailable {
            VStack(alignment: .leading, spacing: 8) {
                if expanded {
                    Slider(value: Binding(get: { hinge.simulatedDegrees ?? hinge.degrees },
                                          set: { hinge.simulatedDegrees = $0.rounded() }),
                           in: 0...180)
                        .frame(width: 220)
                    HStack {
                        Button("Real hinge") { hinge.simulatedDegrees = nil; expanded = false }
                        Spacer()
                        Button("Done") { expanded = false }
                    }
                    .font(.caption.weight(.semibold))
                }
                Button {
                    if hinge.simulatedDegrees == nil { hinge.simulatedDegrees = hinge.degrees }
                    expanded.toggle()
                } label: {
                    Label("\(Int(hinge.degrees.rounded()))°", systemImage: "hammer")
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                }
            }
            .padding(10)
            .glassEffect(.regular, in: .rect(cornerRadius: 16))
            .padding(.leading, 18)
            .padding(.bottom, 14)
        }
    }
}
#endif
