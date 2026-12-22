import SwiftUI

// The tutorial's illustrations. Each scene is drawn on a fixed 360×280 stage and scaled to fit its
// page, so it reads the same with the crease either way. Each has one hero (usually one big iPhone
// Duo glyph), with people and sight lines only where they are the point. Scenes loop gently with a
// `PhaseAnimator`; with Reduce Motion, or in a snapshot, they show their settled state.
//
// The phone is always Apple's own iPhone Duo artwork, the iPhone Duo SF Symbols (`DuoGlyph`):
// sized and tinted only, and moved between postures by swapping symbols with the system's replace
// effect. Foldy's own instruments (FoldWedge, ProtractorArc) draw the continuous angle beside it.
// The tour's hinge and postures scenes read the live hinge.

/// One step's picture, scaled to fill `size` (keeping its shape).
struct TutorialIllustration: View {
    var scene: TutorialScene

    static let stage = CGSize(width: 360, height: 280)

    var body: some View {
        Group {
            switch scene {
            case .duelSeats: TableScene(rightLabel: "Reader")
            case .duelFold: FoldAndLockScene(seat: .a, path: [176, 60, 92])
            case .duelRead: ReadScene()
            case .duelReveal: RevealScene()
            case .swap: SwapScene()
            case .coachTeam: TableScene(rightLabel: "Coach")
            case .coachCover: CoachCoverScene()
            case .coachTalk: CoachTalkScene()
            case .coachClock: CoachClockScene()
            case .copySet: FoldAndLockScene(seat: .b, path: [176, 58, 140])
            case .copyStudy: CopyStudyScene()
            case .copyFlat: CopyFlatScene()
            case .copyRefold: CopyRefoldScene()
            case .hotTarget: HotTargetScene()
            case .hotWarmth: HotWarmthScene()
            case .hotHold: HotHoldScene()
            case .hotClock: HotClockScene()
            case .protractorLive: ProtractorLiveScene()
            case .protractorOutside: ProtractorOutsideScene()
            case .protractorPins: ProtractorPinsScene()
            case .tourScreens: TourScreensScene()
            // Drawn at the page's own size: see `TutorialPageIllustration`.
            case .tourHinge: EmptyView()
            case .tourPostures: TourPosturesScene()
            }
        }
        .frame(width: Self.stage.width, height: Self.stage.height)
        // Decorative: the steps page says the same thing in words.
        .dynamicTypeSize(.large)
        .accessibilityHidden(true)
    }
}

// MARK: - Looping

/// Runs `content` through `count` phases, forever. Reduce Motion and snapshots get `settled`.
private struct TutorialLoop<Content: View>: View {
    var count: Int
    var settled: Int
    var timing: (Int) -> Animation
    @ViewBuilder var content: (Int) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.innerSnapshot) private var isSnapshot

    var body: some View {
        if reduceMotion || isSnapshot {
            content(settled)
        } else {
            PhaseAnimator(Array(0..<count), content: content, animation: timing)
        }
    }
}

/// A value per phase; phases past the end keep the last value.
private func pick<T>(_ phase: Int, _ values: [T]) -> T {
    values[min(max(phase, 0), values.count - 1)]
}

// MARK: - Pieces

/// A player: a seat-colored figure with a name under it.
private struct TutorialPerson: View {
    var seat: Seat
    var label: String
    var size: CGFloat = 54

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "person.fill")
                .font(.system(size: size))
                .foregroundStyle(Theme.seat(seat))
            Text(label)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Theme.seat(seat))
                .contentTransition(.interpolate)
                .fixedSize()
        }
    }
}

/// Apple's iPhone Duo artwork: one of the iPhone Duo SF Symbols, sized and tinted only (see
/// `DuoGlyph`). Changing `name` morphs it with the system's replace effect.
private struct DuoArt: View {
    var name: String
    var size: CGFloat
    var tint: Color = .primary

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .contentTransition(.symbolEffect(.replace))
    }
}

/// The glyph for a fold of `degrees`, held like a book.
private func duoGlyph(_ degrees: Double) -> String {
    DuoGlyph.posture(Posture(degrees: degrees, status: .unknown))
}

/// A dashed line of sight from a player to what they look at.
private struct SightLine: View {
    var from: CGPoint
    var to: CGPoint
    var color: Color

    var body: some View {
        ZStack {
            Path { p in
                p.move(to: from)
                p.addLine(to: to)
            }
            .stroke(color.opacity(0.7), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: [2, 7]))
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
                .position(to)
        }
    }
}

/// The outside (cover) screen: always dark, like StandBy.
private struct CoverMini<Content: View>: View {
    var width: CGFloat = 132
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            content
        }
        .padding(12)
        .frame(width: width, height: width * 1.455, alignment: .topLeading)
        .background(.black, in: .rect(cornerRadius: 22))
        .overlay {
            RoundedRectangle(cornerRadius: 22)
                .strokeBorder(Color(.separator), lineWidth: 1.5)
        }
        .environment(\.colorScheme, .dark)
    }
}

/// The game's Lock button, with a finger that taps it when `pressed`. `phone` locks the fold
/// itself, so it wears the iPhone Duo lock glyph.
private struct LockMini: View {
    var locked: Bool
    var title = "Lock"
    var pressed = false
    var phone = true

    var body: some View {
        Label {
            Text(locked ? "Locked" : title)
        } icon: {
            Image(systemName: phone ? (locked ? DuoGlyph.lock : DuoGlyph.unlock) : (locked ? "lock.fill" : "lock.open.fill"))
                .contentTransition(.symbolEffect(.replace))
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white)
        .contentTransition(.interpolate)
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Theme.accent, in: .capsule)
        .scaleEffect(pressed ? 0.94 : 1)
        .fixedSize()
        .overlay(alignment: .bottomTrailing) {
            Image(systemName: "hand.point.up.left.fill")
                .font(.system(size: 30))
                .foregroundStyle(.primary)
                .shadow(color: Color(.systemBackground), radius: 0, x: 1, y: 1)
                .offset(x: pressed ? 4 : 22, y: pressed ? 16 : 30)
                .opacity(locked && !pressed ? 0 : 1)
        }
    }
}

/// A countdown ring with its seconds inside.
private struct RingClock: View {
    var remaining: Double
    var total: Double
    var size: CGFloat = 120
    var tint: Color = Theme.accent

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color(.tertiarySystemFill), lineWidth: size * 0.09)
            Circle()
                .trim(from: 0, to: max(0, min(1, remaining / total)))
                .stroke(tint, style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(Int(remaining.rounded()))")
                    .font(Theme.numeral(size * 0.34, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: remaining))
                Text("sec")
                    .font(.system(size: size * 0.12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Seating

/// Two players with the phone between them: the one holding it sees the inside screen, the one
/// across sees the cover.
private struct TableScene: View {
    var rightLabel: String

    var body: some View {
        // Each side lights up in turn; settled, both are lit.
        TutorialLoop(count: 2, settled: 9) { _ in .smooth(duration: 0.9).delay(1.3) } content: { p in
            let leftOn = p != 1, rightOn = p != 0
            ZStack {
                SightLine(from: CGPoint(x: 58, y: 120), to: CGPoint(x: 76, y: 132), color: Theme.seat(.a))
                    .opacity(leftOn ? 1 : 0.25)
                SightLine(from: CGPoint(x: 302, y: 120), to: CGPoint(x: 284, y: 132), color: Theme.seat(.b))
                    .opacity(rightOn ? 1 : 0.25)
                DuoArt(name: DuoGlyph.open, size: 68, tint: leftOn ? Theme.seat(.a) : .secondary)
                    .position(x: 128, y: 140)
                DuoArt(name: DuoGlyph.openOutside, size: 68, tint: rightOn ? Theme.seat(.b) : .secondary)
                    .position(x: 232, y: 140)
                TutorialPerson(seat: .a, label: "Folder", size: 46)
                    .position(x: 34, y: 150)
                TutorialPerson(seat: .b, label: rightLabel, size: 46)
                    .position(x: 326, y: 150)
            }
        }
    }
}

// MARK: - Fold & Read

/// The phone folding to an angle by feel, then Lock.
private struct FoldAndLockScene: View {
    var seat: Seat
    var path: [Double]

    var body: some View {
        // Fold, settle, tap Lock, then the finger lifts away (settled: locked, no finger).
        TutorialLoop(count: 5, settled: 4) { p in
            switch p {
            case 1: .smooth(duration: 1.1).delay(0.6)
            case 2: .smooth(duration: 0.8)
            case 3: .snappy(duration: 0.35).delay(0.5)
            case 4: .smooth(duration: 0.5).delay(0.3)
            default: .smooth(duration: 0.8).delay(1.6)
            }
        } content: { p in
            ZStack {
                DuoArt(name: duoGlyph(pick(p, path)), size: 140, tint: Theme.seat(seat))
                    .position(x: 180, y: 104)
                LockMini(locked: p >= 3, pressed: p == 3)
                    .position(x: 180, y: 240)
            }
        }
    }
}

private struct ReadScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 1) { p in
            p == 0 ? .smooth(duration: 0.8).delay(1.6) : .smooth(duration: 0.8).delay(0.6)
        } content: { p in
            ZStack {
                SightLine(from: CGPoint(x: 290, y: 120), to: CGPoint(x: 222, y: 128), color: Theme.seat(.b))
                    .opacity(p == 1 ? 1 : 0.25)
                // The folder's locked fold, held up for the reader.
                DuoArt(name: DuoGlyph.tent, size: 140, tint: Theme.seat(.a))
                    .position(x: 146, y: 140)
                TutorialPerson(seat: .b, label: "Reader", size: 50)
                    .position(x: 316, y: 150)
            }
        }
    }
}

private struct RevealScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 1) { p in
            p == 1 ? .spring(duration: 1.2, bounce: 0.15).delay(0.5) : .smooth(duration: 0.6).delay(2.2)
        } content: { p in
            ProtractorArc(degrees: pick(p, [0.0, 94]), marks: [
                ArcMark(degrees: 90, color: .secondary, style: .ray),
                ArcMark(degrees: 104, color: Theme.seat(.b)),
            ], showsLabels: false)
            .frame(width: 344)
            .position(x: 180, y: 140)
        }
    }
}

/// Close it, hand it over, open it: the roles swap as it changes hands.
private struct SwapScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 1) { p in
            switch p {
            case 1: .smooth(duration: 0.8).delay(1.2)
            case 2: .smooth(duration: 0.8).delay(1.4)
            default: .smooth(duration: 0.8).delay(1.8)
            }
        } content: { p in
            let swapped = p >= 2
            ZStack {
                DuoArt(name: pick(p, [DuoGlyph.close, DuoGlyph.handOver, DuoGlyph.open]), size: 132,
                       tint: pick(p, [Theme.seat(.a), Color.primary, Theme.seat(.b)]))
                    .frame(width: 190, height: 170)
                    .position(x: 180, y: 140)
                TutorialPerson(seat: .a, label: swapped ? "Reader" : "Folder", size: 46)
                    .position(x: 34, y: 150)
                TutorialPerson(seat: .b, label: swapped ? "Folder" : "Reader", size: 46)
                    .position(x: 326, y: 150)
            }
        }
    }
}

// MARK: - Coach

private struct CoachCoverScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 2) { p in
            p == 0 ? .smooth(duration: 0.8).delay(1.6) : .smooth(duration: 1.0).delay(0.7)
        } content: { p in
            CoverMini(width: 176) {
                Label("Target 72°", systemImage: "scope")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Theme.accent)
                Spacer(minLength: 0)
                Numeral(degrees: pick(p, [56.0, 81, 72]), size: 60, color: .white)
                    .frame(maxWidth: .infinity)
                Spacer(minLength: 0)
            }
            .position(x: 180, y: 140)
        }
    }
}

private struct CoachTalkScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 2) { p in
            p == 0 ? .smooth(duration: 0.8).delay(1.6) : .smooth(duration: 1.0).delay(0.9)
        } content: { p in
            ZStack {
                DuoArt(name: duoGlyph(pick(p, [150.0, 60, 96])), size: 140, tint: Theme.seat(.a))
                    .position(x: 132, y: 150)
                Text(pick(p, ["Close more", "Open a bit", "Stop!"]))
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.seat(.b))
                    .contentTransition(.interpolate)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(Color(.tertiarySystemFill), in: .rect(cornerRadius: 16))
                    .fixedSize()
                    .position(x: 296, y: 56)
                TutorialPerson(seat: .b, label: "Coach", size: 50)
                    .position(x: 306, y: 168)
            }
        }
    }
}

private struct CoachClockScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 2) { p in
            switch p {
            case 1: .smooth(duration: 2.4).delay(0.4)
            case 2: .snappy(duration: 0.35).delay(0.2)
            default: .smooth(duration: 0.8).delay(1.6)
            }
        } content: { p in
            ZStack {
                RingClock(remaining: pick(p, [20.0, 8, 8]), total: 20, size: 164)
                    .position(x: 116, y: 140)
                DuoArt(name: p >= 2 ? DuoGlyph.lock : DuoGlyph.unlock, size: 92, tint: Theme.seat(.a))
                    .symbolEffect(.bounce, value: p >= 2)
                    .position(x: 272, y: 140)
            }
        }
    }
}

// MARK: - Copycat

private struct CopyStudyScene: View {
    var body: some View {
        TutorialLoop(count: 4, settled: 2) { p in
            p == 0 ? .smooth(duration: 0.6).delay(1.4) : .smooth(duration: 0.5).delay(0.5)
        } content: { p in
            ZStack {
                SightLine(from: CGPoint(x: 290, y: 140), to: CGPoint(x: 222, y: 140), color: Theme.seat(.a))
                DuoArt(name: DuoGlyph.tent, size: 140, tint: Theme.seat(.b))
                    .position(x: 146, y: 140)
                RingClock(remaining: pick(p, [4.0, 3, 2, 1]), total: 4, size: 58, tint: Theme.seat(.a))
                    .position(x: 316, y: 52)
                TutorialPerson(seat: .a, label: "Copier", size: 50)
                    .position(x: 316, y: 170)
            }
        }
    }
}

private struct CopyFlatScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 1) { p in
            switch p {
            case 1: .smooth(duration: 0.9).delay(0.8)
            case 2: .smooth(duration: 0.8).delay(1.2)
            default: .smooth(duration: 0.8).delay(1.6)
            }
        } content: { p in
            DuoArt(name: pick(p, [DuoGlyph.partial, DuoGlyph.open, DuoGlyph.handOver]), size: 150,
                   tint: p >= 2 ? Theme.seat(.a) : Theme.seat(.b))
                .frame(width: 280, height: 240)
                .position(x: 180, y: 140)
        }
    }
}

private struct CopyRefoldScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 2) { p in
            p == 0 ? .smooth(duration: 0.8).delay(1.6) : .smooth(duration: 1.0).delay(0.6)
        } content: { p in
            let degrees = pick(p, [176.0, 96, 124])
            ZStack {
                DuoArt(name: duoGlyph(degrees), size: 116, tint: Theme.seat(.a))
                    .position(x: 116, y: 140)
                // The remembered fold (dashed) and the copy.
                ZStack {
                    FoldWedge(degrees: 124, color: .secondary, lineWidth: 4, dashed: true)
                    FoldWedge(degrees: degrees, color: Theme.accent, lineWidth: 6)
                }
                .frame(width: 128)
                .position(x: 272, y: 150)
            }
        }
    }
}

// MARK: - Hot & Cold

private struct HotTargetScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 1) { p in
            p == 0 ? .smooth(duration: 0.8).delay(1.4) : .bouncy(duration: 0.6).delay(0.6)
        } content: { p in
            VStack(spacing: 14) {
                Image(systemName: "clock")
                    .font(.system(size: 96, weight: .regular))
                    .foregroundStyle(Theme.accent)
                    .scaleEffect(p == 1 ? 1 : 0.94)
                Text("Clock at 5:00")
                    .font(.system(size: 24, weight: .semibold))
                    .fixedSize()
            }
            .position(x: 180, y: 140)
        }
    }
}

private struct HotWarmthScene: View {
    var body: some View {
        TutorialLoop(count: 4, settled: 2) { p in
            p == 0 ? .smooth(duration: 0.9).delay(1.4) : .smooth(duration: 1.0).delay(0.5)
        } content: { p in
            let warmth = pick(p, [0.04, 0.4, 0.78, 1.0])
            VStack(spacing: 8) {
                Image(systemName: warmth > 0.6 ? "flame.fill" : "snowflake")
                    .font(.system(size: 56, weight: .semibold))
                    .contentTransition(.symbolEffect(.replace))
                Text(pick(p, ["Cold", "Warmer", "Hot", "On it"]))
                    .font(.system(size: 28, weight: .bold))
                    .contentTransition(.interpolate)
            }
            .foregroundStyle(.white)
            .frame(width: 220, height: 240)
            .background(Color.blue.mix(with: .orange, by: warmth), in: .rect(cornerRadius: 30))
            .position(x: 180, y: 140)
        }
    }
}

private struct HotHoldScene: View {
    var body: some View {
        TutorialLoop(count: 3, settled: 2) { p in
            switch p {
            case 1: .smooth(duration: 0.9).delay(0.6)
            case 2: .bouncy(duration: 0.5)
            default: .smooth(duration: 0.6).delay(1.8)
            }
        } content: { p in
            ZStack {
                Circle()
                    .fill(Color.orange.opacity(0.16))
                Circle()
                    .trim(from: 0, to: pick(p, [0.0, 1, 1]))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                DuoArt(name: p >= 2 ? DuoGlyph.lock : DuoGlyph.unlock, size: 76, tint: Theme.accent)
            }
            .frame(width: 200, height: 200)
            .position(x: 180, y: 140)
        }
    }
}

private struct HotClockScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 1) { p in
            p == 1 ? .smooth(duration: 2.0).delay(0.4) : .smooth(duration: 0.8).delay(1.8)
        } content: { p in
            ZStack {
                RingClock(remaining: pick(p, [30.0, 23]), total: 30, size: 164)
                    .position(x: 116, y: 140)
                Label("Give up", systemImage: "flag")
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.horizontal, 18)
                    .padding(.vertical, 11)
                    .background(Color(.tertiarySystemFill), in: .capsule)
                    .fixedSize()
                    .position(x: 276, y: 140)
            }
        }
    }
}

// MARK: - Protractor

private struct ProtractorLiveScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 9) { _ in .smooth(duration: 1.6).delay(0.6) } content: { p in
            let degrees = p == 9 ? 112 : pick(p, [58.0, 142])
            ZStack {
                Numeral(degrees: degrees, size: 48)
                    .position(x: 180, y: 36)
                ProtractorArc(degrees: degrees)
                    .frame(width: 340)
                    .position(x: 180, y: 180)
            }
        }
    }
}

private struct ProtractorOutsideScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 9) { _ in .smooth(duration: 1.6).delay(0.6) } content: { p in
            let degrees = p == 9 ? 112 : pick(p, [80.0, 130])
            CoverMini(width: 176) {
                Text("Inside")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                Numeral(degrees: degrees, size: 56, color: .white)
                Spacer(minLength: 0)
                Text("Outside")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.secondary)
                Numeral(degrees: 360 - degrees, size: 34, color: .white, weight: .medium)
            }
            .position(x: 180, y: 140)
        }
    }
}

private struct ProtractorPinsScene: View {
    var body: some View {
        TutorialLoop(count: 4, settled: 3) { p in
            switch p {
            case 1, 3: .bouncy(duration: 0.4).delay(0.4)
            case 2: .smooth(duration: 1.2).delay(0.6)
            default: .smooth(duration: 0.8).delay(1.8)
            }
        } content: { p in
            let pins: [ArcMark] = [
                p >= 1 ? ArcMark(degrees: 45, color: Theme.seat(.a), label: "1") : nil,
                p >= 3 ? ArcMark(degrees: 132, color: Theme.seat(.b), label: "2") : nil,
            ].compactMap { $0 }
            ZStack {
                ProtractorArc(degrees: pick(p, [45.0, 45, 132, 132]), marks: pins)
                    .frame(width: 320)
                    .position(x: 180, y: 106)
                Label("Pin", systemImage: "pin.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .padding(.horizontal, 22)
                    .padding(.vertical, 11)
                    .background(Color(.tertiarySystemFill), in: .capsule)
                    .scaleEffect(p == 1 || p == 3 ? 0.94 : 1)
                    .fixedSize()
                    .position(x: 180, y: 240)
            }
        }
    }
}

// MARK: - Meet iPhone Duo

/// The two screens: the inside, which faces whoever holds it, and the cover, which faces the
/// player across.
private struct TourScreensScene: View {
    var body: some View {
        TutorialLoop(count: 2, settled: 9) { _ in .smooth(duration: 0.9).delay(1.3) } content: { p in
            HStack(alignment: .bottom, spacing: 40) {
                screen(DuoGlyph.open, "Inside", seat: .a, on: p != 1)
                screen(DuoGlyph.openOutside, "Cover", seat: .b, on: p != 0)
            }
            .position(x: 180, y: 140)
        }
    }

    private func screen(_ glyph: String, _ title: String, seat: Seat, on: Bool) -> some View {
        VStack(spacing: 14) {
            DuoArt(name: glyph, size: 104, tint: on ? Theme.seat(seat) : .secondary)
            Text(title)
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(on ? Theme.seat(seat) : .secondary)
                .fixedSize()
        }
    }
}

extension TutorialScene {
    /// Scenes drawn at the page's own size (the tour's big live glyph) instead of on the fixed stage.
    var fillsPage: Bool { self == .tourHinge }
}

/// A `fillsPage` scene, laid out for a room of `size`.
struct TutorialPageIllustration: View {
    var scene: TutorialScene
    var size: CGSize

    var body: some View {
        TourHingeLive(size: size)
            .frame(width: size.width, height: size.height)
            // Decorative: the step page says it in words, and the numeral is the page's hero.
            .dynamicTypeSize(...DynamicTypeSize.large)
    }
}

/// The hinge is the controller: Apple's iPhone Duo glyph for the posture you're holding, big,
/// with the live angle.
private struct TourHingeLive: View {
    var size: CGSize

    @Environment(HingeModel.self) private var hinge
    @Environment(\.crease) private var crease

    var body: some View {
        // Side by side when the room is much wider than tall (the upright phone's short pages).
        let wide = size.width > size.height * 1.3
        let glyph = min(200, wide ? size.height * 0.62 : min(size.height * 0.48, size.width * 0.5))
        let layout = wide ? AnyLayout(HStackLayout(spacing: 32)) : AnyLayout(VStackLayout(spacing: 18))
        layout {
            DuoPostureGlyph(posture: hinge.posture, upright: crease?.axis == .horizontal)
                .font(.system(size: glyph))
                .foregroundStyle(Theme.accent)
                .frame(width: glyph * 1.45, height: glyph * 1.15)
            VStack(spacing: 2) {
                Numeral(degrees: hinge.degrees.rounded(), size: min(96, glyph * 0.5))
                    .animation(.snappy, value: hinge.degrees.rounded())
                Text(hinge.posture.label)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.interpolate)
                    .animation(.smooth, value: hinge.posture)
            }
        }
        .animation(.smooth, value: wide)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live fold")
        .accessibilityValue("\(Int(hinge.degrees.rounded())) degrees, \(hinge.posture.label)")
    }
}

/// The four postures Foldy knows. The one you're holding lights up.
private struct TourPosturesScene: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(\.crease) private var crease

    var body: some View {
        let current = hinge.posture
        Grid(horizontalSpacing: 16, verticalSpacing: 16) {
            GridRow {
                tile(.closed, lit: current == .closed)
                tile(.tent, lit: current == .tent)
            }
            GridRow {
                tile(.book, lit: current == .book)
                tile(.flat, lit: current == .flat)
            }
        }
        .animation(.smooth, value: current)
    }

    private func tile(_ posture: Posture, lit: Bool) -> some View {
        VStack(spacing: 6) {
            DuoArt(name: DuoGlyph.posture(posture, upright: crease?.axis == .horizontal), size: 56,
                   tint: lit ? Theme.accent : .secondary)
                .frame(height: 70)
            Text(posture.label)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(lit ? Theme.accent : .primary)
        }
        .frame(width: 160, height: 122)
        .background(Theme.accent.opacity(lit ? 0.12 : 0), in: .rect(cornerRadius: 20))
    }
}
