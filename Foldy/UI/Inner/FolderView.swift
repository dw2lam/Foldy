import SwiftUI

/// The Folder's screen while folding.
///
/// - Fold & Read: the target card on one page, the (usually hidden) readout and Lock on the other.
/// - Coach: no target at all, just "Listen to {coach}", a countdown ring, and Lock.
/// - Copycat: "Copy {setter}'s fold" from memory: no number, no shape, then Lock.
/// - Hot & Cold: the target, never the live angle. The whole spread warms from blue to red as the
///   fold closes in, with stronger haptics, and it locks itself once the fold holds on target.
struct FolderView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(CoverPresence.self) private var cover
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.crease) private var crease
    @Environment(\.rootSize) private var rootSize
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Set on the first lock so a tap and a timer can't both lock.
    @State private var isLocking = false
    /// Hot & Cold: which way the warmth last moved (+1 warmer, −1 colder).
    @State private var trend = 0

    private var shape: InnerPageShape { InnerPageShape(crease) }
    private var scale: CGFloat { InnerType.scale(crease: crease, rootSize: rootSize, typeSize: typeSize) }
    private var mode: GameMode { engine.config.mode }

    var body: some View {
        Group {
            if let round = engine.current {
                switch mode {
                case .coach: coachSpread(round)
                case .hotCold: hotColdSpread(round)
                case .duel, .copycat: duelSpread(round)
                }
            }
        }
        .innerMatchExit()
        .sensoryFeedback(.impact(weight: .heavy), trigger: isLocking) { _, new in new }
    }

    /// Locks the fold. `asTimeout` books it at the end of the clock (Hot & Cold's "Give up").
    private func lock(asTimeout: Bool = false) {
        guard !isLocking, engine.phase == .folding else { return }
        let reading = hinge.lockReading()
        var at = Date.now
        if asTimeout, let start = engine.foldStartedAt { at = start.addingTimeInterval(MatchEngine.hotColdLimit) }
        withAnimation(.snappy) { isLocking = true }
        // A beat so the haptic and the "Locked" state land before the screen changes.
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            engine.lockFold(at: reading, now: at)
        }
    }

    private var lockButton: some View {
        Button { lock() } label: {
            Label(isLocking ? "Locked" : "Lock fold", systemImage: isLocking ? DuoGlyph.lock : DuoGlyph.unlock)
                .symbolRenderingMode(.hierarchical)
                .imageScale(.large)
                .contentTransition(.symbolEffect(.replace))
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.extraLarge)
        .symbolEffect(.bounce, value: isLocking)
        .allowsHitTesting(!isLocking)
        .accessibilityLabel(isLocking ? "Locked" : "Lock the fold")
        .accessibilityHint("Records the hinge angle as it is now")
    }

    // MARK: Fold & Read, Copycat

    private func duelSpread(_ round: Round) -> some View {
        TwoPage {
            InnerPage {
                InnerHeader(title: nil, eyebrow: mode == .copycat ? InnerFmt.roundLabel(engine) : "Your target")
                    .innerEntrance(1)
            } hero: {
                InnerTargetCard(target: round.target, setter: mode == .copycat ? engine.config.name(round.reader) : nil)
            }
        } trailing: {
            foldPage(round)
        }
        .innerSpread()
    }

    /// Who folds, one line on how, and Lock. With numbers on (practice), the live angle instead.
    private func foldPage(_ round: Round) -> some View {
        InnerPage {
            if engine.config.numbersInside {
                InnerFitNumeral(degrees: hinge.degrees, minHeight: 100, max: 220) {
                    Eyebrow("Your fold")
                } below: {
                    Text(foldLine(round))
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .animation(.snappy, value: hinge.degrees.rounded())
                .innerEntrance(2)
            } else {
                InnerHero(Text("\(InnerFmt.name(round.folder, engine)) \(mode == .copycat ? "copies" : "folds")"), artMax: 180) { side in
                    InnerDuo(DuoGlyph.partial, size: side * 0.55, tint: Theme.seat(round.folder))
                } line: {
                    Text(foldLine(round))
                }
            }
        } footer: {
            lockButton
                .innerEntrance(4)
        }
    }

    /// The one instruction for the Folder.
    private func foldLine(_ round: Round) -> String {
        if mode == .copycat { return "Fold it as you saw it, then lock." }
        if engine.config.readerOnCover { return "Fold by feel, then lock." }
        return "Fold by feel, lock, then pass it to \(engine.readerName)."
    }

    // MARK: Coach

    private func coachSpread(_ round: Round) -> some View {
        TwoPage {
            listenPage(round)
        } trailing: {
            clockPage
        }
        .innerSpread()
        .task(id: engine.foldStartedAt) {
            // Auto-lock when the clock runs out. `lock()` ignores a second call.
            // (ImageRenderer runs tasks too, so snapshots skip the timer.)
            guard !isSnapshot, let remaining = engine.coachRemaining() else { return }
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            lock()
        }
    }

    private func listenPage(_ round: Round) -> some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            InnerHero(Text("Listen to \(InnerFmt.name(round.reader, engine))"), artMax: 200) { side in
                Image(systemName: "ear")
                    .font(.system(size: side * 0.55, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(Theme.seat(round.reader))
                    .symbolEffect(.breathe, isActive: !isSnapshot && !reduceMotion)
                    .accessibilityHidden(true)
            } line: {
                Group {
                    if cover.isAvailable {
                        Text("\(engine.readerName) sees the target on the cover.")
                    } else {
                        Label("Turn on the cover so \(engine.readerName) can see.", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                .transition(.blurReplace)
            }
            .animation(.smooth, value: cover.isAvailable)
        } footer: {
            liveNumbers
                .frame(maxWidth: .infinity, alignment: .trailing)
                .innerEntrance(4)
        }
    }

    /// Practice only: the live angle, small, out of the way.
    @ViewBuilder
    private var liveNumbers: some View {
        if engine.config.numbersInside {
            VStack(alignment: .trailing, spacing: 0) {
                Eyebrow("Your fold")
                Numeral(degrees: hinge.degrees, size: 48)
                    .animation(.snappy, value: hinge.degrees.rounded())
            }
        }
    }

    private var clockPage: some View {
        InnerPage {
            InnerHero(nil, artMin: 160, artMax: 340) { side in
                InnerCountdownRing(total: engine.config.coachSeconds, diameter: side) {
                    engine.coachRemaining(now: $0)
                }
            } line: {
                Text("Lock when \(engine.readerName) calls it.")
            }
        } footer: {
            lockButton
                .innerEntrance(4)
        }
    }

    // MARK: Hot & Cold

    private func hotColdSpread(_ round: Round) -> some View {
        let warmth = engine.warmth(currentDegrees: hinge.degrees) ?? 0
        let onTarget = abs(hinge.degrees - round.target.degrees) <= MatchEngine.hotColdWindow
        return TwoPage {
            InnerPage {
                InnerHeader(title: nil, eyebrow: "Your target")
                    .innerEntrance(1)
            } hero: {
                InnerTargetCard(target: round.target)
            }
        } trailing: {
            InnerPage {
                InnerWarmthMeter(warmth: warmth, onTarget: onTarget, trend: trend, isLocked: isLocking, isWide: shape.isWide)
                    .innerEntrance(2)
            } footer: {
                hotColdFooter
                    .innerEntrance(3)
            }
        }
        .innerSpread()
        .background {
            InnerWarmthWash(warmth: warmth, onTarget: onTarget)
        }
        .sensoryFeedback(.impact(weight: .light, intensity: max(0.15, warmth)), trigger: Int(warmth * 12))
        .sensoryFeedback(.success, trigger: onTarget) { _, new in new }
        .onChange(of: Int(warmth * 24)) { old, new in
            if new != old { trend = new > old ? 1 : -1 }
        }
        .task(id: engine.foldStartedAt) {
            // Locks when the fold has sat on target for `hotColdHold`, or when time runs out.
            guard !isSnapshot else { return }
            var since: Date?
            while !Task.isCancelled, engine.phase == .folding, !isLocking {
                let now = Date.now
                let target = engine.current?.target.degrees ?? 90
                if abs(hinge.degrees - target) <= MatchEngine.hotColdWindow {
                    let start = since ?? now
                    since = start
                    if now.timeIntervalSince(start) >= MatchEngine.hotColdHold { lock(); return }
                } else {
                    since = nil
                }
                if let left = engine.hotColdRemaining(now: now), left <= 0 { lock(); return }
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }
}

extension FolderView {
    /// The clock as a ring, and Give up.
    fileprivate var hotColdFooter: some View {
        HStack(alignment: .center, spacing: 16) {
            InnerCountdownRing(total: MatchEngine.hotColdLimit, diameter: 72 * scale, urgentBelow: 8, unit: "sec") {
                engine.hotColdRemaining(now: $0)
            }
            Spacer(minLength: 0)
            Button {
                lock(asTimeout: true)
            } label: {
                Label("Give up", systemImage: "flag")
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .disabled(isLocking)
            .accessibilityHint("Locks the fold where it is now, for half points on how close it is")
        }
    }
}

// MARK: - Hot & Cold pieces

/// The warmth color: cool blue far off, orange as it closes in, red on top of it. It steps
/// through neighboring hues (like a thermal camera) so the middle never turns gray.
enum InnerWarmth {
    private static let stops: [(at: Double, color: Color)] = [
        (0, .blue), (0.3, .purple), (0.55, .pink), (0.78, .orange), (1, .red),
    ]

    static func color(_ warmth: Double) -> Color {
        let w = min(max(warmth, 0), 1)
        for (a, b) in zip(stops, stops.dropFirst()) where w <= b.at {
            return a.color.mix(with: b.color, by: (w - a.at) / (b.at - a.at))
        }
        return .red
    }

    static func label(warmth: Double, onTarget: Bool, trend: Int) -> String {
        if onTarget { return "Hold still" }
        if warmth >= 0.75 { return "Hot" }
        if trend > 0 { return "Warmer" }
        if trend < 0 { return "Colder" }
        return warmth >= 0.4 ? "Warmer" : "Colder"
    }
}

/// The full-screen tint behind the Hot & Cold spread. A flat color whose hue follows the warmth,
/// glowing slowly once the fold is hot.
private struct InnerWarmthWash: View {
    var warmth: Double
    var onTarget: Bool
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = InnerWarmth.color(warmth)
        let base = 0.06 + 0.1 * warmth
        Group {
            if warmth >= 0.7, !isSnapshot, !reduceMotion {
                PhaseAnimator([0.0, 1.0]) { phase in
                    color.opacity(base + phase * 0.04)
                } animation: { _ in .smooth(duration: onTarget ? 0.6 : 1.4) }
            } else {
                color.opacity(base)
            }
        }
        .animation(.smooth(duration: 0.4), value: warmth)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The trailing page's hero: a big thermometer that fills with the warmth (a flame once it's on
/// target) and one call: "Colder", "Warmer", "Hot", "Hold still", then "Locked".
private struct InnerWarmthMeter: View {
    var warmth: Double
    var onTarget: Bool
    var trend: Int
    var isLocked: Bool
    var isWide: Bool
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.innerScale) private var scale

    var body: some View {
        let color = InnerWarmth.color(warmth)
        let call = isLocked ? "Locked" : InnerWarmth.label(warmth: warmth, onTarget: onTarget, trend: trend)
        let symbol = InnerRoom(minWidth: isWide ? 150 : 0, minHeight: 150, maxHeight: 320) { room in
            let side = min(room.width, room.height, 300)
            Image(systemName: onTarget || isLocked ? "flame.fill" : "thermometer.variable", variableValue: warmth)
                .font(.system(size: side * 0.56, weight: .regular))
                .foregroundStyle(color)
                .symbolRenderingMode(.hierarchical)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: onTarget)
                .symbolEffect(.bounce, value: isLocked)
                .symbolEffect(.breathe, isActive: warmth >= 0.75 && !isLocked && !isSnapshot && !reduceMotion)
                .frame(width: side, height: side)
                .background {
                    Circle()
                        .fill(color.opacity(0.10 + 0.22 * warmth))
                }
                .animation(.smooth(duration: 0.35), value: warmth)
        }
        let text = Text(call)
            .font(.system(size: 64 * scale, weight: .bold, design: .rounded))
            .foregroundStyle(warmth >= 0.6 ? color : .primary)
            .contentTransition(.interpolate)
            .animation(.smooth(duration: 0.35), value: call)
            .lineLimit(1)
            .minimumScaleFactor(0.5)

        Group {
            if isWide {
                HStack(spacing: 32) { symbol.frame(maxWidth: 280); text.frame(maxWidth: .infinity, alignment: .leading) }
            } else {
                VStack(spacing: 24) { symbol; text }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(call)
    }
}

// MARK: - Target

/// What the Folder folds to: one big glyph (or the number), its name and one line. Shape, ghost
/// and copy targets never show a number. Drawn on the page itself, no card.
struct InnerTargetCard: View {
    let target: Target
    /// Copycat: the Setter's name.
    var setter: String?

    var body: some View {
        switch target.kind {
        case .number:
            InnerFitNumeral(degrees: target.degrees, weight: .bold, minHeight: 100, max: 240)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Target: fold to \(Int(target.degrees.rounded())) degrees")
                .innerEntrance(2)
        case .shape(let shape):
            InnerHero(Text(shape.title)) { side in
                symbol(shape.symbol, side: side)
            } line: {
                Text(shape.detail)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Target: \(shape.title). \(shape.detail)")
        case .ghost:
            InnerHero(Text(target.title), artMin: 110, artMax: 300) { side in
                InnerGhostWedge(degrees: target.degrees)
                    .frame(width: side)
            } line: {
                Text(target.detail)
            }
        case .copy:
            let who = setter ?? "their"
            InnerHero(Text("Copy \(setter == nil ? who : who + "'s") fold")) { side in
                symbol("square.on.square", side: side)
            } line: {
                Text("Refold it from memory")
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Copy \(who)'s fold from memory")
        }
    }

    private func symbol(_ name: String, side: CGFloat) -> some View {
        Image(systemName: name)
            .font(.system(size: side * 0.8, weight: .light))
            .foregroundStyle(Theme.accent)
            .symbolRenderingMode(.hierarchical)
            .accessibilityHidden(true)
    }
}

/// The ghost target: a dashed wedge of an earlier fold that fades to a trace, with a way to peek again.
private struct InnerGhostWedge: View {
    var degrees: Double
    @Environment(\.innerSnapshot) private var isSnapshot
    @State private var faded = false
    @State private var peeks = 0

    var body: some View {
        VStack(spacing: 10) {
            FoldWedge(degrees: degrees, color: Theme.accent, lineWidth: 6, dashed: true)
                .opacity(isSnapshot ? 0.9 : (faded ? 0.1 : 0.9))
                .blur(radius: isSnapshot || !faded ? 0 : 2)
                .accessibilityLabel("The earlier fold, drawn as a fading wedge")
            Button("Show it again", systemImage: "eye") { peeks += 1 }
                .buttonStyle(.glass)
                .opacity(faded && !isSnapshot ? 1 : 0)
                .disabled(!faded)
        }
        .task(id: peeks) {
            guard !isSnapshot else { return }
            withAnimation(.smooth(duration: 0.3)) { faded = false }
            try? await Task.sleep(for: .seconds(peeks == 0 ? 2.2 : 1.4))
            guard !Task.isCancelled else { return }
            withAnimation(.smooth(duration: 2.2)) { faded = true }
        }
    }
}
