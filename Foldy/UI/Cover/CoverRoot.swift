import SwiftUI

/// Everything on the cover (outside) screen: 466×678 pt portrait. Always dark and pure black,
/// like StandBy, because it is read from across a table.
///
/// `.accessory` faces the Reader across the table while the phone is open. `.closedPhone` is the
/// whole app while the phone is shut.
struct CoverRoot: View {
    var surface: CoverSurface

    @Environment(MatchEngine.self) private var engine
    @Environment(HingeModel.self) private var hinge
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let status = CoverStatusArea.resolve(proxy)
            content
                .id(screenKey)
                // The old screen blurs away; the new one's elements arrive in their own stagger.
                .transition(reduceMotion ? AnyTransition.opacity : .asymmetric(insertion: .opacity, removal: AnyTransition(.blurReplace)))
                .padding(.horizontal, CoverMetrics.margin)
                .padding(.top, CoverMetrics.top)
                .padding(.bottom, CoverMetrics.bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .environment(\.coverStatusArea, status)
                .onChange(of: status, initial: true) { _, s in
                    guard s.source != "fallback" else { return }
                    Log.accessory.info("cover \(String(describing: surface), privacy: .public) status clearance \(s.trailing, format: .fixed(precision: 0))pt to y \(s.bottom, format: .fixed(precision: 0)) from \(s.source, privacy: .public) in \(NSCoder.string(for: proxy.size), privacy: .public)")
                }
        }
        .background {
            ZStack {
                Color.black
                backdrop
                    .id(screenKey)
                    .transition(.opacity)
            }
            .ignoresSafeArea()
        }
        #if DEBUG
        .overlay(alignment: .topTrailing) {
            // `-FoldyFakeStatus 1`: where the clock and status items sit on the real cover.
            if UserDefaults.standard.bool(forKey: "FoldyFakeStatus") {
                RoundedRectangle(cornerRadius: 12)
                    .fill(.red.opacity(0.22))
                    .frame(width: CoverMetrics.fallbackStatusSize.width, height: CoverMetrics.fallbackStatusSize.height)
                    .allowsHitTesting(false)
                    .ignoresSafeArea()
            }
        }
        #endif
        .tint(Theme.accent)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .environment(\.colorScheme, .dark)
        .animation(.smooth(duration: 0.45), value: screenKey)
    }

    /// A new identity per phase and round, so each screen starts fresh (the dial back at 90°).
    private var screenKey: String { "\(engine.phase.rawValue)-\(engine.currentIndex)" }

    /// Full-bleed ambient light behind a screen. Only Hot & Cold has one: the warmth glow.
    @ViewBuilder
    private var backdrop: some View {
        if surface == .accessory, engine.config.mode == .hotCold {
            switch engine.phase {
            case .folding: CoverLiveWarmthGlow()
            case .reveal: CoverRevealWarmthGlow()
            default: EmptyView()
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch surface {
        case .accessory: accessory
        case .closedPhone: closed
        }
    }

    /// Phone open: the Reader (or coach) is looking at this across the table.
    @ViewBuilder
    private var accessory: some View {
        switch engine.phase {
        case .lobby:
            CoverLobbyView(surface: .accessory)
        case .protractor:
            CoverLiveAngleView()
        case .intro:
            CoverIntroView()
        case .setting:
            CoverCopySettingView()
        case .study:
            CoverCopyStudyView()
        case .reset:
            CoverCopyResetView()
        case .folding:
            switch engine.config.mode {
            case .duel: CoverFoldingView()
            case .coach: CoverCoachView()
            case .copycat: CoverCopyWatchView()
            case .hotCold: CoverHotColdView()
            }
        case .reading:
            if engine.config.readerOnCover { CoverReaderDialView() } else { CoverInsideReadingView() }
        case .reveal:
            CoverRevealView()
        case .swap:
            CoverScoreboardView(isFinal: false, surface: .accessory)
        case .recap:
            CoverScoreboardView(isFinal: true, surface: .accessory)
        }
    }

    /// Phone shut: the whole app lives here.
    @ViewBuilder
    private var closed: some View {
        if !hinge.isAvailable && !hinge.isSimulated {
            CoverLobbyView(surface: .closedPhone)
        } else {
            switch engine.phase {
            case .lobby:
                CoverLobbyView(surface: .closedPhone)
            case .swap:
                CoverScoreboardView(isFinal: false, surface: .closedPhone)
            case .recap:
                CoverScoreboardView(isFinal: true, surface: .closedPhone)
            case .protractor:
                CoverClosedView(title: "Open the phone to measure")
            case .intro, .setting, .study, .reset, .folding, .reading, .reveal:
                CoverClosedView(title: "Open the phone to keep playing")
            }
        }
    }
}

// MARK: - Metrics and the status-item corner

enum CoverMetrics {
    /// Side margins on the cover.
    static let margin: CGFloat = 20
    static let top: CGFloat = 28
    static let bottom: CGFloat = 20
    /// Measured on the iPhone Duo cover: the clock and Wi-Fi ring occupy roughly the top-right
    /// 84×174 pt. Used when the system reports no occlusion region (resizable windows, snapshots).
    static let fallbackStatusSize = CGSize(width: 84, height: 174)
}

/// Where the system status items sit, so text near the top of the cover stays clear of them.
/// Read from the `.occlusion` reserved regions.
struct CoverStatusArea: Equatable {
    /// How far content in the status band must stay from the content area's trailing edge.
    var trailing: CGFloat
    /// The bottom of the status band, in CoverRoot coordinates.
    var bottom: CGFloat
    var source: String

    /// The band's height measured from the top of the content area.
    var bandHeight: CGFloat { max(0, bottom - CoverMetrics.top) }

    static func clearance(forMinX minX: CGFloat, width: CGFloat) -> CGFloat {
        max(0, (width - CoverMetrics.margin) - minX) + 10
    }

    static let fallback = CoverStatusArea(
        trailing: clearance(forMinX: 466 - CoverMetrics.fallbackStatusSize.width, width: 466),
        bottom: CoverMetrics.fallbackStatusSize.height,
        source: "fallback"
    )

    static func resolve(_ proxy: GeometryProxy) -> CoverStatusArea {
        let size = proxy.size
        let regions = proxy.reservedRegions(kind: .occlusion)
            .map(\.frame)
            // Only regions in the top half on the trailing side affect the masthead.
            .filter { !$0.isEmpty && $0.minY < size.height / 2 && $0.maxX > size.width / 2 }
        guard let union = regions.dropFirst().reduce(regions.first, { $0?.union($1) }) else {
            return .fallback
        }
        return CoverStatusArea(
            trailing: clearance(forMinX: union.minX, width: size.width),
            bottom: union.maxY + 8,
            source: "occlusion \(NSCoder.string(for: union))"
        )
    }
}

extension EnvironmentValues {
    @Entry var coverStatusArea: CoverStatusArea = .fallback
}

/// Keeps a block clear of the status items in the top-right corner.
private struct CoverMasthead: ViewModifier {
    @Environment(\.coverStatusArea) private var status
    func body(content: Content) -> some View {
        content
            .padding(.trailing, status.trailing)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Makes a top block at least as tall as the status band, so full-width content after it
/// starts below the status items.
private struct CoverClearsStatusBand: ViewModifier {
    @Environment(\.coverStatusArea) private var status
    func body(content: Content) -> some View {
        content.frame(minHeight: status.bandHeight, alignment: .topLeading)
    }
}

extension View {
    /// For content in the top band of the cover, beside the system status items.
    func coverMasthead() -> some View { modifier(CoverMasthead()) }
    /// For the block at the top of a screen whose next sibling spans the full width.
    func coverClearsStatusBand() -> some View { modifier(CoverClearsStatusBand()) }
}

// MARK: - Shared pieces

/// The quiet top line on every screen: "Round 3 of 5 · Fold & Read". Left-aligned so the
/// system status items keep the top right.
struct CoverHeader: View {
    var title: String
    var detail: String?
    var systemImage: String
    /// Animates the symbol, for screens that track the hinge live.
    var live = false

    @Environment(\.isSnapshot) private var isSnapshot

    init(_ title: String, detail: String? = nil, systemImage: String, live: Bool = false) {
        self.title = title
        self.detail = detail
        self.systemImage = systemImage
        self.live = live
    }

    var body: some View {
        Label {
            if let detail {
                Text("\(title) \(Text("· \(detail)").foregroundStyle(.secondary))")
            } else {
                Text(title)
            }
        } icon: {
            Image(systemName: systemImage)
                .foregroundStyle(Theme.accent)
                .symbolEffect(.variableColor.iterative.reversing, options: .repeat(.continuous), isActive: live && !isSnapshot)
        }
        .font(.headline)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .coverMasthead()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The one short line that tells whoever is looking at the cover what to do right now:
/// "Watch the fold", "Talk Mia in". For screens whose hero is a number or an instrument.
struct CoverInstruction: View {
    var text: Text
    var systemImage: String
    var color: Color

    init(_ text: Text, systemImage: String, color: Color = Theme.accent) {
        self.text = text
        self.systemImage = systemImage
        self.color = color
    }

    var body: some View {
        Label {
            text
        } icon: {
            Image(systemName: systemImage)
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(color)
        }
        .font(.title2.bold())
        .lineLimit(2)
        .minimumScaleFactor(0.75)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// The cover's layout for waiting and hand-off states, read from across a table: the quiet
/// header, one big hero centered in the free space, then one title and at most one short line.
struct CoverStage<Hero: View>: View {
    var header: CoverHeader?
    var title: Text
    var line: Text?
    var hero: Hero

    init(header: CoverHeader?, title: Text, line: Text? = nil, @ViewBuilder hero: () -> Hero) {
        self.header = header
        self.title = title
        self.line = line
        self.hero = hero()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let header {
                header.coverEntrance(0)
            }

            Spacer(minLength: 16)

            hero
                .frame(maxWidth: .infinity)
                .coverEntrance(1)

            Spacer(minLength: 24)

            VStack(alignment: .leading, spacing: 8) {
                title
                    .font(.largeTitle.bold())
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                if let line {
                    line
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .coverEntrance(2)
        }
    }
}

/// Apple's iPhone Duo artwork as a cover hero: sized and tinted only, breathing while it waits.
struct CoverGlyph: View {
    var name: String
    var color: Color = Theme.accent
    var size: CGFloat = 150
    var breathes = true

    @Environment(\.isSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Image(systemName: name)
            .font(.system(size: size, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(color)
            .contentTransition(.symbolEffect(.replace))
            .symbolEffect(.breathe, isActive: breathes && !isSnapshot && !reduceMotion)
            .accessibilityHidden(true)
    }
}

extension MatchEngine {
    /// "Round 3 of 5"
    var coverRoundLabel: String { "Round \(roundNumber) of \(config.roundCount)" }
}
