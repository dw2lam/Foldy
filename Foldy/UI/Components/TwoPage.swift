import SwiftUI

/// Lays content out on the two pages of the inner display, keeping everything out of the crease.
///
/// With a vertical crease, `leading` goes on the left page and `trailing` on the right. With a
/// horizontal crease (phone on its side), leading is the top page. Without a crease it falls back
/// to a side-by-side split. Use it as a full-screen container.
struct TwoPage<Leading: View, Trailing: View>: View {
    @Environment(\.crease) private var crease
    @Environment(\.statusOcclusion) private var status
    private let leading: Leading
    private let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .root).origin
            let rootSize = CGSize(width: proxy.size.width + origin.x, height: proxy.size.height + origin.y)
            if let crease {
                let pages = crease.pages(in: rootSize)
                ZStack(alignment: .topLeading) {
                    leading
                        .frame(width: pages.leading.width, height: pages.leading.height)
                        .environment(\.pageOcclusion, local(status, in: pages.leading))
                        .environment(\.pageSide, .leading)
                        .offset(x: pages.leading.minX - origin.x, y: pages.leading.minY - origin.y)
                    trailing
                        .frame(width: pages.trailing.width, height: pages.trailing.height)
                        .environment(\.pageOcclusion, local(status, in: pages.trailing))
                        .environment(\.pageSide, .trailing)
                        .offset(x: pages.trailing.minX - origin.x, y: pages.trailing.minY - origin.y)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            } else {
                HStack(spacing: 0) {
                    leading.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .environment(\.pageSide, .leading)
                    trailing.frame(maxWidth: .infinity, maxHeight: .infinity)
                        .environment(\.pageSide, .trailing)
                }
            }
        }
    }

    /// The status region in a page's own coordinates, or nil if it doesn't touch the page.
    private func local(_ status: CGRect?, in page: CGRect) -> CGRect? {
        guard let status, status.intersects(page) else { return nil }
        return status.intersection(page).offsetBy(dx: -page.minX, dy: -page.minY)
    }
}

extension View {
    /// Keeps a page's content clear of the system status items when they sit on this page:
    /// pads the page's top by the status column's height. Stable (it depends only on the page,
    /// not on the content's own frame).
    func clearsPageStatus(spacing: CGFloat = 12) -> some View {
        modifier(PageStatusClearance(spacing: spacing))
    }
}

private struct PageStatusClearance: ViewModifier {
    @Environment(\.pageOcclusion) private var occlusion
    var spacing: CGFloat
    func body(content: Content) -> some View {
        content.safeAreaPadding(.top, occlusion.map { $0.maxY + spacing } ?? 0)
    }
}

/// Draws a faint stitched line down the crease so players can see where the fold is on screen.
struct CreaseStitch: View {
    @Environment(\.crease) private var crease
    var color: Color = Color(.separator)

    var body: some View {
        GeometryReader { proxy in
            if let crease {
                let origin = proxy.frame(in: .root).origin
                Path { p in
                    switch crease.axis {
                    case .vertical:
                        p.move(to: CGPoint(x: crease.line - origin.x, y: 0))
                        p.addLine(to: CGPoint(x: crease.line - origin.x, y: proxy.size.height))
                    case .horizontal:
                        p.move(to: CGPoint(x: 0, y: crease.line - origin.y))
                        p.addLine(to: CGPoint(x: proxy.size.width, y: crease.line - origin.y))
                    }
                }
                .stroke(color, style: StrokeStyle(lineWidth: 1.5, dash: [3, 7]))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

extension View {
    /// Places a protractor (or anything whose anchor point is its bottom-center vertex) so that
    /// point sits on the crease line. `width` is the instrument's width; height follows its aspect.
    func anchoredOnCrease(width: CGFloat, baseline: CGFloat = 0.8) -> some View {
        modifier(CreaseAnchor(width: width, baseline: baseline))
    }
}

private struct CreaseAnchor: ViewModifier {
    @Environment(\.crease) private var crease
    var width: CGFloat
    var baseline: CGFloat

    func body(content: Content) -> some View {
        GeometryReader { proxy in
            let origin = proxy.frame(in: .root).origin
            let rootSize = CGSize(width: proxy.size.width + origin.x, height: proxy.size.height + origin.y)
            let height = width / 2.05
            let g = ArcGeometry(size: CGSize(width: width, height: height))
            let vertex = (crease?.vertex(in: rootSize, baseline: baseline))
                ?? CGPoint(x: rootSize.width / 2, y: rootSize.height * baseline)
            content
                .frame(width: width, height: height)
                // Shift so the instrument's own vertex lands on the crease vertex.
                .position(x: vertex.x - origin.x + (width / 2 - g.vertex.x),
                          y: vertex.y - origin.y + (height / 2 - g.vertex.y))
        }
    }
}
