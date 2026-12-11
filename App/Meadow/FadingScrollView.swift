import SwiftUI

/// A scroll view that sits right under a bar (Done, Back, Cancel). The scroll view cuts what it scrolls at its top edge,
/// where a large line would otherwise show sliced in half; this fades text into the page before it gets there (HIG, Scroll
/// views: scroll edge effects). The fade grows in over the first `edgeFade` points of scrolling, so the top of a page at
/// rest is unchanged. With `fadesAtBottom`, the same fade shows at the bottom edge, at rest too, while more of the page
/// lies below, for a page that ends over a bar of its own (the first-run form's Save). Drawn by hand rather than with
/// iOS 26's `safeAreaBar`, so every supported iOS looks the same.
struct FadingScrollView<Content: View>: View {
    var fadesAtBottom = false
    @ViewBuilder var content: () -> Content

    /// About one line of body text, so at the largest text size a whole line has faded by the time it meets the bar.
    @ScaledMetric(relativeTo: .body) private var edgeFade: CGFloat = 20

    var body: some View {
        ScrollView {
            content()
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: ScrolledUnderBar.self, value: -proxy.frame(in: .named(ScrolledUnderBar.space)).minY)
                    Color.clear.preference(key: ContentBottom.self, value: proxy.frame(in: .named(ScrolledUnderBar.space)).maxY)
                })
        }
        .coordinateSpace(name: ScrolledUnderBar.space)
        .overlayPreferenceValue(ScrolledUnderBar.self, alignment: .top) { scrolled in
            LinearGradient(colors: [Theme.cream, Theme.cream.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: edgeFade)
                .opacity(min(max((scrolled ?? 0) / edgeFade, 0), 1))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .overlayPreferenceValue(ContentBottom.self, alignment: .bottom) { contentBottom in
            if fadesAtBottom {
                GeometryReader { box in
                    // What still lies below the visible bottom, in points; 0 once the page is scrolled to its end.
                    let below = (contentBottom ?? box.size.height) - box.size.height
                    LinearGradient(colors: [Theme.cream.opacity(0), Theme.cream], startPoint: .top, endPoint: .bottom)
                        .frame(height: edgeFade)
                        .opacity(min(max(below / edgeFade, 0), 1))
                        .frame(maxHeight: .infinity, alignment: .bottom)
                }
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }
        }
    }
}

/// Where the scrolled content's bottom edge sits in the scroll view's own space: the view's height once the page ends.
private struct ContentBottom: PreferenceKey {
    static let defaultValue: CGFloat? = nil
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

/// How far, in points, a scroll view has scrolled its content up under its bar: 0 at rest, below 0 while pulled down.
private struct ScrolledUnderBar: PreferenceKey {
    static let space = "fadingScrollViewSpace"
    static let defaultValue: CGFloat? = nil
    // Every view in the page without a reading of its own reports the default, nil here, so the content's one reading
    // is kept rather than replaced by a sibling's empty value.
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}
