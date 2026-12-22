import SwiftUI

/// Coach mode, outside: the target, the live angle and which way to go, so the coach can talk
/// the Folder in before the clock runs out.
struct CoverCoachView: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(HingeModel.self) private var hinge

    /// Inside this many degrees counts as "right there".
    static let onTargetTolerance = 2.0

    var body: some View {
        let live = hinge.degrees
        let target = engine.current?.target
        let folder = engine.current?.folder ?? .a
        let folderName = Text(engine.config.name(folder)).foregroundStyle(Theme.seat(folder))

        VStack(alignment: .leading, spacing: 0) {
            CoverHeader(engine.coverRoundLabel, detail: "Coach", systemImage: "dot.radiowaves.left.and.right", live: true)
                .coverEntrance(0)

            // What to do, the live angle and what to say, beside the status items.
            VStack(alignment: .leading, spacing: 0) {
                CoverInstruction(Text("Talk \(folderName) in"), systemImage: "megaphone.fill")
                    .padding(.bottom, 8)
                Eyebrow("Live angle")
                Numeral(degrees: live, size: 88, precision: 1)
                if let target {
                    CoverCoachCue(target: target.degrees, live: live)
                        .padding(.top, 2)
                }
            }
            .coverMasthead()
            .padding(.top, 12)
            .coverEntrance(1)

            ProtractorArc(
                degrees: live,
                marks: target.map { [ArcMark(degrees: $0.degrees, color: .primary, label: "Target", style: .ray)] } ?? []
            )
            .animation(.smooth(duration: 0.2), value: live)
            .frame(maxWidth: .infinity)
            .padding(.top, 8)
            .coverEntrance(2)

            Spacer(minLength: 12)

            Panel {
                HStack(alignment: .center, spacing: 16) {
                    if let target {
                        CoverTargetSummary(target: target)
                    }
                    Spacer(minLength: 0)
                    CoverCoachTimer()
                }
            }
            .coverEntrance(3)
        }
    }
}

/// What to call out: "Open 12° more" / "Close 5°" / "Hold it there".
struct CoverCoachCue: View {
    var target: Double
    var live: Double

    var body: some View {
        let diff = target - live
        let onTarget = abs(diff) <= CoverCoachView.onTargetTolerance
        let amount = Int(abs(diff).rounded())
        let text = onTarget ? "Hold it there" : (diff > 0 ? "Open \(amount)° more" : "Close \(amount)°")
        let symbol = onTarget
            ? "checkmark.circle.fill"
            : (diff > 0 ? "arrow.left.and.line.vertical.and.arrow.right" : "arrow.right.and.line.vertical.and.arrow.left")

        Label {
            Text(text)
                .contentTransition(.numericText(value: diff))
        } icon: {
            Image(systemName: symbol)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.bounce, value: onTarget)
        }
        .font(.title.bold())
        .foregroundStyle(onTarget ? Color.green : Theme.accent)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .animation(.snappy, value: amount)
        .animation(.snappy, value: onTarget)
        .sensoryFeedback(.success, trigger: onTarget) { _, now in now }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// What the Folder is aiming for, with the real degrees (the coach is allowed to know).
struct CoverTargetSummary: View {
    var target: Target
    @Environment(MatchEngine.self) private var engine

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Eyebrow("Target")
            switch target.kind {
            case .shape(let shape):
                Label(shape.title, systemImage: shape.symbol)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
            case .number:
                EmptyView()
            case .ghost(let round):
                Label("Round \(round + 1)'s fold", systemImage: "arrow.uturn.backward")
                    .font(.headline)
                    .padding(.top, 2)
            case .copy(let setter):
                Label("\(engine.config.name(setter))'s fold", systemImage: "square.on.square")
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .padding(.top, 2)
            }
            Numeral(degrees: target.degrees, size: 48,
                    precision: target.degrees.rounded() == target.degrees ? 0 : 1,
                    color: Theme.accent)
                .fixedSize()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Target, \(target.title)")
        .accessibilityValue("\(target.degrees.formatted(.number.precision(.fractionLength(0...1)))) degrees")
    }
}

/// The 20-second clock as a draining ring with the seconds in the middle.
struct CoverCoachTimer: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.isSnapshot) private var isSnapshot

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: isSnapshot)) { context in
            let total = max(engine.config.coachSeconds, 1)
            let remaining = engine.coachRemaining(now: context.date) ?? total
            let seconds = Int(remaining.rounded(.up))
            let urgent = remaining <= 5

            Gauge(value: min(max(remaining / total, 0), 1)) {
                Image(systemName: "timer")
            } currentValueLabel: {
                Text("\(seconds)")
                    .font(Theme.numeral(22))
                    .monospacedDigit()
                    .contentTransition(.numericText(countsDown: true))
                    .animation(.snappy, value: seconds)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(urgent ? Color.red : Theme.accent)
            .scaleEffect(1.5)
            .frame(width: 96, height: 96)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time left")
            .accessibilityValue(remaining > 0 ? "\(seconds) seconds" : "Time's up")
        }
    }
}
