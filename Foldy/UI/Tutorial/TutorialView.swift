import SwiftUI

// How to play: a short, illustrated walkthrough for each game mode and for the Protractor.
//
// API
// ---
// • `TutorialTopic` — `.duel`, `.coach`, `.copycat`, `.hotCold`, `.protractor`;
//   `TutorialTopic(engine.config.mode)` maps a `GameMode`.
// • `TutorialView(topic:startTitle:startStep:onFinish:onClose:)` — the full-screen tutorial for the
//   inner display. Illustration on the leading page (left, or top when upright), the step and its
//   controls on the trailing page. `startTitle` nil ends with "Done"; a title ("Start playing")
//   makes the last step's button start something. Both callbacks dismiss; neither touches the engine.
// • `.tutorial(isPresented:topic:onStart:)` — present it over a full-screen inner view. With no
//   `onStart` it's a refresher that ends with Done (use this on the round intro: it never starts or
//   restarts a match). With `onStart`, the last step's button reads "Start playing" and calls it.
// • `.tutorial(item:startStep:onStart:)` — the same, driven by an optional topic.
// • `TutorialTopic.hasBeenSeen` — per-topic flag (UserDefaults `foldy.tutorialSeen.<topic>`),
//   set when a tutorial is finished or closed. The lobby shows a mode's tutorial before its
//   first match.
//
// Example, on the round intro:
//     @State private var showsHelp = false
//     … Button("How to play", systemImage: "questionmark.circle") { showsHelp = true }
//     .tutorial(isPresented: $showsHelp, topic: TutorialTopic(engine.config.mode))
//
// • `.tour` — "Meet iPhone Duo": a live tour of the hardware in three steps (the two screens, the
//   hinge as the controller with Apple's iPhone Duo glyph following the real hinge, and the four
//   postures). The lobby shows it once on first launch and from its ellipsis menu.
//
// DEBUG: `-FoldyTutorial <duel|coach|copycat|hotcold|protractor|tour> [-FoldyTutorialStep N]` opens a
// tutorial from the lobby at step N (0-based).

extension TutorialTopic {
    /// Whether this tutorial has been finished or closed once.
    var hasBeenSeen: Bool {
        get { UserDefaults.standard.bool(forKey: seenKey) }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: seenKey) }
    }
}

struct TutorialView: View {
    let topic: TutorialTopic
    /// The last step's button title when finishing starts something ("Start playing"); nil is "Done".
    var startTitle: String?
    var startStep = 0
    var onFinish: () -> Void
    var onClose: () -> Void

    @Environment(\.crease) private var crease
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.innerSnapshot) private var isSnapshot

    @State private var step = 0
    @State private var forward = true
    @State private var didStart = false

    private var steps: [TutorialStep] { topic.steps }
    private var current: TutorialStep { steps[min(max(step, 0), steps.count - 1)] }
    private var isLast: Bool { step >= steps.count - 1 }
    private var shape: InnerPageShape { InnerPageShape(crease) }

    init(topic: TutorialTopic, startTitle: String? = nil, startStep: Int = 0,
         onFinish: @escaping () -> Void, onClose: @escaping () -> Void) {
        self.topic = topic
        self.startTitle = startTitle
        self.startStep = startStep
        self.onFinish = onFinish
        self.onClose = onClose
        _step = State(initialValue: min(max(startStep, 0), topic.steps.count - 1))
    }

    var body: some View {
        ZStack {
            Color(.systemBackground).ignoresSafeArea()
            CreaseStitch()
            TwoPage {
                illustrationPage
            } trailing: {
                stepPage
            }
            .innerSpread()
            .environment(\.innerShowsExit, true)
        }
        .overlay(alignment: .topLeading) { closeButton }
        .contentShape(.rect)
        .coordinateSpace(.named(Self.space))
        .simultaneousGesture(swipe)
        .sensoryFeedback(.selection, trigger: step)
        .accessibilityAction(named: "Next step") { go(1) }
        .accessibilityAction(named: "Previous step") { go(-1) }
    }

    // MARK: Pages

    private nonisolated static let space = "tutorial"

    private var illustrationPage: some View {
        InnerPage(scrolls: false) {
            InnerRoom(minHeight: 160) { room in
                ZStack {
                    if current.scene.fillsPage {
                        // The tour's live hinge: drawn at the page's own size.
                        TutorialPageIllustration(scene: current.scene, size: room)
                    } else {
                        stage(room)
                    }
                }
                .id(current.scene)
                .transition(stepTransition)
            }
            .innerEntrance(1)
        }
    }

    /// A fixed-stage illustration, scaled to fit `room`, on the page itself.
    private func stage(_ room: CGSize) -> some View {
        let stage = TutorialIllustration.stage
        let scale = min(room.width / stage.width, room.height / stage.height, 1.6)
        return TutorialIllustration(scene: current.scene)
            .scaleEffect(scale)
            .frame(width: stage.width * scale, height: stage.height * scale)
    }

    private var stepPage: some View {
        InnerPage {
            VStack(alignment: .leading, spacing: 14) {
                eyebrow
                    .innerEntrance(1)
                ZStack(alignment: .topLeading) {
                    stepText
                        .id(step)
                        .transition(stepTransition)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .innerEntrance(2)
            }
        } footer: {
            VStack(spacing: 18) {
                pageIndicator
                controls
            }
            .innerEntrance(3)
        }
    }

    /// Which tutorial this is (the page dots say where you are in it).
    private var eyebrow: some View {
        Label(topic.title, systemImage: topic.symbol)
            .foregroundStyle(Theme.accent)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("How to play \(topic.title), step \(step + 1) of \(steps.count)")
    }

    private var stepText: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(current.title)
                .innerFont(.title)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(current.line)
                .font(.title3)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var pageIndicator: some View {
        HStack(spacing: 8) {
            ForEach(steps.indices, id: \.self) { i in
                Capsule()
                    .fill(i == step ? Theme.accent : Color(.tertiaryLabel))
                    .frame(width: i == step ? 22 : 8, height: 8)
            }
        }
        .animation(.snappy, value: step)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step + 1) of \(steps.count)")
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                if step > 0 {
                    Button { go(-1) } label: {
                        Label("Back", systemImage: "chevron.backward")
                    }
                    .buttonStyle(.glass)
                    .controlSize(.extraLarge)
                    .transition(.blurReplace.combined(with: .scale(0.9)))
                } else if startTitle != nil {
                    Button("Skip") { finish() }
                        .buttonStyle(.glass)
                        .controlSize(.extraLarge)
                        .accessibilityHint("Skips the tutorial and starts")
                        .transition(.blurReplace.combined(with: .scale(0.9)))
                }
                Button {
                    if isLast { finish() } else { go(1) }
                } label: {
                    Group {
                        if isLast {
                            Label(startTitle ?? "Done", systemImage: startTitle == nil ? "checkmark" : "play.fill")
                        } else {
                            Label("Next", systemImage: "chevron.forward")
                                .labelStyle(TrailingIconLabelStyle())
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentTransition(.interpolate)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                .disabled(didStart)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
        }
        .animation(reduceMotion ? .smooth(duration: 0.25) : .snappy, value: step)
    }

    private var closeButton: some View {
        Button { close() } label: {
            Image(systemName: "xmark")
                .font(.body.weight(.semibold))
        }
        .buttonStyle(.glass)
        .tint(.primary)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .accessibilityLabel("Close")
        .frame(width: InnerMetrics.exitSize, height: InnerMetrics.exitSize)
        .padding(.top, InnerMetrics.exitInset)
        .padding(.leading, InnerMetrics.exitInset)
    }

    // MARK: Behaviour

    private var stepTransition: AnyTransition {
        if reduceMotion { return .opacity }
        let shift: CGFloat = 28
        return .asymmetric(
            insertion: AnyTransition(.blurReplace).combined(with: .offset(x: forward ? shift : -shift)),
            removal: AnyTransition(.blurReplace).combined(with: .offset(x: forward ? -shift : shift))
        )
    }

    private var swipe: some Gesture {
        DragGesture(minimumDistance: 24, coordinateSpace: .named(Self.space))
            .onEnded { value in
                let dx = value.translation.width, dy = value.translation.height
                guard abs(dx) > 60, abs(dx) > abs(dy) * 1.4 else { return }
                go(dx < 0 ? 1 : -1)
            }
    }

    private func go(_ delta: Int) {
        let next = min(max(step + delta, 0), steps.count - 1)
        guard next != step else { return }
        forward = delta > 0
        withAnimation(reduceMotion ? .smooth(duration: 0.3) : .smooth(duration: 0.5, extraBounce: 0.04)) {
            step = next
        }
        SoundFX.shared.play(.tick, volume: 0.6)
    }

    private func finish() {
        guard !didStart else { return }
        didStart = true
        topic.hasBeenSeen = true
        onFinish()
    }

    private func close() {
        topic.hasBeenSeen = true
        onClose()
    }
}

/// "Next ›": the title, then the icon.
private struct TrailingIconLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 8) {
            configuration.title
            configuration.icon
        }
    }
}

// MARK: - Presentation

extension View {
    /// Shows the tutorial for `topic` over this (full-screen, inner display) view.
    /// - Parameter onStart: when set, the last step's button reads "Start playing" (or "Start
    ///   measuring" for the Protractor) and calls it after dismissing. When nil it reads "Done".
    func tutorial(isPresented: Binding<Bool>, topic: TutorialTopic, onStart: (() -> Void)? = nil) -> some View {
        modifier(TutorialPresenter(item: Binding(
            get: { isPresented.wrappedValue ? topic : nil },
            set: { isPresented.wrappedValue = $0 != nil }
        ), startStep: 0, onStart: onStart.map { start in { _ in start() } }))
    }

    /// Shows the tutorial for `item` while it's non-nil.
    func tutorial(item: Binding<TutorialTopic?>, startStep: Int = 0, onStart: ((TutorialTopic) -> Void)? = nil) -> some View {
        modifier(TutorialPresenter(item: item, startStep: startStep, onStart: onStart))
    }
}

private struct TutorialPresenter: ViewModifier {
    @Binding var item: TutorialTopic?
    var startStep: Int
    var onStart: ((TutorialTopic) -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .accessibilityHidden(item != nil)
            .overlay {
                if let topic = item {
                    TutorialView(topic: topic, startTitle: startTitle(topic), startStep: startStep, onFinish: {
                        dismiss()
                        onStart?(topic)
                    }, onClose: {
                        dismiss()
                    })
                    .id(topic)
                    .accessibilityAddTraits(.isModal)
                    .transition(reduceMotion ? .opacity : AnyTransition(.blurReplace).combined(with: .scale(scale: 0.98)))
                    .zIndex(1)
                }
            }
            .animation(reduceMotion ? .smooth(duration: 0.3) : .smooth(duration: 0.5, extraBounce: 0.04), value: item)
    }

    private func startTitle(_ topic: TutorialTopic) -> String? {
        guard onStart != nil else { return nil }
        return topic == .protractor ? "Start measuring" : "Start playing"
    }

    private func dismiss() {
        withAnimation(reduceMotion ? .smooth(duration: 0.3) : .smooth(duration: 0.5)) { item = nil }
    }
}
