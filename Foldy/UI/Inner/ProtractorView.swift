import SwiftUI

/// Free measuring. A big protractor sits on the crease, so the drawing's hinge is the phone's
/// hinge. Readings can be pinned (up to four).
struct ProtractorView: View {
    @Environment(HingeModel.self) private var hinge
    @Environment(MatchEngine.self) private var engine
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.crease) private var crease
    @Environment(\.rootSize) private var rootSize
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var pins: [Double] = []
    @State private var showsHelp = false

    private static let maxPins = 4

    private var shape: InnerPageShape { InnerPageShape(crease) }
    private var scale: CGFloat { InnerType.scale(crease: crease, rootSize: rootSize, typeSize: typeSize) }
    /// On its side the arc spans both pages, low down; upright it rises from the crease and fills the top page.
    private var arc: InnerArcLayout { InnerArcLayout(shape: shape, baseline: 0.85, radius: 270) }

    var body: some View {
        ZStack {
            ZStack {
                ProtractorArc(degrees: hinge.degrees, marks: pinMarks)
                    .animation(.snappy, value: hinge.degrees)
                InnerArcLabels(items: pinLabels, large: true)
            }
            .anchoredOnCrease(width: arc.width, baseline: arc.baseline)
            .allowsHitTesting(false)
            .innerEntrance(2)

            TwoPage {
                firstPage
            } trailing: {
                secondPage
            }
            .innerSpread()
        }
        .sensoryFeedback(.selection, trigger: Int(hinge.degrees / 5))
        .sensoryFeedback(.impact(weight: .heavy), trigger: landmark)
        .sensoryFeedback(.impact(weight: .medium), trigger: pins.count)
        .tutorial(isPresented: $showsHelp, topic: .protractor)
        #if DEBUG
        .onAppear {
            // `-FoldyDemoPins 1` seeds two pins so the pinned state can be checked live.
            if UserDefaults.standard.bool(forKey: "FoldyDemoPins"), pins.isEmpty { pins = [45, 132.5] }
        }
        #endif
    }

    // MARK: Pages

    /// Tall: the inside angle over the arc, posture at the foot. Wide: just Done, over the arc.
    private var firstPage: some View {
        InnerPage(reservedBottom: arc.reserve(.leading, screenHeight: rootSize.height), scrolls: false) {
            HStack(spacing: 12) {
                doneButton
                Button("How to use", systemImage: "questionmark") { showsHelp = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .font(.body.weight(.semibold))
                Spacer(minLength: 0)
            }
            .innerEntrance(0)
        } hero: {
            if !shape.isWide {
                insideReading(alignment: .center)
                    .innerEntrance(1)
            }
        } footer: {
            if !shape.isWide {
                // On its side, the posture sits below the inside angle, left of the arc.
                posture
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .innerEntrance(3)
            }
        }
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: 0.45) { pin() }
    }

    /// Tall: the outside angle and the pins over the arc. Wide: every reading, then the pins.
    private var secondPage: some View {
        InnerPage(reservedBottom: arc.reserve(.trailing, screenHeight: rootSize.height), scrolls: false) {
            if shape.isWide {
                VStack(spacing: 24 * scale) {
                    HStack(alignment: .center, spacing: 40) {
                        insideReading(alignment: .leading)
                            .innerEntrance(1)
                        VStack(alignment: .leading, spacing: 16) {
                            outsideReading
                            posture
                        }
                        .fixedSize()
                        .innerEntrance(2)
                    }
                    pinBoard
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .innerEntrance(3)
                }
            } else {
                HStack(alignment: .top, spacing: 28) {
                    outsideReading
                        .fixedSize()
                        .innerEntrance(2)
                    pinBoard
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .innerEntrance(3)
                }
            }
        } footer: {
            pinActions
                .innerEntrance(4)
        }
        .contentShape(.rect)
        .onLongPressGesture(minimumDuration: 0.45) { pin() }
    }

    private func insideReading(alignment: HorizontalAlignment) -> some View {
        InnerFitNumeral(degrees: hinge.degrees, precision: 1, minHeight: 96, max: 150, sample: "188.8°", alignment: alignment) {
            Eyebrow("Inside angle")
        } below: {
            EmptyView()
        }
        .animation(.snappy, value: (hinge.degrees * 10).rounded())
        .accessibilityElement(children: .combine)
    }

    private var outsideReading: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow("Outside angle")
            Numeral(degrees: hinge.exteriorDegrees, size: 48 * scale, precision: 1, color: .secondary)
                .animation(.snappy, value: (hinge.exteriorDegrees * 10).rounded())
        }
        .accessibilityElement(children: .combine)
    }

    /// The posture by name, beside the real phone in that posture (Apple's iPhone Duo glyph,
    /// which morphs as the hinge moves).
    private var posture: some View {
        HStack(alignment: .center, spacing: 12) {
            InnerLivePhone(posture: hinge.posture, upright: shape.isWide, size: 40 * scale)
            Text(hinge.posture.label)
                .innerFont(.title2, weight: .semibold)
                .contentTransition(.interpolate)
                .animation(.smooth, value: hinge.posture)
        }
        .accessibilityElement(children: .combine)
    }

    private var doneButton: some View {
        Button("Done") { engine.backToLobby() }
            .buttonStyle(.glass)
            .controlSize(.large)
            .font(.body.weight(.semibold))
    }

    /// The pinned readings as chips (tap one to remove it). Nothing at all until there's a pin.
    private var pinBoard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !shownPins.isEmpty {
                GlassEffectContainer(spacing: 8) {
                    // One row when they fit, else two.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            ForEach(shownPins.indices, id: \.self) { pinChip($0) }
                        }
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                ForEach(shownPins.indices.prefix(2), id: \.self) { pinChip($0) }
                            }
                            HStack(spacing: 8) {
                                ForEach(shownPins.indices.dropFirst(2), id: \.self) { pinChip($0) }
                            }
                        }
                    }
                }
            }
        }
        .animation(.snappy, value: shownPins.count)
    }

    private func pinChip(_ i: Int) -> some View {
        let value = shownPins[i]
        return Button {
            withAnimation(.snappy) { if pins.indices.contains(i) { _ = pins.remove(at: i) } }
        } label: {
            HStack(spacing: 6) {
                Text("\(i + 1)")
                    .foregroundStyle(.secondary)
                Text(InnerFmt.fixed(value))
                    .monospacedDigit()
            }
            .font(.body.weight(.semibold))
            .lineLimit(1)
            .fixedSize()
        }
        .buttonStyle(.glass)
        .tint(.primary)
        .transition(.blurReplace.combined(with: .scale(0.8)))
        .accessibilityLabel("Pin \(i + 1), \(InnerFmt.fixed(value))")
        .accessibilityHint("Removes this pin")
    }

    private var pinActions: some View {
        GlassEffectContainer(spacing: 12) {
            HStack(spacing: 12) {
                Spacer(minLength: 0)
                if !shownPins.isEmpty {
                    Button("Clear") { withAnimation(.snappy) { pins.removeAll() } }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                        .transition(.blurReplace)
                }
                Button(action: pin) {
                    Label("Pin", systemImage: "pin.fill")
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .symbolEffect(.bounce, value: pins.count)
                .accessibilityLabel("Pin this reading")
            }
        }
        .animation(.snappy, value: shownPins.isEmpty)
    }

    // MARK: Logic

    /// Heavier detents: below 90, 90 up to flat, flat.
    private var landmark: Int {
        hinge.degrees < 90 ? 0 : (hinge.degrees < 179.5 ? 1 : 2)
    }

    /// Snapshots show two sample pins so the pinned state can be checked offscreen.
    private var shownPins: [Double] {
        if isSnapshot && pins.isEmpty { return [45, 132.5] }
        return pins
    }

    private var pinMarks: [ArcMark] {
        shownPins.map { ArcMark(degrees: $0, color: .primary, label: nil, style: .tick) }
    }

    private var pinLabels: [InnerArcLabels.Item] {
        shownPins.enumerated().map { InnerArcLabels.Item(text: "\($0.offset + 1)", degrees: $0.element, color: .primary) }
    }

    private func pin() {
        let reading = (hinge.lockReading() * 10).rounded() / 10
        withAnimation(.snappy) {
            if pins.count >= Self.maxPins { pins.removeFirst() }
            pins.append(reading)
        }
    }
}
