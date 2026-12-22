import SwiftUI

/// Where the fold runs across the inner display, in the root `"root"` coordinate space.
///
/// Comes from `GeometryProxy.reservedRegions(kind: .division)`. On screens without a system
/// division region but with an inner-display shape, a centered fallback stands in so the layout
/// still splits into two pages.
struct CreaseGeometry: Equatable, Sendable {
    enum Axis: Sendable {
        /// The crease runs top to bottom; pages are left and right (book held normally).
        case vertical
        /// The crease runs left to right; pages are top and bottom (phone turned on its side).
        case horizontal
    }

    /// The reserved region including its margins.
    var frame: CGRect
    var axis: Axis
    /// False when this is the centered fallback rather than a system region.
    var isFromSystem: Bool

    /// The crease line's position along the split axis (midX for vertical, midY for horizontal).
    var line: CGFloat { axis == .vertical ? frame.midX : frame.midY }

    /// The two pages either side of the crease, in root coordinates. Leading is left (or top).
    func pages(in size: CGSize) -> (leading: CGRect, trailing: CGRect) {
        switch axis {
        case .vertical:
            (CGRect(x: 0, y: 0, width: max(frame.minX, 0), height: size.height),
             CGRect(x: frame.maxX, y: 0, width: max(size.width - frame.maxX, 0), height: size.height))
        case .horizontal:
            (CGRect(x: 0, y: 0, width: size.width, height: max(frame.minY, 0)),
             CGRect(x: 0, y: frame.maxY, width: size.width, height: max(size.height - frame.maxY, 0)))
        }
    }

    /// A good vertex for a protractor drawn across the fold: on the crease line, low on the screen
    /// for a vertical crease, centered for a horizontal one.
    func vertex(in size: CGSize, baseline: CGFloat = 0.78) -> CGPoint {
        switch axis {
        case .vertical: CGPoint(x: line, y: size.height * baseline)
        case .horizontal: CGPoint(x: size.width / 2, y: line)
        }
    }

    /// Reads the system division region, falling back to a centered crease on inner-display-shaped screens.
    static func resolve(_ proxy: GeometryProxy) -> CreaseGeometry? {
        let size = proxy.size
        let regions = proxy.reservedRegions(kind: .division, options: .includeInactive)
        if let region = regions.first(where: \.isActive) ?? regions.first, !region.frame.isEmpty {
            let f = region.frame
            return CreaseGeometry(frame: f, axis: f.height >= f.width ? .vertical : .horizontal, isFromSystem: true)
        }
        return fallback(for: size)
    }

    /// The iPhone Duo inner display is 669×951 pt upright (951×669 on its side); the system reports a
    /// 40 pt division region centered on the fold. The cover and ordinary iPhones are far narrower.
    static func fallback(for size: CGSize) -> CreaseGeometry? {
        let gutter: CGFloat = 40
        if size.width >= 700, size.width >= size.height {
            return CreaseGeometry(frame: CGRect(x: size.width / 2 - gutter / 2, y: 0, width: gutter, height: size.height), axis: .vertical, isFromSystem: false)
        }
        if size.height >= 820, size.width >= 560 {
            return CreaseGeometry(frame: CGRect(x: 0, y: size.height / 2 - gutter / 2, width: size.width, height: gutter), axis: .horizontal, isFromSystem: false)
        }
        return nil
    }
}

/// Where the system's status items (clock, battery, Wi-Fi) sit, from the `.occlusion` reserved
/// regions, in root coordinates. On the iPhone Duo they form a column in the top-right corner of
/// whichever screen is showing: 84×124 pt on the open inner screen, 84×174 pt on the cover.
enum StatusOcclusion {
    static func resolve(_ proxy: GeometryProxy) -> CGRect? {
        #if DEBUG
        // Resizable simulator windows report stale regions from their launch size, so the stand-in
        // wins when asked for. Launch with `-FoldyFakeStatus 1`.
        // Measured on the iPhone Duo: 84×124 on the open inner screen, 84×174 on the cover.
        if UserDefaults.standard.bool(forKey: "FoldyFakeStatus") {
            let height: CGFloat = proxy.size.width >= 560 ? 124 : 174
            return CGRect(x: proxy.size.width - 84, y: 0, width: 84, height: height)
        }
        #endif
        let frames = proxy.reservedRegions(kind: .occlusion)
            .filter(\.isActive)
            .map(\.frame)
            .filter { !$0.isEmpty }
        guard let first = frames.first else { return nil }
        return frames.dropFirst().reduce(first) { $0.union($1) }
    }
}

extension EnvironmentValues {
    /// The inner display's crease, or nil on a single flat screen (the cover, or a normal iPhone).
    @Entry var crease: CreaseGeometry? = nil
    /// The system status items' region in root coordinates, if any.
    @Entry var statusOcclusion: CGRect? = nil
    /// Inside a `TwoPage` page: the status region in that page's own coordinates, if it overlaps the page.
    @Entry var pageOcclusion: CGRect? = nil
    /// Inside a `TwoPage` page: which page this is.
    @Entry var pageSide: PageSide = .leading
    /// Size of the root container the crease was measured in.
    @Entry var rootSize: CGSize = .zero
}

enum PageSide: Sendable { case leading, trailing }

extension CoordinateSpaceProtocol where Self == NamedCoordinateSpace {
    /// The full-screen space the crease frame is expressed in.
    static var root: NamedCoordinateSpace { .named("foldy.root") }
}
