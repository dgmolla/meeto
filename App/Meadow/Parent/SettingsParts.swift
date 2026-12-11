import SwiftUI
import MeadowEngine

/// The grown-up pages look like iOS Settings in Meadow's colours: a bar with text buttons, a large title, then
/// grouped rows on paper over the cream page. Everything here is for the grown-up side; kids never see it.

/// A text button in a page's top bar. Its 44 pt frame sits inside the label so the whole frame takes the touch.
struct BarItem {
    var label: String
    var id: String
    var emphasis = false
    var systemImage: String?
    var action: () -> Void
}

struct GrownUpPage<Content: View>: View {
    var title: String
    var titleID: String
    var leading: BarItem?
    var trailing: BarItem?
    @ViewBuilder var content: () -> Content

    /// About one line of body text, so at the largest text size a whole line has faded by the time it meets the bar.
    @ScaledMetric(relativeTo: .body) private var edgeFade: CGFloat = 20

    var body: some View {
        // The bar stays outside the scroll view so the page's top margin sits below the clock, and its buttons never
        // scroll away.
        VStack(spacing: 0) {
            HStack {
                if let leading { barButton(leading) }
                Spacer(minLength: 8)
                if let trailing { barButton(trailing) }
            }
            .padding(.horizontal, 12).padding(.top, 4)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(title).roundedFont(32, .heavy).fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader).accessibilityIdentifier(titleID)
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 32)
                .background(GeometryReader { proxy in
                    Color.clear.preference(key: ScrolledUnderBar.self, value: -proxy.frame(in: .named(ScrolledUnderBar.space)).minY)
                })
            }
            .coordinateSpace(name: ScrolledUnderBar.space)
            // A scroll edge effect (HIG, Scroll views). The scroll view cuts what it scrolls at its top edge, right under
            // the bar, where a large line would otherwise show sliced in half; this fade takes text into the page before
            // it gets there. It grows in over the first `edgeFade` points of scrolling, so a page at rest is unchanged.
            // Drawn by hand rather than with iOS 26's `safeAreaBar`, so every supported iOS looks the same.
            .overlayPreferenceValue(ScrolledUnderBar.self, alignment: .top) { scrolled in
                LinearGradient(colors: [Theme.cream, Theme.cream.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: edgeFade)
                    .opacity(min(max((scrolled ?? 0) / edgeFade, 0), 1))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .foregroundColor(Theme.ink)
        .readableWidth()
        .background(Theme.cream.ignoresSafeArea())
    }

    private func barButton(_ item: BarItem) -> some View {
        Button(action: item.action) {
            HStack(spacing: 4) {
                if let name = item.systemImage { Image(systemName: name).font(.system(size: 15, weight: .bold)) }
                Text(item.label).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 6).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .roundedFont(17, item.emphasis ? .heavy : .semibold).foregroundColor(Theme.greenEdge)
        .accessibilityIdentifier(item.id)
    }
}

/// How far, in points, a grown-up page has scrolled its content up under its bar: 0 at rest, below 0 while pulled down.
private struct ScrolledUnderBar: PreferenceKey {
    static let space = "grownUpPageScroll"
    static let defaultValue: CGFloat? = nil
    // Every view in the page without a reading of its own reports the default, nil here, so the content's one reading
    // is kept rather than replaced by a sibling's empty value.
    static func reduce(value: inout CGFloat?, nextValue: () -> CGFloat?) { value = value ?? nextValue() }
}

/// One group: a small caps header, rows on paper, a quiet footer.
struct SettingsGroup<Content: View>: View {
    var header: String?
    var footer: String?
    var footerID: String?
    var tint: Color = Theme.paper
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let header {
                Text(header).textCase(.uppercase).roundedFont(13, .bold).foregroundColor(Theme.muted)
                    .padding(.horizontal, 6).accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content() }
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            if let footer {
                Text(footer).roundedFont(13, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6).accessibilityIdentifier(footerID ?? "")
            }
        }
    }
}

/// The hairline between two rows, inset like the system's.
struct RowDivider: View {
    var body: some View { Rectangle().fill(Theme.tileEdge.opacity(0.45)).frame(height: 1).padding(.leading, 16) }
}

/// A row: a title with an optional line under it and a value, a chevron when it opens a page. A row with an action is one
/// whole button, at least 44 pt tall.
struct SettingsRow<Leading: View>: View {
    var title: String
    var subtitle: String?
    var value: String?
    var chevron = false
    var titleColor: Color = Theme.ink
    var id: String?
    var action: (() -> Void)?
    @ViewBuilder var leading: () -> Leading

    var body: some View {
        if let action {
            Button(action: action) { row.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([title, subtitle, value].compactMap { $0 }.joined(separator: ", "))
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier(id ?? title)
        } else {
            row.accessibilityElement(children: .combine).accessibilityIdentifier(id ?? "")
        }
    }

    private var row: some View {
        HStack(spacing: 12) {
            leading()
            VStack(alignment: .leading, spacing: 2) {
                Text(title).roundedFont(17, .semibold).foregroundColor(titleColor).fixedSize(horizontal: false, vertical: true)
                if let subtitle { Text(subtitle).roundedFont(14, .medium).foregroundColor(Theme.muted).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            if let value { Text(value).roundedFont(16, .medium).foregroundColor(Theme.muted).multilineTextAlignment(.trailing).fixedSize(horizontal: false, vertical: true) }
            if chevron { Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundColor(Theme.tileEdge).accessibilityHidden(true) }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

extension SettingsRow where Leading == EmptyView {
    init(title: String, subtitle: String? = nil, value: String? = nil, chevron: Bool = false, titleColor: Color = Theme.ink,
         id: String? = nil, action: (() -> Void)? = nil) {
        self.init(title: title, subtitle: subtitle, value: value, chevron: chevron, titleColor: titleColor, id: id, action: action) { EmptyView() }
    }
}

/// A row that is only words, for a paragraph a report gives. `id` keeps its identifier on the whole row.
struct SettingsText: View {
    var text: String
    var id: String
    var weight: Font.Weight = .semibold
    var body: some View {
        Text(text).roundedFont(17, weight).fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier(id)
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A flat answer tile for the gate: plain paper, no pressed edge.
struct FlatTileStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// A flat action button in a 2 by 2 grid or a stack; `primary` is Meadow green, the rest are white.
struct FlatActionStyle: ButtonStyle {
    var primary = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundColor(primary ? .white : Theme.ink)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 48)
            .padding(.horizontal, 8)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(primary ? Theme.green : Color.white.opacity(0.9)))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A warm note on a page: honey, never red, for something a grown-up might say.
struct WarmNote: View {
    var header: String
    var text: String
    var id: String
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(header).textCase(.uppercase).roundedFont(12, .bold).foregroundColor(Theme.muted)
            Text(text).roundedFont(16, .semibold).fixedSize(horizontal: false, vertical: true).accessibilityIdentifier(id)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.honey))
    }
}

extension ChildProfile {
    /// One plain line about today for the Grown-ups list, in the words the kid's page uses. Never a score or a comparison.
    func grownUpStatus(now: Date) -> String {
        switch loopStatus(now: now) {
        case .done: return "Done today"
        case .waiting(let deadline): return "Not yet today, until \(deadline.formatted(date: .omitted, time: .shortened))"
        case .missed, .adjust: return "Not done yet today"
        case .restDay: return "Rest day today"
        case .movedToTomorrow: return "Moved to tomorrow"
        case .notSetUp: return placement == nil ? "Placement not done yet" : "No daily plan yet"
        }
    }
}
