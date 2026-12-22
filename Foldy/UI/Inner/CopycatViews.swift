import SwiftUI

// Copycat's three phases before the copy: the Setter folds any angle and locks it, holds it while
// the Copier studies it from outside, then opens the phone flat and hands it over. The Setter is
// `round.reader`; the Copier (the scored player) is `round.folder`. Only the Setter, who is
// holding the phone, ever sees the number.

/// Range a Copycat fold must sit in, so it can't be "shut" or "flat".
enum InnerCopycat {
    static let range: ClosedRange<Double> = 20...170
}

// MARK: - Setting

/// "Set a fold for {copier}": the live angle, and Lock.
struct SetterView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine

    @State private var isLocking = false

    private var inRange: Bool { InnerCopycat.range.contains(hinge.degrees) }

    var body: some View {
        Group {
            if let round = engine.current {
                TwoPage {
                    promptPage(round)
                } trailing: {
                    livePage(round)
                }
                .innerSpread()
            }
        }
        .innerMatchExit()
        .sensoryFeedback(.impact(weight: .heavy), trigger: isLocking) { _, new in new }
        .sensoryFeedback(.warning, trigger: inRange) { old, new in old && !new }
        .sensoryFeedback(.selection, trigger: Int(hinge.degrees / 5))
    }

    private func promptPage(_ round: Round) -> some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            InnerHero(Text("Set a fold for \(InnerFmt.name(round.folder, engine))"), artMax: 180) { side in
                InnerDuo(InnerRole.sets.glyph, size: side * 0.55, tint: Theme.seat(round.reader))
            } line: {
                Text("Fold anywhere from 20° to 170°, then lock.")
            }
        }
    }

    /// The live angle (only the Setter sees it), one line, and Lock.
    private func livePage(_ round: Round) -> some View {
        // Never scrolls: the hero shrinks instead, so Lock is always on the page.
        InnerPage(scrolls: false) {
            InnerFitNumeral(degrees: hinge.degrees, color: inRange ? .primary : .orange, minHeight: 96, max: 200) {
                EmptyView()
            } below: {
                Group {
                    if inRange {
                        Label("Only you see this", systemImage: "eye")
                            .foregroundStyle(.secondary)
                    } else {
                        Label(hinge.degrees < InnerCopycat.range.lowerBound ? "Open it a little more" : "Close it a little",
                              systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                    }
                }
                .font(.title3.weight(.medium))
                .id(inRange)
                .transition(.blurReplace)
            }
            .animation(.snappy, value: hinge.degrees.rounded())
            .animation(.smooth(duration: 0.3), value: inRange)
            .innerEntrance(2)
        } footer: {
            Button {
                guard !isLocking, inRange, engine.phase == .setting else { return }
                let reading = hinge.lockReading()
                withAnimation(.snappy) { isLocking = true }
                Task {
                    try? await Task.sleep(for: .milliseconds(220))
                    engine.lockSetting(at: reading)
                }
            } label: {
                Label(isLocking ? "Locked" : "Lock this fold", systemImage: isLocking ? DuoGlyph.lock : DuoGlyph.unlock)
                    .symbolRenderingMode(.hierarchical)
                    .imageScale(.large)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.extraLarge)
            .symbolEffect(.bounce, value: isLocking)
            .disabled(!inRange && !isLocking)
            .allowsHitTesting(!isLocking)
            .accessibilityHint("\(engine.config.name(round.folder)) then studies this fold")
            .innerEntrance(4)
        }
    }
}

// MARK: - Study

/// "Hold it still" while the Copier studies the fold: a countdown ring and a line that warns if
/// the hinge drifts off the set fold. Moves on by itself when the time is up.
struct StudyView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var didFinish = false
    @State private var appeared = false

    private var drift: Double { engine.studyDrift(currentDegrees: hinge.degrees) ?? 0 }
    private var isDrifting: Bool { abs(drift) > MatchEngine.driftTolerance }

    var body: some View {
        Group {
            if let round = engine.current {
                TwoPage {
                    holdPage(round)
                } trailing: {
                    clockPage(round)
                }
                .innerSpread()
            }
        }
        .innerMatchExit()
        .sensoryFeedback(.warning, trigger: isDrifting) { _, new in new }
        .onAppear { appeared = true }
        .task(id: engine.studyStartedAt) {
            // Snapshots render the task too, so they skip the timer.
            guard !isSnapshot, let remaining = engine.studyRemaining() else { return }
            try? await Task.sleep(for: .seconds(remaining))
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func finish() {
        guard !didFinish, engine.phase == .study else { return }
        didFinish = true
        engine.finishStudy()
    }

    private func holdPage(_ round: Round) -> some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            InnerHero(Text("Hold it still"), artMax: 190) { side in
                InnerLockBadge(appeared: appeared, size: side)
            } line: {
                Text("\(engine.config.name(round.folder)) is studying your fold.")
            }
        }
    }

    /// The study clock, and one line on whether the fold is still where it was set.
    private func clockPage(_ round: Round) -> some View {
        InnerPage {
            InnerHero(nil, artMin: 160, artMax: 340) { side in
                InnerCountdownRing(total: MatchEngine.studySeconds, diameter: side, urgentBelow: 1.5) {
                    engine.studyRemaining(now: $0)
                }
            } line: {
                Group {
                    if isDrifting {
                        Label(drift > 0 ? "Close it a touch" : "Open it a touch", systemImage: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                            .symbolEffect(.pulse, isActive: !isSnapshot && !reduceMotion)
                    } else {
                        Label("Steady", systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.green)
                    }
                }
                .font(.title2.weight(.semibold))
                .id(isDrifting)
                .transition(.blurReplace)
            }
            .animation(.smooth(duration: 0.3), value: isDrifting)
        }
    }
}

// MARK: - Reset

/// "Open it flat and hand it to {copier}": a gauge that fills as the phone opens. The engine moves
/// on by itself once the phone is flat; Skip is the fallback.
struct ResetView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(\.crease) private var crease

    /// Where "flat" begins (the hinge's flat posture).
    private static let flat = 172.0

    private var shape: InnerPageShape { InnerPageShape(crease) }

    var body: some View {
        Group {
            if let round = engine.current {
                TwoPage {
                    handOverPage(round)
                } trailing: {
                    progressPage(round)
                }
                .innerSpread()
            }
        }
        .innerMatchExit()
        .sensoryFeedback(.selection, trigger: Int(progress * 10))
    }

    /// 0 at the set fold, 1 at flat. Measured from the set fold, so the gauge gives nothing away.
    private var progress: Double {
        let start = min(engine.current?.target.degrees ?? 90, Self.flat - 1)
        return min(max((hinge.degrees - start) / (Self.flat - start), 0), 1)
    }

    private func handOverPage(_ round: Round) -> some View {
        InnerPage {
            InnerHeader(title: nil, eyebrow: InnerFmt.roundLabel(engine))
                .innerEntrance(1)
        } hero: {
            InnerHero(Text("Open it flat and hand it to \(InnerFmt.name(round.folder, engine))"), artMax: 190) { side in
                // The phone opening out.
                InnerOpeningPhone(size: side * 0.6, upright: shape.isWide)
            } line: {
                Text("Their turn starts once it's flat.")
            }
        }
    }

    private func progressPage(_ round: Round) -> some View {
        InnerPage {
            InnerHero(Text(progress >= 1 ? "Flat" : (progress > 0.6 ? "Almost flat" : "Keep opening")),
                      artMin: 150, artMax: 340) { side in
                InnerProgressRing(progress: progress, posture: hinge.posture, upright: shape.isWide, diameter: side)
            }
            .animation(.smooth(duration: 0.3), value: progress >= 1)
            .animation(.smooth(duration: 0.3), value: progress > 0.6)
        } footer: {
            Button("Skip") { engine.beginCopy() }
                .buttonStyle(.glass)
                .controlSize(.large)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityHint("Starts \(engine.config.name(round.folder))'s copy now")
                .innerEntrance(4)
        }
    }
}

/// A big capacity ring that fills toward flat, with the real phone's live posture in the middle
/// (and Apple's ready glyph once it's flat).
private struct InnerProgressRing: View {
    var progress: Double
    var posture: Posture
    var upright: Bool
    var diameter: CGFloat
    @State private var natural: CGFloat = 0
    /// The accessory gauge's usual size, used until it's measured (and in offscreen snapshots,
    /// which render before the measurement lands).
    private static let typicalNatural: CGFloat = 58

    var body: some View {
        ZStack {
            Gauge(value: progress, in: 0...1) {
                EmptyView()
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(progress >= 1 ? .green : Theme.accent)
            .labelsHidden()
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { natural = $0 }
            .scaleEffect(diameter / (natural > 0 ? natural : Self.typicalNatural))
            .frame(width: diameter, height: diameter)
            .animation(.smooth(duration: 0.3), value: progress)

            InnerDuo(progress >= 1 ? DuoGlyph.ready : DuoGlyph.posture(posture, upright: upright),
                     size: diameter * 0.26, tint: progress >= 1 ? .green : .secondary)
                .animation(.smooth, value: progress >= 1)
                .animation(.smooth, value: posture)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Opening the phone")
        .accessibilityValue(progress >= 1 ? "Flat" : "\(Int(progress * 100)) percent of the way to flat")
    }
}

/// Apple's iPhone Duo opening out flat, over and over, as a hint: the partly open glyph morphs
/// into the flat one. Shows it flat in snapshots and with Reduce Motion on.
private struct InnerOpeningPhone: View {
    var size: CGFloat
    var upright = false
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let open = DuoGlyph.posture(.flat, upright: upright)
        Group {
            if isSnapshot || reduceMotion {
                InnerDuo(open, size: size)
            } else {
                PhaseAnimator([DuoGlyph.posture(.book, upright: upright), open]) { glyph in
                    InnerDuo(glyph, size: size)
                } animation: { glyph in
                    glyph == open ? .smooth(duration: 0.8).delay(0.9) : .smooth(duration: 0.8).delay(1.4)
                }
            }
        }
        .frame(width: size * 1.35, height: size * 1.2)
        .accessibilityHidden(true)
    }
}
