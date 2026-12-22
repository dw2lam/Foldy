import AVFoundation
import SwiftUI

/// Foldy's sound effects: short, soft, synthesized in code (no audio files), in the spirit of the
/// system's own UI sounds. Played through an `.ambient` session, so the ring/silent switch mutes
/// them and they mix with whatever else is playing.
///
/// Off in the Simulator unless launched with `-FoldySFX 1` (the Simulator plays through the Mac's
/// speakers). Players turn them off with the `soundEffects` app-storage key (lobby settings).
@MainActor
final class SoundFX {
    static let shared = SoundFX()
    static let enabledKey = "soundEffects"

    enum Cue: CaseIterable {
        /// Light detent click (protractor every 5°, dial ticks).
        case tick
        /// Heavier detent (protractor every 15°).
        case detent
        /// A fold or guess is locked in.
        case lock
        /// A round (or a fold) starts.
        case start
        /// The reveal sweep lands.
        case reveal
        /// Within a degree.
        case bullseye
        /// Way off.
        case wide
        /// Close the phone and hand it over.
        case handOver
        /// The match is over.
        case fanfare
        /// The last seconds of a clock.
        case countdown
        /// The clock ran out.
        case timeUp
    }

    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var nextPlayer = 0
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private var buffers: [Cue: AVAudioPCMBuffer] = [:]
    /// Hot & Cold sonar pings, cold (index 0) to hot.
    private var pings: [AVAudioPCMBuffer] = []
    private var isSetUp = false

    var isEnabled: Bool {
        let defaults = UserDefaults.standard
        #if targetEnvironment(simulator)
        guard defaults.bool(forKey: "FoldySFX") else { return false }
        #endif
        if UserDefaults.standard.bool(forKey: "FoldySnapshots") { return false }
        return defaults.object(forKey: Self.enabledKey) as? Bool ?? true
    }

    func play(_ cue: Cue, volume: Float = 1) {
        guard isEnabled, prepare(), let buffer = buffers[cue] else { return }
        schedule(buffer, volume: volume)
    }

    /// A sonar ping whose pitch rises with `warmth` (0 cold … 1 on target).
    func ping(warmth: Double) {
        guard isEnabled, prepare(), !pings.isEmpty else { return }
        let i = Int((min(max(warmth, 0), 1) * Double(pings.count - 1)).rounded())
        schedule(pings[i], volume: 0.55 + Float(warmth) * 0.35)
    }

    // MARK: Engine

    private func prepare() -> Bool {
        if !isSetUp {
            isSetUp = true
            let session = AVAudioSession.sharedInstance()
            try? session.setCategory(.ambient, options: [.mixWithOthers])
            try? session.setActive(true)
            for _ in 0..<6 {
                let p = AVAudioPlayerNode()
                engine.attach(p)
                engine.connect(p, to: engine.mainMixerNode, format: format)
                players.append(p)
            }
            engine.mainMixerNode.outputVolume = 0.8
            renderAll()
        }
        if !engine.isRunning {
            do { try engine.start() } catch {
                Log.engine.error("sound engine failed to start: \(error.localizedDescription)")
                return false
            }
        }
        return true
    }

    private func schedule(_ buffer: AVAudioPCMBuffer, volume: Float) {
        let p = players[nextPlayer]
        nextPlayer = (nextPlayer + 1) % players.count
        p.stop()
        p.volume = volume
        p.scheduleBuffer(buffer, at: nil, options: [])
        p.play()
    }

    // MARK: Synthesis

    /// One struck note: a few sine partials, each with its own exponential decay.
    private struct Note {
        var at: Double
        var freq: Double
        var amp: Double = 0.5
        var decay: Double = 9
        /// Partials as (ratio, relative amp, extra decay multiplier). Default is a soft mallet.
        var partials: [(Double, Double, Double)] = [(1, 1, 1), (2.0, 0.18, 2.2), (3.01, 0.06, 3.5)]
    }

    private func renderAll() {
        let marimba: [(Double, Double, Double)] = [(1, 1, 1), (3.93, 0.22, 3.2), (9.2, 0.05, 6)]
        let bell: [(Double, Double, Double)] = [(1, 1, 1), (2.76, 0.32, 1.8), (5.4, 0.12, 3), (8.9, 0.04, 4.5)]
        let pure: [(Double, Double, Double)] = [(1, 1, 1)]

        buffers[.tick] = render(0.04, [Note(at: 0, freq: 2_350, amp: 0.16, decay: 160, partials: pure)])
        buffers[.detent] = render(0.07, [Note(at: 0, freq: 1_460, amp: 0.24, decay: 85, partials: [(1, 1, 1), (2.1, 0.3, 1.5)])])
        buffers[.lock] = render(0.32, [
            Note(at: 0, freq: 150, amp: 0.55, decay: 26, partials: pure),
            Note(at: 0, freq: 3_100, amp: 0.12, decay: 320, partials: pure),
            Note(at: 0.045, freq: 880, amp: 0.26, decay: 22, partials: marimba),
        ])
        buffers[.start] = render(0.6, [
            Note(at: 0, freq: 523.25, amp: 0.34, decay: 9, partials: marimba),
            Note(at: 0.09, freq: 783.99, amp: 0.36, decay: 8, partials: marimba),
        ])
        buffers[.reveal] = render(1.1, [
            Note(at: 0, freq: 392.0, amp: 0.26, decay: 5, partials: bell),
            Note(at: 0.08, freq: 523.25, amp: 0.26, decay: 5, partials: bell),
            Note(at: 0.16, freq: 659.25, amp: 0.3, decay: 4.5, partials: bell),
        ])
        buffers[.bullseye] = render(1.3, [
            Note(at: 0, freq: 783.99, amp: 0.24, decay: 6, partials: bell),
            Note(at: 0.07, freq: 987.77, amp: 0.24, decay: 6, partials: bell),
            Note(at: 0.14, freq: 1_174.66, amp: 0.26, decay: 5, partials: bell),
            Note(at: 0.21, freq: 1_567.98, amp: 0.3, decay: 3.6, partials: bell),
        ])
        buffers[.wide] = render(0.7, [
            Note(at: 0, freq: 329.63, amp: 0.3, decay: 8, partials: marimba),
            Note(at: 0.14, freq: 261.63, amp: 0.3, decay: 6, partials: marimba),
        ])
        buffers[.handOver] = render(0.6, [
            Note(at: 0, freq: 659.25, amp: 0.26, decay: 9, partials: marimba),
            Note(at: 0.1, freq: 493.88, amp: 0.26, decay: 8, partials: marimba),
        ])
        buffers[.fanfare] = render(1.8, [
            Note(at: 0, freq: 523.25, amp: 0.22, decay: 6, partials: bell),
            Note(at: 0.11, freq: 659.25, amp: 0.22, decay: 6, partials: bell),
            Note(at: 0.22, freq: 783.99, amp: 0.22, decay: 6, partials: bell),
            Note(at: 0.36, freq: 1_046.5, amp: 0.26, decay: 2.6, partials: bell),
            Note(at: 0.36, freq: 659.25, amp: 0.16, decay: 2.6, partials: bell),
            Note(at: 0.36, freq: 523.25, amp: 0.14, decay: 2.6, partials: bell),
        ])
        buffers[.countdown] = render(0.12, [Note(at: 0, freq: 1_318.5, amp: 0.2, decay: 45, partials: pure)])
        buffers[.timeUp] = render(0.6, [Note(at: 0, freq: 659.25, amp: 0.3, decay: 7, partials: bell),
                                        Note(at: 0, freq: 440, amp: 0.22, decay: 7, partials: bell)])

        // Twelve sonar pings from a low, dull 330 Hz to a bright 1.3 kHz.
        pings = (0..<12).compactMap { i in
            let t = Double(i) / 11
            let f = 330 * pow(4, t)
            return render(0.22, [Note(at: 0, freq: f, amp: 0.22, decay: 26 - 10 * t, partials: [(1, 1, 1), (2, 0.15 + 0.2 * t, 1.6)])])
        }
    }

    private func render(_ seconds: Double, _ notes: [Note]) -> AVAudioPCMBuffer? {
        let rate = format.sampleRate
        let frames = AVAudioFrameCount(seconds * rate)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              let out = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        let attack = 0.003
        for i in 0..<Int(frames) {
            let t = Double(i) / rate
            var s = 0.0
            for n in notes where t >= n.at {
                let lt = t - n.at
                let env = min(lt / attack, 1)
                for (ratio, amp, extra) in n.partials {
                    s += n.amp * amp * env * exp(-lt * n.decay * extra) * sin(2 * .pi * n.freq * ratio * lt)
                }
            }
            // Fade the tail so nothing clicks at the end of the buffer.
            let tail = min((seconds - t) / 0.02, 1)
            out[i] = Float(max(min(s * tail, 1), -1))
        }
        return buffer
    }
}

/// Plays the game's sound cues from the engine's state, so screens don't each have to.
struct GameSounds: ViewModifier {
    @Environment(MatchEngine.self) private var engine
    @Environment(HingeModel.self) private var hinge
    @State private var lastDetent: Int?

    func body(content: Content) -> some View {
        content
            .onChange(of: engine.phase) { old, new in cue(from: old, to: new) }
            .onChange(of: Int(hinge.degrees.rounded())) { _, deg in detent(deg) }
            .task(id: clockKey) { await runClock() }
    }

    private func cue(from old: Phase, to new: Phase) {
        let fx = SoundFX.shared
        switch (old, new) {
        case (_, .intro): fx.play(.start, volume: 0.8)
        case (.setting, .study), (.folding, .reading): fx.play(.lock)
        case (.reset, .folding): fx.play(.start)
        case (.folding, .reveal), (.reading, .reveal):
            fx.play(.lock)
            let cue = revealCue
            Task {
                try? await Task.sleep(for: .milliseconds(550))
                fx.play(cue)
            }
        case (.reveal, .swap): fx.play(.handOver, volume: 0.8)
        case (_, .recap): fx.play(.fanfare)
        default: break
        }
    }

    private var revealCue: SoundFX.Cue {
        guard let round = engine.current, let fold = round.folderError else { return .reveal }
        let errors = [fold, round.mode == .duel ? round.readerError : nil].compactMap { $0 }
        if round.mode != .hotCold, errors.contains(where: { Scoring.verdict(forError: $0) == .bullseye }) { return .bullseye }
        if round.timedOut { return .timeUp }
        if Scoring.verdict(forError: fold) == .wide { return .wide }
        return .reveal
    }

    /// Protractor detents: a click every 5°, a firmer one every 15°.
    private func detent(_ degrees: Int) {
        guard engine.phase == .protractor else { lastDetent = nil; return }
        let step = degrees / 5
        defer { lastDetent = step }
        guard let lastDetent, lastDetent != step else { return }
        SoundFX.shared.play(step * 5 % 15 == 0 ? .detent : .tick, volume: 0.7)
    }

    private var clockKey: String { "\(engine.phase)-\(engine.currentIndex)-\(engine.config.mode)" }

    /// Countdown ticks for the Coach and Hot & Cold clocks and the Copycat study window, plus
    /// Hot & Cold's sonar, which pings faster and higher as the fold warms up.
    private func runClock() async {
        var lastSecond: Int?
        var nextPing = Date.now
        while !Task.isCancelled {
            let remaining = engine.coachRemaining() ?? engine.hotColdRemaining() ?? engine.studyRemaining()
            guard let remaining else { return }
            let second = Int(remaining.rounded(.up))
            if second != lastSecond, let lastSecond, second < lastSecond {
                if second == 0 { SoundFX.shared.play(engine.phase == .study ? .countdown : .timeUp) } else if second <= 5 { SoundFX.shared.play(.countdown, volume: 0.6) }
            }
            lastSecond = second
            if let warmth = engine.warmth(currentDegrees: hinge.degrees), Date.now >= nextPing {
                SoundFX.shared.ping(warmth: warmth)
                nextPing = Date.now.addingTimeInterval(1.0 - 0.82 * warmth)
            }
            try? await Task.sleep(for: .milliseconds(40))
        }
    }
}
