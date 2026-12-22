import SwiftUI

// Shared building blocks for the inner-display screens. Everything is prefixed `Inner` (or is
// private) so it can never collide with the cover screen's helpers in the same module.

// MARK: - Page shape

/// The shape of one page. Upright, the crease is horizontal and each page is wide and short
/// (about 669×455). On its side the crease is vertical and each page is tall and narrow (455×669).
enum InnerPageShape: Equatable {
    case wide, tall

    init(_ crease: CreaseGeometry?) {
        self = crease?.axis == .horizontal ? .wide : .tall
    }

    var isWide: Bool { self == .wide }
}

enum InnerMetrics {
    /// Outer edges of a page.
    static let outer = Theme.pagePadding
    /// Toward the crease.
    static let toCrease: CGFloat = 24
    /// The close button's corner inset and size. It sits in the top-leading corner of the leading page.
    static let exitInset: CGFloat = 24
    static let exitSize: CGFloat = 48
    /// Clear space kept around the close button and the system status items.
    static let clearance: CGFloat = 12
    /// The close button's frame in the leading page's own coordinates.
    static var exitFrame: CGRect { CGRect(x: exitInset, y: exitInset, width: exitSize, height: exitSize) }
}

// MARK: - Page layout

/// One page of the spread: an optional small header in the top-leading corner, a hero that
/// fills the page, and an optional footer (usually the primary action) at the bottom.
///
/// The hero is offered the page's whole free area: below the header, above the footer (or the
/// `reservedBottom` band), at full content width, clear of the close button and the status
/// items. Flexible heroes (cards, instruments, `InnerRoom`) grow to fill it; a hero that stops
/// short is centered in it, on the page's own middle where it can be, so both pages balance.
/// When everything can't fit (large Dynamic Type), the page scrolls instead of clipping.
///
/// Inside the hero, `\.innerPageSize` is the page's free area and `\.innerScale` the type scale
/// for hero numerals and titles (see `innerFont`).
struct InnerPage<Header: View, Hero: View, Footer: View>: View {
    @Environment(\.crease) private var crease
    @Environment(\.rootSize) private var rootSize
    @Environment(\.pageSide) private var side
    @Environment(\.pageOcclusion) private var occlusion
    @Environment(\.innerShowsExit) private var showsExit

    private let heroMaxWidth: CGFloat?
    private let reservedBottom: CGFloat
    private let scrolls: Bool
    private let header: Header
    private let hero: Hero
    private let footer: Footer

    /// - Parameters:
    ///   - heroMaxWidth: caps the hero's width, for a readable measure of running text. Most heroes fill instead.
    ///   - reservedBottom: points at the foot of the page the hero must stay above (an instrument drawn across the crease).
    init(heroMaxWidth: CGFloat? = nil, reservedBottom: CGFloat = 0, scrolls: Bool = true,
         @ViewBuilder header: () -> Header, @ViewBuilder hero: () -> Hero, @ViewBuilder footer: () -> Footer) {
        self.heroMaxWidth = heroMaxWidth
        self.reservedBottom = reservedBottom
        self.scrolls = scrolls
        self.header = header()
        self.hero = hero()
        self.footer = footer()
    }

    var body: some View {
        let stack = InnerPageStack(insets: insets, obstacles: obstacles, heroMaxWidth: heroMaxWidth, reservedBottom: reservedBottom)
        Group {
            if scrolls {
                ViewThatFits(in: .vertical) {
                    stack { parts }
                    ScrollView(.vertical) {
                        stack { parts }
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            } else {
                stack { parts }
            }
        }
        .environment(\.innerPageSize, freeSize(stack))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The hero's free area, worked out from the page itself (with typical header and footer
    /// heights) so it never depends on the hero's own content.
    private func freeSize(_ stack: InnerPageStack) -> CGSize {
        guard let crease, rootSize.width > 0, rootSize.height > 0 else { return .zero }
        let pages = crease.pages(in: rootSize)
        let page = side == .leading ? pages.leading.size : pages.trailing.size
        return stack.estimatedRoom(page: page,
                                   header: Header.self == EmptyView.self ? nil : 44,
                                   footer: Footer.self == EmptyView.self ? nil : 56).size
    }

    @ViewBuilder
    private var parts: some View {
        if Header.self != EmptyView.self {
            header.layoutValue(key: InnerPagePartKey.self, value: .header)
        }
        if Hero.self != EmptyView.self {
            hero.layoutValue(key: InnerPagePartKey.self, value: .hero)
        }
        if Footer.self != EmptyView.self {
            footer.layoutValue(key: InnerPagePartKey.self, value: .footer)
        }
    }

    /// Things drawn over this page that content must stay clear of, in page coordinates.
    private var obstacles: [CGRect] {
        let c = InnerMetrics.clearance
        var rects: [CGRect] = []
        if showsExit, side == .leading { rects.append(InnerMetrics.exitFrame.insetBy(dx: -c, dy: -c)) }
        if let occlusion { rects.append(occlusion.insetBy(dx: -c, dy: -c)) }
        return rects
    }

    /// 32 pt on the outer edges, 24 pt toward the crease.
    private var insets: EdgeInsets {
        let o = InnerMetrics.outer, c = InnerMetrics.toCrease
        if crease?.axis == .horizontal {
            return side == .leading
                ? EdgeInsets(top: o, leading: o, bottom: c, trailing: o)
                : EdgeInsets(top: c, leading: o, bottom: o, trailing: o)
        }
        return side == .leading
            ? EdgeInsets(top: o, leading: o, bottom: o, trailing: c)
            : EdgeInsets(top: o, leading: c, bottom: o, trailing: o)
    }
}

extension InnerPage where Header == EmptyView {
    init(heroMaxWidth: CGFloat? = nil, reservedBottom: CGFloat = 0, scrolls: Bool = true,
         @ViewBuilder hero: () -> Hero, @ViewBuilder footer: () -> Footer) {
        self.init(heroMaxWidth: heroMaxWidth, reservedBottom: reservedBottom, scrolls: scrolls,
                  header: { EmptyView() }, hero: hero, footer: footer)
    }
}

extension InnerPage where Footer == EmptyView {
    init(heroMaxWidth: CGFloat? = nil, reservedBottom: CGFloat = 0, scrolls: Bool = true,
         @ViewBuilder header: () -> Header, @ViewBuilder hero: () -> Hero) {
        self.init(heroMaxWidth: heroMaxWidth, reservedBottom: reservedBottom, scrolls: scrolls,
                  header: header, hero: hero, footer: { EmptyView() })
    }
}

extension InnerPage where Header == EmptyView, Footer == EmptyView {
    init(heroMaxWidth: CGFloat? = nil, reservedBottom: CGFloat = 0, scrolls: Bool = true,
         @ViewBuilder hero: () -> Hero) {
        self.init(heroMaxWidth: heroMaxWidth, reservedBottom: reservedBottom, scrolls: scrolls,
                  header: { EmptyView() }, hero: hero, footer: { EmptyView() })
    }
}

nonisolated enum InnerPagePart: Sendable { case header, hero, footer }

nonisolated struct InnerPagePartKey: LayoutValueKey {
    static let defaultValue = InnerPagePart.hero
}

/// Places a page's header, hero and footer. See `InnerPage`.
nonisolated struct InnerPageStack: Layout {
    var insets: EdgeInsets
    var obstacles: [CGRect]
    var heroMaxWidth: CGFloat?
    var reservedBottom: CGFloat
    var gap: CGFloat = 20

    /// Where each part goes, and the proposal it was measured with (placing with the same
    /// proposal keeps text from rescaling over a rounding difference).
    private struct Plan {
        var header: (origin: CGPoint, proposal: ProposedViewSize)?
        var hero: (origin: CGPoint, proposal: ProposedViewSize)?
        var footer: (origin: CGPoint, proposal: ProposedViewSize)?
        var height: CGFloat
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 455
        if let height = proposal.height, height.isFinite {
            return CGSize(width: width, height: height)
        }
        return CGSize(width: width, height: plan(width: width, height: nil, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = plan(width: bounds.width, height: bounds.height, subviews: subviews)
        for subview in subviews {
            let spot = switch subview[InnerPagePartKey.self] {
            case .header: p.header
            case .hero: p.hero
            case .footer: p.footer
            }
            guard let spot else { continue }
            subview.place(at: CGPoint(x: bounds.minX + spot.origin.x, y: bounds.minY + spot.origin.y),
                          anchor: .topLeading, proposal: spot.proposal)
        }
    }

    private func plan(width: CGFloat, height: CGFloat?, subviews: Subviews) -> Plan {
        func first(_ part: InnerPagePart) -> LayoutSubview? { subviews.first { $0[InnerPagePartKey.self] == part } }
        let content = CGRect(x: insets.leading, y: insets.top,
                             width: max(0, width - insets.leading - insets.trailing),
                             height: height.map { max(0, $0 - insets.top - insets.bottom) } ?? .greatestFiniteMagnitude)
        var plan = Plan(height: 0)
        var cursor = content.minY

        // Header: top-leading, beside the close button and clear of the status items.
        if let header = first(.header) {
            var lead: CGFloat = 0, trail: CGFloat = 0
            for o in obstacles where o.minY < content.minY + 44 {
                if o.midX < width / 2 { lead = max(lead, o.maxX - content.minX) } else { trail = max(trail, content.maxX - o.minX) }
            }
            let w = max(0, content.width - lead - trail)
            let proposal = ProposedViewSize(width: w, height: nil)
            let size = header.sizeThatFits(proposal)
            plan.header = (CGPoint(x: content.minX + lead, y: content.minY), proposal)
            cursor = content.minY + size.height + gap
        }

        // Footer: pinned to the bottom when the page height is known.
        var footerSize: CGSize = .zero
        let footerProposal = ProposedViewSize(width: content.width, height: nil)
        let footer = first(.footer)
        var footerTop: CGFloat?
        if let footer {
            footerSize = footer.sizeThatFits(footerProposal)
            if height != nil {
                footerTop = content.maxY - footerSize.height
                plan.footer = (CGPoint(x: content.minX, y: content.maxY - footerSize.height), footerProposal)
            }
        }

        // Hero: offered the whole free rect, so flexible content fills it.
        if let hero = first(.hero) {
            if height != nil {
                let floor = content.maxY - reservedBottom
                let bottom = max(cursor, min(footerTop.map { $0 - gap } ?? content.maxY, floor))
                let room = heroRoom(content: content, top: cursor, bottom: bottom, hero: hero)
                let proposal = ProposedViewSize(room.size)
                let size = hero.sizeThatFits(proposal)
                let w = min(size.width, room.width)
                // Whole points, so pixel snapping never trims a text that exactly fits its width.
                let x = (room.midX - w / 2).rounded(.down)
                // A hero that stops short sits on the page's own middle (so both pages balance),
                // kept inside its free rect.
                let center = (content.minY + floor) / 2
                let top = max(min(center - size.height / 2, room.maxY - size.height), room.minY).rounded()
                plan.hero = (CGPoint(x: x, y: top), proposal)
            } else {
                // Measuring the natural height (and the scroll fallback): below anything it would
                // overlap at full width, or between it, narrowed, if that ends higher up.
                let maxWidth = min(content.width, heroMaxWidth ?? .greatestFiniteMagnitude)
                var proposal = ProposedViewSize(width: maxWidth, height: nil)
                var size = hero.sizeThatFits(proposal)
                let w = min(size.width, maxWidth)
                var x = (content.midX - w / 2).rounded(.down)
                var top = clearTop(CGRect(x: x, y: cursor, width: w, height: max(size.height, 1))).rounded()
                let inset = sideInset(CGRect(x: content.midX - maxWidth / 2, y: cursor, width: maxWidth, height: max(top - cursor, 1)))
                if top > cursor, inset > 0, maxWidth - 2 * inset >= maxWidth * Self.leastNarrowing {
                    let narrow = ProposedViewSize(width: maxWidth - 2 * inset, height: nil)
                    let s = hero.sizeThatFits(narrow)
                    let nw = min(s.width, maxWidth - 2 * inset)
                    let nx = (content.midX - nw / 2).rounded(.down)
                    let rect = CGRect(x: nx, y: cursor, width: nw, height: max(s.height, 1))
                    if !obstacles.contains(where: { $0.intersects(rect) }), cursor + s.height < top + size.height {
                        (proposal, size, x, top) = (narrow, s, nx, cursor)
                    }
                }
                plan.hero = (CGPoint(x: x, y: top), proposal)
                cursor = top + size.height + max(footer == nil ? 0 : gap, reservedBottom)
            }
        }

        if footer != nil, height == nil {
            plan.footer = (CGPoint(x: content.minX, y: cursor), footerProposal)
            cursor += footerSize.height
        }
        plan.height = (height ?? (cursor + insets.bottom))
        return plan
    }

    /// Moves a rect's top down past every obstacle it overlaps.
    private func clearTop(_ rect: CGRect) -> CGFloat {
        var r = rect
        var moved = true
        while moved {
            moved = false
            for o in obstacles where o.intersects(r) && o.maxY > r.minY {
                r.origin.y = o.maxY
                moved = true
            }
        }
        return r.minY
    }

    /// The hero's free rect between `top` and `bottom`, clear of the close button and the status
    /// items. It either starts below them at full width, or keeps its top and narrows evenly about
    /// the page's middle to pass between them, whichever gives the hero more usable room (on a
    /// wide, short page the second usually wins: height is what's scarce there).
    private func heroRoom(content: CGRect, top: CGFloat, bottom: CGFloat, hero: LayoutSubview?) -> CGRect {
        let maxWidth = min(content.width, heroMaxWidth ?? .greatestFiniteMagnitude)
        let full = CGRect(x: content.midX - maxWidth / 2, y: top, width: maxWidth, height: max(0, bottom - top))
        let probe = CGRect(x: full.minX, y: full.minY, width: full.width, height: max(full.height, 1))
        guard obstacles.contains(where: { $0.intersects(probe) }) else { return full }

        let belowTop = min(clearTop(probe), bottom)
        let below = CGRect(x: full.minX, y: belowTop, width: full.width, height: max(0, bottom - belowTop))

        let between = full.insetBy(dx: min(sideInset(probe), full.width / 2), dy: 0)
        guard between.width >= full.width * Self.leastNarrowing else { return below }

        func fits(_ r: CGRect) -> Bool {
            guard let hero else { return true }
            let s = hero.sizeThatFits(ProposedViewSize(r.size))
            return s.height <= r.height + 0.5
        }
        // Prefer the one the hero fits in; when both do, the one with more usable room for typical
        // hero content (which runs wider than it is tall).
        let fitsBetween = fits(between), fitsBelow = fits(below)
        if fitsBetween != fitsBelow { return fitsBetween ? between : below }
        if !fitsBelow { return between.height > below.height ? between : below }
        func score(_ r: CGRect) -> CGFloat { min(r.width / 1.6, r.height) }
        return score(between) > score(below) * 1.1 ? between : below
    }

    /// Narrowing to pass between the obstacles only pays when it keeps most of the width (on a
    /// wide page); on a tall page the hero always starts below them.
    private static let leastNarrowing: CGFloat = 0.75

    /// How far to narrow a rect evenly about its middle so it clears every obstacle it overlaps.
    private func sideInset(_ rect: CGRect) -> CGFloat {
        var inset: CGFloat = 0
        for o in obstacles where o.intersects(rect) {
            inset = max(inset, o.midX < rect.midX ? o.maxX - rect.minX : rect.maxX - o.minX)
        }
        return inset
    }

    /// The hero's free rect on a page of `page` size, given typical header and footer heights.
    func estimatedRoom(page: CGSize, header: CGFloat?, footer: CGFloat?) -> CGRect {
        let content = CGRect(x: insets.leading, y: insets.top,
                             width: max(0, page.width - insets.leading - insets.trailing),
                             height: max(0, page.height - insets.top - insets.bottom))
        let top = content.minY + (header.map { $0 + gap } ?? 0)
        let bottom = min(content.maxY - (footer.map { $0 + gap } ?? 0), content.maxY - reservedBottom)
        return heroRoom(content: content, top: top, bottom: max(top, bottom), hero: nil)
    }
}

// MARK: - Page metrics

extension EnvironmentValues {
    /// Inside an `InnerPage`: the hero's free area on this page (below the header, above the
    /// footer, clear of the close button and the status items), worked out from the page.
    @Entry var innerPageSize: CGSize = .zero
    /// The inner spread's type scale for hero numerals and titles: 1 is phone-sized; a tall page
    /// gets about 1.25, a wide one about 1.1. Shrinks back to 1 at the largest text sizes, where
    /// the text styles have already grown.
    @Entry var innerScale: CGFloat = 1
}

enum InnerType {
    /// The spread's scale, for a screen that reads it outside its own `innerSpread()` (where
    /// `\.innerScale` isn't set yet).
    static func scale(crease: CreaseGeometry?, rootSize: CGSize, typeSize: DynamicTypeSize) -> CGFloat {
        let page = crease.map { $0.pages(in: rootSize).leading.size } ?? .zero
        return scale(page: page, typeSize: min(typeSize, .xxxLarge))
    }

    /// The scale for a page of this size (both pages of a spread are the same size).
    static func scale(page: CGSize, typeSize: DynamicTypeSize) -> CGFloat {
        guard page.width > 0, page.height > 0 else { return 1 }
        let free = CGSize(width: page.width - 56, height: page.height - 56)
        let raw = min(max(min(free.width / 320, free.height / 360), 1), 1.8)
        let damp: CGFloat = switch typeSize {
        case ...DynamicTypeSize.large: 1
        case .xLarge: 0.6
        case .xxLarge: 0.3
        default: 0
        }
        return 1 + (raw - 1) * damp
    }

    /// A text style's point size at the default (Large) content size.
    static func baseSize(_ style: Font.TextStyle) -> CGFloat {
        switch style {
        case .largeTitle: 34
        case .title: 28
        case .title2: 22
        case .title3: 20
        case .headline, .body: 17
        case .callout: 16
        case .subheadline: 15
        case .footnote: 13
        case .caption: 12
        case .caption2: 11
        @unknown default: 17
        }
    }

    /// The biggest numeral font size whose line fits `room`: a line is about 1.2× the size tall,
    /// and `ems` wide (SF Pro Rounded digits run about 0.62 em).
    static func numeral(in room: CGSize, ems: CGFloat, max cap: CGFloat) -> CGFloat {
        max(1, min(cap, room.height / 1.2, room.width / max(ems, 0.1)))
    }

    /// Approximate width of a numeral string in ems.
    static func ems(_ text: String) -> CGFloat {
        text.reduce(0) { sum, c in
            sum + (c == "." || c == "," ? 0.3 : (c == "°" ? 0.32 : (c == " " ? 0.25 : 0.63)))
        }
    }
}

extension View {
    /// Type for text that leads a page (a hero title, a big call): a system text style scaled up to
    /// the page by `\.innerScale`. It still follows Dynamic Type.
    func innerFont(_ style: Font.TextStyle, weight: Font.Weight = .bold, design: Font.Design = .default) -> some View {
        modifier(InnerScaledFont(style: style, weight: weight, design: design))
    }
}

private struct InnerScaledFont: ViewModifier {
    @Environment(\.innerScale) private var scale
    @ScaledMetric private var size: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design

    init(style: Font.TextStyle, weight: Font.Weight, design: Font.Design) {
        _size = ScaledMetric(wrappedValue: InnerType.baseSize(style), relativeTo: style)
        self.weight = weight
        self.design = design
    }

    func body(content: Content) -> some View {
        content.font(.system(size: (size * scale).rounded(), weight: weight, design: design))
    }
}

/// Reads the page's free area (`\.innerPageSize`) for content built outside the page, such as a
/// screen's own helpers (a screen's own `@Environment` sits outside its pages).
struct InnerPageReader<Content: View>: View {
    @Environment(\.innerPageSize) private var size
    @ViewBuilder var content: (CGSize) -> Content

    var body: some View { content(size) }
}

/// Hands its content all the room it's offered (at least `minHeight`), so an instrument or a big
/// numeral grows with its page. Its ideal size is the minimum, so a page that runs out of room
/// at large text sizes still falls back to scrolling instead of clipping.
struct InnerRoom<Content: View>: View {
    var minWidth: CGFloat = 0
    var minHeight: CGFloat
    var maxHeight: CGFloat = .infinity
    var alignment: Alignment = .center
    @ViewBuilder var content: (CGSize) -> Content

    var body: some View {
        GeometryReader { proxy in
            content(proxy.size)
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: alignment)
        }
        .frame(minWidth: minWidth, idealWidth: minWidth, maxWidth: .infinity,
               minHeight: minHeight, idealHeight: minHeight, maxHeight: maxHeight)
    }
}

/// A page's focal number: as big as its room allows (up to `max`), with whatever sits right
/// above and below it (an eyebrow, a posture line) kept snug against it.
struct InnerFitNumeral<Above: View, Below: View>: View {
    var degrees: Double?
    var precision = 0
    var color: Color = .primary
    var weight: Font.Weight = .semibold
    /// The least height the number itself needs.
    var minHeight: CGFloat = 90
    var max: CGFloat = 200
    /// The widest text it will show, to size by ("188.8°").
    var sample = "188°"
    var alignment: HorizontalAlignment = .center
    var above: Above
    var below: Below

    /// The labels' own heights, which never depend on the number's size.
    @State private var labels: CGFloat = 0

    init(degrees: Double?, precision: Int = 0, color: Color = .primary, weight: Font.Weight = .semibold,
         minHeight: CGFloat = 90, max: CGFloat = 200, sample: String = "188°", alignment: HorizontalAlignment = .center,
         @ViewBuilder above: () -> Above, @ViewBuilder below: () -> Below) {
        self.degrees = degrees
        self.precision = precision
        self.color = color
        self.weight = weight
        self.minHeight = minHeight
        self.max = max
        self.sample = sample
        self.alignment = alignment
        self.above = above()
        self.below = below()
    }

    var body: some View {
        InnerRoom(minHeight: minHeight + labels, alignment: Alignment(horizontal: alignment, vertical: .center)) { room in
            let size = InnerType.numeral(in: CGSize(width: room.width, height: room.height - labels),
                                         ems: InnerType.ems(sample), max: max)
            VStack(alignment: alignment, spacing: 0) {
                above
                Numeral(degrees: degrees, size: size, precision: precision, color: color, weight: weight)
                below
            }
            .onGeometryChange(for: CGFloat.self) { proxy in
                // Everything but the number's own line.
                proxy.size.height - (size * 1.2)
            } action: { value in
                let rounded = Swift.max(0, value.rounded())
                if abs(rounded - labels) > 1 { labels = rounded }
            }
        }
    }
}

extension InnerFitNumeral where Above == EmptyView, Below == EmptyView {
    init(degrees: Double?, precision: Int = 0, color: Color = .primary, weight: Font.Weight = .semibold,
         minHeight: CGFloat = 90, max: CGFloat = 200, sample: String = "188°", alignment: HorizontalAlignment = .center) {
        self.init(degrees: degrees, precision: precision, color: color, weight: weight, minHeight: minHeight, max: max,
                  sample: sample, alignment: alignment, above: { EmptyView() }, below: { EmptyView() })
    }
}

// MARK: - Hero

/// A page's one hero, in the Simplicity pattern: one big piece of art (usually a glyph), one
/// title and at most one short line. Tall pages stack them, centered; wide pages put the art
/// beside the text. The art is handed the side of the square it may fill.
struct InnerHero<Art: View, Line: View>: View {
    @Environment(\.crease) private var crease
    private let title: Text?
    private let artMin: CGFloat
    private let artMax: CGFloat
    private let entrance: Int
    private let art: (CGFloat) -> Art
    private let line: Line

    init(_ title: Text?, artMin: CGFloat = 80, artMax: CGFloat = 200, entrance: Int = 2,
         @ViewBuilder art: @escaping (CGFloat) -> Art, @ViewBuilder line: () -> Line) {
        self.title = title
        self.artMin = artMin
        self.artMax = artMax
        self.entrance = entrance
        self.art = art
        self.line = line()
    }

    var body: some View {
        let wide = InnerPageShape(crease).isWide
        let artView = InnerRoom(minWidth: wide ? artMin : 0, minHeight: artMin, maxHeight: artMax) { room in
            art(min(room.width, room.height, artMax))
        }
        .innerEntrance(entrance)
        let text = VStack(alignment: wide ? .leading : .center, spacing: 10) {
            if let title {
                title
                    .innerFont(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
            }
            line
                .font(.title3)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(wide ? .leading : .center)
        .fixedSize(horizontal: false, vertical: true)
        .innerEntrance(entrance + 1)
        Group {
            if wide {
                HStack(spacing: 32) {
                    artView.frame(maxWidth: artMax)
                    text.frame(maxWidth: 360, alignment: .leading)
                }
            } else {
                VStack(spacing: 22) {
                    artView
                    text
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

extension InnerHero where Line == EmptyView {
    init(_ title: Text?, artMin: CGFloat = 80, artMax: CGFloat = 200, entrance: Int = 2,
         @ViewBuilder art: @escaping (CGFloat) -> Art) {
        self.init(title, artMin: artMin, artMax: artMax, entrance: entrance, art: art, line: { EmptyView() })
    }
}

// MARK: - Spread

extension View {
    /// Wraps a screen's `TwoPage`: springy re-layout with a short blur when the phone turns,
    /// the Dynamic Type cap, and the status items' region (see `InnerStatus`).
    func innerSpread() -> some View {
        modifier(InnerSpread())
    }

    /// Adds the glass close button in the top-leading corner (of the leading page) that ends the
    /// match after asking.
    func innerMatchExit() -> some View {
        modifier(InnerMatchExit())
    }

    /// Staggered entrance: the element blurs in and settles a beat after the one before it.
    /// `step` 0 arrives first; steps are 55 ms apart.
    func innerEntrance(_ step: Int) -> some View {
        modifier(InnerEntrance(step: step))
    }
}

private struct InnerSpread: ViewModifier {
    @Environment(\.crease) private var crease
    @Environment(\.statusOcclusion) private var status
    @Environment(\.rootSize) private var rootSize
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    func body(content: Content) -> some View {
        let resolved = InnerStatus.resolve(status, rootSize: rootSize)
        content
            .environment(\.statusOcclusion, resolved)
            .environment(\.innerScale, InnerType.scale(crease: crease, rootSize: rootSize, typeSize: typeSize))
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .animation(reduceMotion ? .smooth(duration: 0.3) : .spring(duration: 0.6, bounce: 0.18), value: crease?.axis)
            .keyframeAnimator(initialValue: 0.0, trigger: crease?.axis) { view, blur in
                view.blur(radius: blur)
            } keyframes: { _ in
                CubicKeyframe(reduceMotion || isSnapshot ? 0 : 7, duration: 0.12)
                SpringKeyframe(0, duration: 0.5, spring: .smooth)
            }
            #if DEBUG
            .overlay { InnerStatusStandIn(rect: InnerStatus.standIn(system: status, resolved: resolved)) }
            #endif
    }
}

/// The system status items' region for the inner pages.
///
/// The real device reports an 84×124 pt `.occlusion` region in the top-right corner. A resizable
/// simulator window reports stale regions left over from the launch size (the cover's status
/// column and the window's own controls) instead. When a capture asks for the stand-in
/// (`-FoldyFakeStatus 1`, or `-FoldyInnerFakeStatus 1` to leave the root's overlay off), the
/// inner pages use the measured device region so layouts can be checked against it.
enum InnerStatus {
    static func resolve(_ system: CGRect?, rootSize: CGSize) -> CGRect? {
        #if DEBUG
        if wantsStandIn, rootSize.width >= 560 {
            return CGRect(x: rootSize.width - 84, y: 0, width: 84, height: 124)
        }
        #endif
        return system
    }

    #if DEBUG
    static var wantsStandIn: Bool {
        UserDefaults.standard.bool(forKey: "FoldyFakeStatus") || UserDefaults.standard.bool(forKey: "FoldyInnerFakeStatus")
    }

    /// The rect to draw a stand-in at, when the root isn't already drawing that same rect.
    static func standIn(system: CGRect?, resolved: CGRect?) -> CGRect? {
        guard wantsStandIn, let resolved else { return nil }
        let rootDraws = UserDefaults.standard.bool(forKey: "FoldyFakeStatus")
        return rootDraws && system == resolved ? nil : resolved
    }
    #endif
}

#if DEBUG
/// The same stand-in the root draws, at the measured device region.
private struct InnerStatusStandIn: View {
    var rect: CGRect?
    var body: some View {
        GeometryReader { proxy in
            if let rect {
                let origin = proxy.frame(in: .root).origin
                VStack(spacing: 6) {
                    Text("9:41").font(.subheadline.weight(.semibold))
                    Image(systemName: "wifi")
                    Image(systemName: "battery.75percent")
                }
                .foregroundStyle(.secondary)
                .frame(width: rect.width, height: rect.height)
                .background(.red.opacity(0.18), in: .rect(cornerRadius: 12))
                .position(x: rect.midX - origin.x, y: rect.midY - origin.y)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
#endif

private struct InnerEntrance: ViewModifier {
    let step: Int
    @Environment(\.innerSnapshot) private var isSnapshot
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        let on = shown || isSnapshot
        let still = on || reduceMotion
        content
            .opacity(on ? 1 : 0)
            .blur(radius: still ? 0 : 10)
            .scaleEffect(still ? 1 : 0.96)
            .offset(y: still ? 0 : 14)
            .onAppear {
                guard !shown, !isSnapshot else { return }
                let delay = 0.08 + Double(step) * 0.055
                withAnimation((reduceMotion ? Animation.smooth(duration: 0.35) : .smooth(duration: 0.6, extraBounce: 0.06)).delay(delay)) {
                    shown = true
                }
            }
    }
}

extension EnvironmentValues {
    /// `isSnapshot` only exists in DEBUG builds; this reads it safely in every configuration.
    var innerSnapshot: Bool {
        #if DEBUG
        return isSnapshot
        #else
        return false
        #endif
    }

    /// Set while a match screen shows the close button.
    @Entry var innerShowsExit = false
}

// MARK: - Close button

private struct InnerMatchExit: ViewModifier {
    @Environment(MatchEngine.self) private var engine
    @State private var isAsking = false

    func body(content: Content) -> some View {
        content
            .environment(\.innerShowsExit, true)
            .overlay(alignment: .topLeading) {
                Button {
                    isAsking = true
                } label: {
                    Image(systemName: "xmark")
                        .font(.body.weight(.semibold))
                }
                .buttonStyle(.glass)
                .tint(.primary)
                .buttonBorderShape(.circle)
                .controlSize(.large)
                .accessibilityLabel("End match")
                // A single destructive confirm that grows out of the button, as in Mail and Files.
                .confirmationDialog("End match?", isPresented: $isAsking, titleVisibility: .hidden) {
                    Button("End match", systemImage: "xmark.circle", role: .destructive) { engine.backToLobby() }
                    Button("Keep playing", role: .cancel) {}
                }
                .frame(width: InnerMetrics.exitSize, height: InnerMetrics.exitSize)
                .padding(.top, InnerMetrics.exitInset)
                .padding(.leading, InnerMetrics.exitInset)
                .innerEntrance(0)
            }
    }
}

// MARK: - Text helpers

enum InnerFmt {
    /// "93.2°", or "90°" when the value is whole.
    static func degrees(_ value: Double, places: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...places))) + "°"
    }

    /// Always shows the decimals: "90.0°".
    static func fixed(_ value: Double, places: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(places))) + "°"
    }

    /// "+4.2°", "−3.0°", "0°".
    static func signed(_ value: Double, places: Int = 1) -> String {
        if abs(value) < 0.05 { return "0°" }
        return (value > 0 ? "+" : "−") + fixed(abs(value), places: places)
    }

    /// "6.4 s".
    static func seconds(_ value: TimeInterval) -> String {
        value.formatted(.number.precision(.fractionLength(1))) + " s"
    }

    static func roundLabel(_ engine: MatchEngine) -> String {
        "Round \(engine.roundNumber) of \(engine.config.roundCount)"
    }

    /// A player's name drawn in their seat color, for use inside other `Text`.
    static func name(_ seat: Seat, _ engine: MatchEngine) -> Text {
        Text(engine.config.name(seat)).foregroundStyle(Theme.seat(seat))
    }

    /// The most a player can score in one round.
    static let perfectRound = 100 + Scoring.bullseyeBonus
}

// MARK: - Page header

/// A quiet label over a bold title, the way Apple's apps head a screen. `InnerPage` keeps it
/// clear of the close button and the status items.
struct InnerHeader: View {
    var eyebrow: String?
    var title: Text?
    var font: Font

    init(_ title: String, eyebrow: String? = nil, font: Font = .title2.bold()) {
        self.init(title: Text(title), eyebrow: eyebrow, font: font)
    }

    init(title: Text?, eyebrow: String? = nil, font: Font = .title2.bold()) {
        self.eyebrow = eyebrow
        self.title = title
        self.font = font
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if let eyebrow {
                Eyebrow(eyebrow)
                    .lineLimit(1)
            }
            if let title {
                title
                    .font(font)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // Centers a lone eyebrow on the close button beside it.
        .padding(.top, title == nil ? 6 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Roles

enum InnerRole {
    case folds, reads, coaches, sets, copies, watches

    /// Apple's iPhone Duo glyph for where this player is in the round: holding the phone open,
    /// or across the table looking at its outside (the cover screen and the hinge).
    var glyph: String {
        switch self {
        case .folds, .sets: DuoGlyph.open
        case .reads, .coaches, .copies, .watches: DuoGlyph.openOutside
        }
    }

    /// Who does what in a round, in the order they play. `first` is the round's Folder
    /// (the Copier in Copycat).
    static func lineup(mode: GameMode, folder: Seat) -> [(seat: Seat, role: InnerRole)] {
        switch mode {
        case .duel: [(folder, .folds), (folder.other, .reads)]
        case .coach: [(folder, .folds), (folder.other, .coaches)]
        case .copycat: [(folder.other, .sets), (folder, .copies)]
        case .hotCold: [(folder, .folds), (folder.other, .watches)]
        }
    }
}

/// Apple's iPhone Duo artwork, as Apple ships it: sized and tinted only, hierarchical. Never
/// rotated, clipped or transformed (see `DuoGlyph`). Swapping `glyph` morphs with the
/// system's replace effect.
struct InnerDuo: View {
    var glyph: String
    var size: CGFloat
    var tint: Color = Theme.accent

    init(_ glyph: String, size: CGFloat, tint: Color = Theme.accent) {
        self.glyph = glyph
        self.size = size
        self.tint = tint
    }

    var body: some View {
        Image(systemName: glyph)
            .font(.system(size: size, weight: .regular))
            .symbolRenderingMode(.hierarchical)
            .foregroundStyle(tint)
            .contentTransition(.symbolEffect(.replace))
            .accessibilityHidden(true)
    }
}

// MARK: - Scores

/// Both players' totals with seat-tinted gauges, or the shared total in coach mode. Sized for the
/// inner pages: names in `.title3`, scores and bars scaled to the page.
struct InnerScoreboard: View {
    @Environment(MatchEngine.self) private var engine
    @Environment(\.innerScale) private var scale
    /// Mark the player in front (off on the final screen, where the headline says it).
    var showsLeader = true

    var body: some View {
        if engine.config.mode == .coach {
            team
        } else {
            VStack(spacing: 18 * scale) {
                row(.a)
                row(.b)
            }
        }
    }

    /// A system capacity gauge, drawn a little taller for the big screen.
    private func bar(_ value: Double, tint: Color) -> some View {
        Gauge(value: min(value, ceiling), in: 0...ceiling) {
            EmptyView()
        }
        .gaugeStyle(.accessoryLinearCapacity)
        .tint(tint)
        .labelsHidden()
        .scaleEffect(x: 1, y: 1.6, anchor: .center)
        .padding(.vertical, 3)
    }

    /// Gauges fill against a perfect score over the rounds played so far (only the scored seat
    /// earns in Copycat and Hot & Cold, so their ceiling is per turn).
    private var ceiling: Double {
        let rounds = max(engine.completedRounds.count, 1)
        switch engine.config.mode {
        case .copycat, .hotCold: return Double(max((rounds + 1) / 2, 1) * InnerFmt.perfectRound)
        default: return Double(rounds * InnerFmt.perfectRound)
        }
    }

    private func row(_ seat: Seat) -> some View {
        let name = engine.config.name(seat)
        let score = engine.score(for: seat)
        let leads = showsLeader && engine.leader == seat
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Theme.seat(seat))
                    .lineLimit(1)
                if leads {
                    Text("Leading")
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .transition(.blurReplace)
                }
                Spacer(minLength: 8)
                Text("\(score)")
                    .font(Theme.numeral(34 * scale))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(score)))
            }
            bar(Double(score), tint: Theme.seat(seat))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(name)
        .accessibilityValue("\(score) points\(leads ? ", in the lead" : "")")
    }

    private var team: some View {
        let rounds = engine.completedRounds.count
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text("\(engine.teamScore)")
                    .font(Theme.numeral(52 * scale))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(engine.teamScore)))
                Text(rounds == 0 ? "No rounds yet" : "points over \(rounds) round\(rounds == 1 ? "" : "s")")
                    .font(.title3)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
            bar(Double(engine.teamScore), tint: Theme.accent)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Team score")
        .accessibilityValue("\(engine.teamScore) points over \(rounds) rounds")
    }
}

// MARK: - Countdown ring

/// A system capacity gauge, scaled up, that empties as time runs out, with the seconds left in
/// the middle. Turns red near the end.
struct InnerCountdownRing: View {
    var total: TimeInterval
    var diameter: CGFloat
    var urgentBelow: TimeInterval = 5
    var unit = "seconds"
    var tint: Color = Theme.accent
    /// Seconds left at a given moment, or nil when the clock isn't running.
    var remaining: (Date) -> TimeInterval?

    /// The gauge's own (accessory) size, measured so it can be scaled to `diameter`.
    @State private var natural: CGFloat = 0
    /// The accessory gauge's usual size, used until it's measured (and in offscreen snapshots,
    /// which render before the measurement lands).
    private static let typicalNatural: CGFloat = 58

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let left = remaining(context.date) ?? total
            let seconds = Int(left.rounded(.up))
            let urgent = left <= urgentBelow
            ZStack {
                Gauge(value: left, in: 0...max(total, 0.1)) {
                    EmptyView()
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .tint(urgent ? .red : tint)
                .labelsHidden()
                .fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { natural = $0 }
                .scaleEffect(diameter / (natural > 0 ? natural : Self.typicalNatural))
                .frame(width: diameter, height: diameter)

                VStack(spacing: 0) {
                    Text("\(seconds)")
                        .font(Theme.numeral(diameter * 0.32))
                        .monospacedDigit()
                        .foregroundStyle(urgent ? .red : .primary)
                        .contentTransition(.numericText(countsDown: true))
                        .animation(.snappy, value: seconds)
                    Text(unit)
                        .font((diameter >= 260 ? Font.title3 : (diameter >= 170 ? .headline : .subheadline)).weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Time left")
            .accessibilityValue("\(seconds) seconds")
        }
    }
}

// MARK: - Drift level

/// A level for the hinge: a system gauge whose marker rides left when the fold closes and right
/// when it opens. Shows how far off, never the angle itself.
struct InnerDriftLevel: View {
    var drift: Double
    var tolerance: Double
    /// Drift that pins the marker to the end.
    var range: Double = 12
    var centerLabel = "On the lock"

    /// The on-the-lock band as a fraction of the gauge.
    private var band: ClosedRange<Double> {
        let half = tolerance / range / 2
        return (0.5 - half)...(0.5 + half)
    }

    var body: some View {
        VStack(spacing: 6) {
            Gauge(value: max(-range, min(range, drift)), in: -range...range) {
                EmptyView()
            }
            .gaugeStyle(.accessoryLinear)
            .labelsHidden()
            // Green across the tolerance band in the middle, orange beyond it.
            .tint(Gradient(stops: [
                .init(color: .orange, location: 0),
                .init(color: .orange, location: band.lowerBound - 0.06),
                .init(color: .green, location: band.lowerBound + 0.02),
                .init(color: .green, location: band.upperBound - 0.02),
                .init(color: .orange, location: band.upperBound + 0.06),
                .init(color: .orange, location: 1),
            ]))
            HStack {
                Text("Closed")
                Spacer(minLength: 8)
                Text(centerLabel)
                Spacer(minLength: 8)
                Text("Opened")
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.secondary)
        }
        .animation(.snappy, value: drift)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Hinge steadiness")
        .accessibilityValue(abs(drift) > tolerance ? (drift > 0 ? "Opened past the mark" : "Closed past the mark") : centerLabel)
    }
}

// MARK: - Protractor labels

/// Labels for marks on a `ProtractorArc`, drawn as views so they never clip at the instrument's
/// edge. Each label grows outward from its mark (rightward on the right side, upward at the top),
/// and labels that would overlap are nudged apart along the arc.
struct InnerArcLabels: View {
    struct Item: Identifiable {
        var text: String
        var degrees: Double
        var color: Color
        var id: String { "\(text)@\(degrees)" }
    }

    var items: [Item]
    /// Distance past the arc's radius.
    var offset: CGFloat = 24
    /// Subheadline labels for a big instrument, instead of captions.
    var large = false

    var body: some View {
        GeometryReader { proxy in
            let g = ArcGeometry(size: proxy.size)
            ForEach(Array(Self.layout(items, geometry: g, radius: g.radius + offset, large: large).enumerated()), id: \.offset) { _, placed in
                Text(placed.item.text)
                    .font((large ? Font.subheadline : .caption).weight(.semibold))
                    .foregroundStyle(placed.item.color)
                    .fixedSize()
                    .position(placed.center)
            }
        }
        // Decorative and laid out from estimated sizes, so the type size is capped.
        .dynamicTypeSize(...DynamicTypeSize.large)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// Estimated box for caption (or subheadline) semibold text.
    private static func size(_ text: String, large: Bool) -> CGSize {
        large ? CGSize(width: CGFloat(text.count) * 8.8 + 4, height: 20)
            : CGSize(width: CGFloat(text.count) * 7.2 + 4, height: 16)
    }

    private static func box(_ item: Item, angle: Double, geometry g: ArcGeometry, radius: CGFloat, large: Bool) -> CGRect {
        let anchor = g.point(fold: angle, radius: radius)
        let phi = (180 - angle) * .pi / 180
        let s = size(item.text, large: large)
        let center = CGPoint(x: anchor.x + cos(phi) * s.width / 2, y: anchor.y - sin(phi) * s.height / 2)
        return CGRect(x: center.x - s.width / 2, y: center.y - s.height / 2, width: s.width, height: s.height)
    }

    private static func layout(_ items: [Item], geometry g: ArcGeometry, radius: CGFloat, large: Bool) -> [(item: Item, center: CGPoint)] {
        let sorted = items.sorted { $0.degrees < $1.degrees }
        var angles = sorted.map(\.degrees)
        if sorted.count > 1 {
            for _ in 0..<80 {
                var moved = false
                for i in 1..<sorted.count {
                    let a = box(sorted[i - 1], angle: angles[i - 1], geometry: g, radius: radius, large: large).insetBy(dx: -4, dy: -3)
                    let b = box(sorted[i], angle: angles[i], geometry: g, radius: radius, large: large)
                    if a.intersects(b) {
                        angles[i - 1] -= 0.75
                        angles[i] += 0.75
                        moved = true
                    }
                }
                if !moved { break }
            }
        }
        return sorted.indices.map { i in
            let a = min(max(angles[i], -8), 188)
            let r = box(sorted[i], angle: a, geometry: g, radius: radius, large: large)
            return (sorted[i], CGPoint(x: r.midX, y: r.midY))
        }
    }
}

/// Where a protractor drawn across the crease goes, and how much of each page's foot it takes.
///
/// On its side (tall pages) the arc spans both pages, low down, as big as the readings above it
/// allow. Upright (wide pages) it rises from the crease and fills the top page, as wide as the
/// page allows; the readings move to the bottom page.
struct InnerArcLayout {
    var shape: InnerPageShape
    /// Tall pages: where the vertex sits, as a fraction of the screen height.
    var baseline: CGFloat
    /// Tall pages: the arc's radius.
    var radius: CGFloat

    /// Upright, the arc's radius is the widest the top page allows (a 32 pt margin each side).
    private static let wideRadius: CGFloat = 288

    /// The instrument's frame width for `ArcGeometry` (its radius is `width / 2.05 − 52`).
    var width: CGFloat { ((shape.isWide ? Self.wideRadius : radius) + 52) * 2.05 }

    /// Points at a page's foot (from the bottom margin) that the arc, its ticks and its labels take.
    func reserve(_ side: PageSide, screenHeight: CGFloat) -> CGFloat {
        guard !shape.isWide else { return 0 }
        // Bottom margin to the vertex, then the radius and room for the labels outside it.
        let vertex = screenHeight * baseline
        let fromBottom = (screenHeight - Theme.pagePadding) - vertex
        return fromBottom + radius + 40
    }
}
