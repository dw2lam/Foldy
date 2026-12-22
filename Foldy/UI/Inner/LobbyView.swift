import SwiftUI

/// First page: the app's name and the four game modes as a short selectable list. Second page:
/// the selected mode's setup (names, rounds and, where the mode has it, the cover screen) and one
/// Start. Everything used rarely (how to play, the tour, the Protractor, sound and other options)
/// sits behind one glass `ellipsis` menu in the setup page's top corner.
struct LobbyView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(ReactionCam.self) private var camera
    @Environment(\.crease) private var crease
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @AppStorage("foldy.mode") private var mode: GameMode = .duel
    @AppStorage("foldy.nameA") private var nameA = ""
    @AppStorage("foldy.nameB") private var nameB = ""
    @AppStorage("foldy.rounds") private var rounds = 5
    @AppStorage("foldy.readerOnCover") private var readerOnCover = true
    @AppStorage("foldy.numbersInside") private var numbersInside = false
    @AppStorage(SoundFX.enabledKey) private var soundEffects = true
    /// The "Meet iPhone Duo" tour shows itself once, on first launch (same key as `TutorialTopic.tour.seenKey`).
    @AppStorage("foldy.tutorialSeen.tour") private var tourSeen = false
    // Reaction cam: `camera.isEnabledByUser` persists itself, so it is bound directly below.

    /// The tutorial on screen, and whether finishing it starts the match (or the Protractor).
    @State private var tutorial: TutorialTopic?
    @State private var tutorialStarts = false
    @State private var tutorialStep = 0

    @FocusState private var focusedSeat: Seat?
    @Namespace private var selection
    /// Each form's height without its rows' vertical padding, and the room it's given, so the
    /// rows can grow to fill the page.
    @State private var formNatural: [Int: CGFloat] = [:]
    @State private var formRoom: [Int: CGFloat] = [:]

    private static let nameLimit = 14
    private static let formInset: CGFloat = 16
    /// Rows' vertical padding: at least this, and up to `maxRowPad` as the page allows.
    private static let baseRowPad: CGFloat = 8
    private static let maxRowPad: CGFloat = 18

    private var shape: InnerPageShape { InnerPageShape(crease) }
    /// Coach always plays on the cover, so it has no cover setting.
    private var hasCoverSetting: Bool { mode != .coach }

    var body: some View {
        TwoPage {
            modesPage
        } trailing: {
            setupPage
        }
        .innerSpread()
        .onAppear {
            if !MatchConfig.roundChoices.contains(rounds) { rounds = MatchConfig.roundChoices[0] }
        }
        .sensoryFeedback(.selection, trigger: mode)
        .sensoryFeedback(.selection, trigger: rounds)
        .tutorial(item: $tutorial, startStep: tutorialStep, onStart: tutorialStarts ? { topic in begin(topic) } : nil)
        #if DEBUG
        .task {
            // `-FoldyTutorial <duel|coach|copycat|hotcold|protractor|tour> [-FoldyTutorialStep N]`, plus
            // `-FoldyTutorialStarts 1` for the first-run variant that ends with "Start playing".
            let defaults = UserDefaults.standard
            if tutorial == nil, let name = defaults.string(forKey: "FoldyTutorial"), let topic = TutorialTopic(argument: name) {
                tutorialStep = defaults.integer(forKey: "FoldyTutorialStep")
                tutorialStarts = defaults.bool(forKey: "FoldyTutorialStarts")
                tutorial = topic
            }
        }
        #endif
        .task {
            // First launch: meet the phone before anything else (the first match's own tutorial
            // follows when Start is tapped).
            if tutorial == nil, !tourSeen, !Self.skipsFirstRunTour { showTutorial(.tour) }
        }
    }

    /// Debug captures and demos (`-FoldyDemo`, `-FoldySnapshots`, `-FoldyTutorial`,
    /// `-FoldyCoverPreview`, `-FoldySkipTour 1`) never get the first-run tour in the way.
    private static var skipsFirstRunTour: Bool {
        #if DEBUG
        let d = UserDefaults.standard
        return ["FoldyDemo", "FoldySnapshots", "FoldyTutorial", "FoldyCoverPreview", "FoldySkipTour"].contains { d.object(forKey: $0) != nil }
        #else
        return false
        #endif
    }

    /// Opens a tutorial (or the tour) as a refresher: it ends with Done and starts nothing.
    private func showTutorial(_ topic: TutorialTopic) {
        tutorialStep = 0
        tutorialStarts = false
        tutorial = topic
    }

    // MARK: Modes page

    private var modesPage: some View {
        InnerPage {
            Text("Foldy")
                .innerFont(.largeTitle)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .innerEntrance(0)
        } hero: {
            modeList
        }
    }

    /// The four modes: one column on a tall page, two by two on a wide one.
    private var modeList: some View {
        let modes = GameMode.allCases
        let columns = shape.isWide ? 2 : 1
        return VStack(spacing: 12) {
            ForEach(0..<(modes.count / columns), id: \.self) { row in
                HStack(spacing: 12) {
                    ForEach(0..<columns, id: \.self) { column in
                        let i = row * columns + column
                        modeRow(modes[i])
                            .innerEntrance(1 + i)
                    }
                }
            }
        }
        .frame(maxHeight: shape.isWide ? 300 : 520)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Game mode")
    }

    private func modeRow(_ m: GameMode) -> some View {
        let selected = mode == m
        return Button {
            withAnimation(reduceMotion ? .smooth(duration: 0.25) : .bouncy(duration: 0.45, extraBounce: 0.08)) { mode = m }
        } label: {
            InnerModeRowLabel(mode: m, selected: selected, stacked: shape.isWide, ring: selection)
        }
        .buttonStyle(InnerPressStyle())
        .accessibilityLabel(m.title)
        .accessibilityValue(InnerModeRowLabel.line(m))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: Setup page

    private var setupPage: some View {
        InnerPage {
            HStack(alignment: .center, spacing: 12) {
                Text(mode.title)
                    .contentTransition(.interpolate)
                    .innerFont(.title)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
                .animation(.smooth, value: mode)
                moreMenu
            }
            .innerEntrance(1)
        } hero: {
            Group {
                if shape.isWide {
                    HStack(alignment: .top, spacing: 16) {
                        form(0, rows: 2) { pad in
                            playersSection(pad: pad)
                        }
                        form(1, rows: hasCoverSetting ? 2 : 1) { pad in
                            roundsSection(pad: pad)
                            coverSection(pad: pad)
                        }
                    }
                } else {
                    form(0, rows: hasCoverSetting ? 4 : 3) { pad in
                        playersSection(pad: pad)
                        roundsSection(pad: pad)
                        coverSection(pad: pad)
                    }
                }
            }
            .frame(maxHeight: shape.isWide ? 260 : 420)
            .animation(.smooth, value: hasCoverSetting)
            .innerEntrance(2)
        } footer: {
            Button(action: start) {
                Label("Start", systemImage: "play.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.extraLarge)
            .accessibilityLabel("Start \(mode.title)")
            .accessibilityHint("Starts a \(rounds)-round game")
            .innerEntrance(3)
        }
    }

    // MARK: More menu

    /// Everything used rarely, behind one glass button.
    private var moreMenu: some View {
        Menu {
            Section {
                Button { perform(.howToPlay) } label: {
                    Label("How to play \(mode.title)", systemImage: "questionmark.circle")
                }
                Button { perform(.tour) } label: {
                    Label(TutorialTopic.tour.title, systemImage: DuoGlyph.open)
                }
                Button { perform(.protractor) } label: {
                    Label("Protractor", systemImage: "angle")
                }
            }
            Section {
                Toggle(isOn: soundBinding) {
                    Label("Sound effects", systemImage: soundEffects ? "speaker.wave.2" : "speaker.slash")
                }
                Toggle(isOn: cameraBinding) {
                    Label("Reaction cam", systemImage: "camera")
                    if let alert = cameraAlert { Text(alert) }
                }
                Toggle(isOn: $numbersInside) {
                    Label("Numbers inside", systemImage: "number")
                    Text("Practice with live degrees")
                }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
                .labelStyle(.iconOnly)
                .font(.title3.weight(.semibold))
                .frame(width: 30, height: 30)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .fixedSize()
        .accessibilityLabel("More")
    }

    private enum MenuAction { case howToPlay, tour, protractor }

    private func perform(_ action: MenuAction) {
        switch action {
        case .howToPlay: showTutorial(TutorialTopic(mode))
        case .tour: showTutorial(.tour)
        case .protractor:
            if TutorialTopic.protractor.hasBeenSeen {
                engine.openProtractor()
            } else {
                // First time: its tutorial, ending with "Start measuring".
                tutorialStep = 0
                tutorialStarts = true
                tutorial = .protractor
            }
        }
    }

    // MARK: Form

    /// A grouped form whose rows sit on the page as cards, aligned to the page margins. Its rows
    /// grow (up to a point) so the form fills the room the page gives it.
    private func form(_ id: Int, rows: Int, @ViewBuilder _ content: (CGFloat) -> some View) -> some View {
        let pad = rowPad(id, rows: rows)
        let least = formNatural[id].map { $0 + CGFloat(2 * rows) * Self.baseRowPad }
        return Form {
            content(pad)
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .scrollDisabled(true)
        .environment(\.defaultMinListRowHeight, 0)
        .listSectionSpacing(.compact)
        .contentMargins(.horizontal, Self.formInset, for: .scrollContent)
        .contentMargins(.vertical, 0, for: .scrollContent)
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, height in
            guard height > 0 else { return }
            let natural = (height - CGFloat(2 * rows) * pad).rounded()
            if abs((formNatural[id] ?? 0) - natural) > 1 { formNatural[id] = natural }
        }
        .frame(minHeight: least, idealHeight: least, maxHeight: .infinity, alignment: .top)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height in
            if abs((formRoom[id] ?? 0) - height) > 1 { formRoom[id] = height }
        }
        // The form keeps its own inset so its sections stay rounded cards; pull it out so the
        // cards line up with the page margins.
        .padding(.horizontal, -Self.formInset)
    }

    /// The rows' vertical padding that makes form `id` fill its room.
    private func rowPad(_ id: Int, rows: Int) -> CGFloat {
        guard let natural = formNatural[id], let room = formRoom[id], rows > 0 else { return Self.baseRowPad }
        let pad = ((room - natural) / CGFloat(2 * rows)).rounded(.down)
        return min(max(pad, Self.baseRowPad), Self.maxRowPad)
    }

    private func rowInsets(_ pad: CGFloat) -> EdgeInsets {
        EdgeInsets(top: pad, leading: 16, bottom: pad, trailing: 16)
    }

    private func playersSection(pad: CGFloat) -> some View {
        Section {
            nameRow(.a, text: $nameA)
            nameRow(.b, text: $nameB)
        }
        .listRowInsets(rowInsets(pad))
        .listRowBackground(Color(.secondarySystemBackground))
    }

    private func roundsSection(pad: CGFloat) -> some View {
        Section {
            LabeledContent {
                Picker("Rounds", selection: $rounds.animation(.snappy)) {
                    ForEach(MatchConfig.roundChoices, id: \.self) { Text("\($0)").tag($0) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .controlSize(.large)
                .frame(maxWidth: 200)
            } label: {
                Text("Rounds")
                    .font(.title3)
            }
        }
        .listRowInsets(rowInsets(pad))
        .listRowBackground(Color(.secondarySystemBackground))
    }

    @ViewBuilder
    private func coverSection(pad: CGFloat) -> some View {
        if hasCoverSetting {
            Section {
                Toggle(isOn: coverBinding) {
                    Text("Use the cover screen")
                        .font(.title3)
                    Text(coverNote.text)
                        .font(.body)
                        .foregroundStyle(coverNote.alert ? Color.orange : Color(.secondaryLabel))
                        .contentTransition(.interpolate)
                }
            }
            .tint(.green)
            .listRowInsets(rowInsets(pad))
            .listRowBackground(Color(.secondarySystemBackground))
            .transition(.blurReplace)
        }
    }

    private func nameRow(_ seat: Seat, text: Binding<String>) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "person.crop.circle.fill")
                .font(.title)
                .foregroundStyle(Theme.seat(seat))
                .accessibilityHidden(true)
            TextField(seat == .a ? "Player 1" : "Player 2", text: text)
                .font(.title3)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($focusedSeat, equals: seat)
                .accessibilityLabel(seat == .a ? "Player 1 name" : "Player 2 name")
                .onChange(of: text.wrappedValue) { _, new in
                    if new.count > Self.nameLimit { text.wrappedValue = String(new.prefix(Self.nameLimit)) }
                }
        }
    }

    // MARK: Settings logic

    private var coverBinding: Binding<Bool> {
        Binding(get: { readerOnCover }, set: { on in
            readerOnCover = on
            // Cover play runs on the outside camera, so asking for the cover turns it on.
            if on, !camera.isEnabledByUser { camera.isEnabledByUser = true }
        })
    }

    private var soundBinding: Binding<Bool> {
        Binding(get: { soundEffects }, set: { on in
            soundEffects = on
            if on { SoundFX.shared.play(.tick) }
        })
    }

    private var cameraBinding: Binding<Bool> {
        Binding(get: { camera.isEnabledByUser }, set: { camera.isEnabledByUser = $0 })
    }

    /// One short line under the cover toggle: who uses the cover, or why it can't work.
    private var coverNote: (text: String, alert: Bool) {
        if readerOnCover {
            if let alert = cameraAlert { return (alert, true) }
            if !camera.isEnabledByUser { return ("Needs Reaction cam on.", true) }
        }
        switch mode {
        case .copycat: return ("Study the fold from outside.", false)
        case .hotCold: return ("Watch the warmth from outside.", false)
        default: return ("Read the fold from outside.", false)
        }
    }

    private var cameraAlert: String? {
        switch camera.authorization {
        case .denied: "Camera access is off in Settings."
        case .unavailable: "No camera available."
        default: nil
        }
    }

    private func start() {
        focusedSeat = nil
        let topic = TutorialTopic(mode)
        if topic.hasBeenSeen {
            startMatch()
        } else {
            // The first match of a mode opens with its tutorial; "Start playing" starts the match.
            tutorialStep = 0
            tutorialStarts = true
            tutorial = topic
        }
    }

    /// Finishing a first-run tutorial starts what it was opened for.
    private func begin(_ topic: TutorialTopic) {
        if topic == .protractor { engine.openProtractor() } else { startMatch() }
    }

    private func startMatch() {
        var config = MatchConfig()
        config.mode = mode
        config.roundCount = MatchConfig.roundChoices.contains(rounds) ? rounds : MatchConfig.roundChoices[0]
        config.names = [nameA, nameB]
        config.readerOnCover = readerOnCover
        config.numbersInside = numbersInside
        engine.startMatch(config)
    }
}

/// One selectable mode: its symbol, name and one short line. The selected row gets a soft tint
/// and the accent ring, which slides between rows.
private struct InnerModeRowLabel: View {
    let mode: GameMode
    let selected: Bool
    /// Icon above the text, for the two-by-two grid on a wide page.
    let stacked: Bool
    let ring: Namespace.ID

    var body: some View {
        let layout = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                             : AnyLayout(HStackLayout(spacing: 16))
        layout {
            Image(systemName: mode.symbol)
                .font(.title.weight(.semibold))
                .foregroundStyle(selected ? Theme.accent : .secondary)
                .symbolVariant(selected ? .fill : .none)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: selected)
                .frame(width: stacked ? nil : 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(Self.line(mode))
                    .font(.body)
                    .foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            if !stacked { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64, maxHeight: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: 22)
                .fill(.background.secondary)
            RoundedRectangle(cornerRadius: 22)
                .fill(Theme.accent.opacity(selected ? 0.09 : 0))
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(Theme.accent, lineWidth: 2)
                    .matchedGeometryEffect(id: "ring", in: ring)
            }
        }
        .contentShape(.rect(cornerRadius: 22))
    }

    /// What you do in each mode, in six words or fewer.
    static func line(_ mode: GameMode) -> String {
        switch mode {
        case .duel: "Fold blind. Read the angle."
        case .coach: "Talk your partner to the angle."
        case .copycat: "Study a fold, then copy it."
        case .hotCold: "Find the angle by warmth."
        }
    }
}

/// A gentle press: the row dips a little, like a system cell.
struct InnerPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.2), value: configuration.isPressed)
    }
}
