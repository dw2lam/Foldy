import SwiftUI

// MARK: - Warmth

/// How warm a Hot & Cold fold is, in the words a spectator would call out.
enum CoverWarmth: Int, Comparable {
    case colder, warmer, hot, onIt

    init(warmth: Double, error: Double) {
        if abs(error) <= MatchEngine.hotColdWindow {
            self = .onIt
        } else if warmth >= 0.7 {
            self = .hot
        } else if warmth >= 0.3 {
            self = .warmer
        } else {
            self = .colder
        }
    }

    static func < (lhs: CoverWarmth, rhs: CoverWarmth) -> Bool { lhs.rawValue < rhs.rawValue }

    var title: String {
        switch self {
        case .colder: "Colder"
        case .warmer: "Warmer"
        case .hot: "Hot"
        case .onIt: "On it"
        }
    }

    var symbol: String {
        switch self {
        case .colder: "snowflake"
        case .warmer: "thermometer.medium"
        case .hot: "flame.fill"
        case .onIt: "scope"
        }
    }

    /// Cool blue when far, through indigo and violet, to hot orange and red on the target.
    /// The stops line up with the label bands, so "Colder" always reads blue.
    static func color(_ warmth: Double) -> Color {
        let w = min(max(warmth, 0), 1)
        let stops: [(at: Double, color: Color)] = [(0, .blue), (0.3, .indigo), (0.55, .purple), (0.85, .orange), (1, .red)]
        for i in 1..<stops.count where w <= stops[i].at {
            let a = stops[i - 1], b = stops[i]
            return a.color.mix(with: b.color, by: (w - a.at) / (b.at - a.at))
        }
        return .red
    }
}

// MARK: - Spectator view

/// Hot & Cold, outside: the spectator watches the Folder hunt the target by warmth alone.
/// Shows the target, the live angle, how warm it is and the clock. The whole cover glows
/// with the warmth (`CoverLiveWarmthGlow`, drawn by `CoverRoot` behind this view).
struct CoverHotColdView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(HingeModel.self) private var hinge

    var body: some View {
        let round = engine.current
        let folder = round?.folder ?? .a
        let live = hinge.degrees
        let target = round?.target
        let warmth = engine.warmth(currentDegrees: live) ?? 0
        let level = CoverWarmth(warmth: warmth, error: target.map { live - $0.degrees } ?? 60)

        VStack(alignment: .leading, spacing: 0) {
            CoverHeader(engine.coverRoundLabel, detail: GameMode.hotCold.title, systemImage: "flame", live: true)
                .coverEntrance(0)

            if let target {
                CoverHuntTarget(folder: folder, target: target)
                    .coverMasthead()
                    .padding(.top, 14)
                    .coverEntrance(1)
            }

            Spacer(minLength: 12)

            VStack(spacing: 18) {
                Numeral(degrees: live, size: 150)
                    .animation(.snappy, value: Int(live.rounded()))
                    .accessibilityLabel("Live angle, \(Int(live.rounded())) degrees")
                CoverWarmthChip(level: level, warmth: warmth)
            }
            .frame(maxWidth: .infinity)
            .coverEntrance(2)

            Spacer(minLength: 12)

            CoverHotColdClock()
                .coverEntrance(3)
        }
    }
}

/// "Watch Mia hunt / Target / Honeycomb corner 120°".
private struct CoverHuntTarget: View {
    var folder: Seat
    var target: Target
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        let name = Text(engine.config.name(folder)).foregroundStyle(Theme.seat(folder))
        let precision = target.degrees.rounded() == target.degrees ? 0 : 1

        VStack(alignment: .leading, spacing: 2) {
            CoverInstruction(Text("Watch \(name) hunt"), systemImage: DuoGlyph.openOutside)
                .padding(.bottom, 8)
            Eyebrow("Target")
            if case .shape(let shape) = target.kind {
                Label(shape.title, systemImage: shape.symbol)
                    .font(.title.bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
                Numeral(degrees: target.degrees, size: 34, precision: precision, weight: .medium)
                    .fixedSize()
            } else {
                Numeral(degrees: target.degrees, size: 64, precision: precision)
                    .fixedSize()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Watch \(engine.config.name(folder)) hunt for \(target.title)")
        .accessibilityValue("\(target.degrees.formatted(.number.precision(.fractionLength(0...1)))) degrees")
    }
}

/// "🔥 Hot" on tinted glass. When the fold is on the target a lock buds off the chip: the fold
/// locks itself once it holds there.
private struct CoverWarmthChip: View {
    var level: CoverWarmth
    var warmth: Double

    @Namespace private var glass
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = CoverWarmth.color(warmth)
        let tint = Glass.regular.tint(color.opacity(0.32))

        GlassEffectContainer(spacing: 18) {
            HStack(spacing: 10) {
                Label {
                    Text(level.title)
                        .contentTransition(.interpolate)
                } icon: {
                    Image(systemName: level.symbol)
                        .foregroundStyle(color.mix(with: .white, by: 0.35))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: !reduceMotion && level == .onIt)
                }
                .font(.title.bold())
                .padding(.horizontal, 26)
                .padding(.vertical, 14)
                .glassEffect(tint, in: .capsule)
                .glassEffectID("warmth", in: glass)

                if level == .onIt {
                    // Holding still on it locks the fold.
                    Image(systemName: DuoGlyph.lock)
                        .font(.title2)
                        .symbolRenderingMode(.hierarchical)
                        .symbolEffect(.pulse, isActive: !isSnapshot && !reduceMotion)
                        .frame(width: 60, height: 60)
                        .glassEffect(tint, in: .circle)
                        .glassEffectID("lock", in: glass)
                }
            }
        }
        .animation(CoverMotion.state(reduceMotion: reduceMotion), value: level)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(level.title)
    }
}

/// The clock: the Folder's time so far, and a bar filling toward the 30-second limit.
private struct CoverHotColdClock: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: isSnapshot)) { context in
            let limit = MatchEngine.hotColdLimit
            let elapsed = min(engine.foldElapsed(now: context.date) ?? 0, limit)
            let remaining = engine.hotColdRemaining(now: context.date) ?? limit
            let left = Int(remaining.rounded(.up))
            let urgent = remaining <= 5

            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    ZStack(alignment: .leading) {
                        if urgent {
                            Label(remaining > 0 ? "\(left) s left" : "Time's up", systemImage: "timer")
                                .foregroundStyle(.red)
                                .contentTransition(.numericText(countsDown: true))
                                .transition(CoverMotion.swap(reduceMotion: reduceMotion))
                        } else {
                            Label("Time", systemImage: "timer")
                                .foregroundStyle(.secondary)
                                .transition(CoverMotion.swap(reduceMotion: reduceMotion))
                        }
                    }
                    .font(.title3.weight(.semibold))
                    .animation(.snappy, value: left)
                    Spacer(minLength: 12)
                    CoverSeconds(seconds: (elapsed * 10).rounded(.down) / 10, size: 44)
                }
                Gauge(value: elapsed, in: 0...limit) {
                    Text("Time")
                }
                .gaugeStyle(.accessoryLinearCapacity)
                .tint(urgent ? Color.red : Theme.accent)
                .labelsHidden()
            }
            .padding(20)
            .glassEffect(.regular, in: .rect(cornerRadius: Theme.corner))
            .animation(CoverMotion.state(reduceMotion: reduceMotion), value: urgent)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time")
            .accessibilityValue(remaining > 0
                                ? "\(Int(elapsed)) seconds, \(left) left"
                                : "Time's up")
        }
    }
}

/// "6.4 s": rounded numerals with a quieter unit, for times.
struct CoverSeconds: View {
    var seconds: Double
    var size: CGFloat
    var color: Color = .primary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.08) {
            Text(seconds, format: .number.precision(.fractionLength(1)))
                .font(Theme.numeral(size))
                .monospacedDigit()
                .contentTransition(.numericText(value: seconds))
                .foregroundStyle(color)
            Text("s")
                .font(Theme.numeral(size * 0.5, weight: .semibold))
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(seconds.formatted(.number.precision(.fractionLength(1)))) seconds")
    }
}

// MARK: - Glow

/// The full-bleed warmth light behind the spectator view, following the live hinge.
struct CoverLiveWarmthGlow: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(HingeModel.self) private var hinge

    var body: some View {
        CoverWarmthGlow(warmth: engine.warmth(currentDegrees: hinge.degrees) ?? 0)
    }
}

/// After a Hot & Cold round the glow settles: hot if the target was found, cooler if time ran out.
struct CoverRevealWarmthGlow: View {
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        // Found: a warm orange, not the alarm red of the very top of the scale.
        let warmth: Double = engine.current.map { round in
            round.timedOut ? MatchEngine.warmth(error: round.folderError ?? 60) : 0.85
        } ?? 0
        CoverWarmthGlow(warmth: warmth, settled: true)
    }
}

/// A soft pool of light on black, cool blue far from the target and hot orange-red on it.
/// It grows and brightens as the fold warms, and swells slowly once it's hot.
struct CoverWarmthGlow: View {
    var warmth: Double
    /// A dimmer, still glow for after the round.
    var settled = false

    var body: some View {
        let w = min(max(warmth, 0), 1)
        let color = CoverWarmth.color(w)
        let strength = settled ? 0.4 : 1.0

        GeometryReader { proxy in
            let size = proxy.size
            let diameter = size.width * (0.75 + 0.45 * w)
            ZStack {
                // A faint wash so the whole cover takes the temperature, then a pool of light
                // behind the live angle. The edges stay close to black.
                color.opacity((0.04 + 0.08 * w) * strength)
                Circle()
                    .fill(color)
                    .frame(width: diameter, height: diameter)
                    .blur(radius: diameter * 0.24)
                    .opacity((0.28 + 0.4 * w) * strength)
                    .coverBreathe(!settled && w >= 0.7, scale: 1.08, dim: 0.78, period: w >= 0.92 ? 1.4 : 2.2)
                    .position(x: size.width / 2, y: size.height * 0.5)
            }
            .frame(width: size.width, height: size.height)
        }
        .animation(.smooth(duration: 0.8), value: w)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
