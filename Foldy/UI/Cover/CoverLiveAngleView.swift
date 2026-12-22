import SwiftUI

/// Protractor mode, outside: the live fold angle for the person across the table.
struct CoverLiveAngleView: View {
    @Environment(HingeModel.self) private var hinge

    var body: some View {
        let degrees = hinge.degrees
        VStack(alignment: .leading, spacing: 0) {
            CoverHeader("Protractor", detail: "Live", systemImage: "dot.radiowaves.left.and.right", live: true)
                .coverEntrance(0)

            VStack(alignment: .leading, spacing: 0) {
                Eyebrow("Inside angle")
                Numeral(degrees: degrees, size: 112, precision: 1)
            }
            .coverMasthead()
            .padding(.top, 16)
            .coverEntrance(1)

            Spacer(minLength: 12)

            ProtractorArc(degrees: degrees)
                .frame(maxWidth: .infinity)
                .animation(.smooth(duration: 0.2), value: degrees)
                .coverEntrance(2)

            Spacer(minLength: 16)

            Panel {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Eyebrow("Outside")
                        Numeral(degrees: hinge.exteriorDegrees, size: 40, precision: 1, weight: .medium)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Outside angle")
                    .accessibilityValue("\(hinge.exteriorDegrees.formatted(.number.precision(.fractionLength(1)))) degrees")

                    Spacer(minLength: 12)

                    VStack(alignment: .trailing, spacing: 4) {
                        Eyebrow("Posture")
                        Label {
                            Text(hinge.posture.label)
                        } icon: {
                            // Apple's iPhone Duo in this posture, morphing as the hinge moves.
                            DuoPostureGlyph(posture: hinge.posture)
                        }
                        .font(.title.weight(.semibold))
                        .foregroundStyle(Theme.accent)
                        .padding(.top, 4)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .animation(.snappy, value: hinge.posture)
            .coverEntrance(3)
        }
    }
}
