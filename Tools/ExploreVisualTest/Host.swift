import SwiftUI

@main
struct ExploreVisualHostApp: App {
    var body: some Scene {
        WindowGroup { Color.white.ignoresSafeArea() }
    }
}

enum ExploreFixture {
    static let width: CGFloat = 390
    static let books: [Book] = ["Paper Moon", "Tidelands", "Glass City", "Blue Hour", "Night Train"]
        .enumerated().map { index, title in
            Book(bookUrl: "fixture://book/\(index)", name: title, author: "Fixture author",
                 kind: "Fiction", coverUrl: "fixture://cover/\(index)", lastChapter: "Chapter 12",
                 origin: "fixture://source", addedAt: Date(timeIntervalSince1970: 0),
                 lastReadAt: Date(timeIntervalSince1970: 0))
        }
}

// This probe takes the view's final size without proposing one to it.
struct ExploreFrames: PreferenceKey {
    static let defaultValue: [String: CGRect] = [:]
    static let space = "explore-fixture-canvas"

    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, latter in latter })
    }
}

extension View {
    func measureExploreFrame(_ key: String, in space: CoordinateSpace = .named(ExploreFrames.space)) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: ExploreFrames.self,
                                       value: [key: geometry.frame(in: space)])
            }
        }
    }
}

private struct CoverProbeScope: EnvironmentKey {
    static let defaultValue: String? = nil
}

private extension EnvironmentValues {
    var coverProbeScope: String? {
        get { self[CoverProbeScope.self] }
        set { self[CoverProbeScope.self] = newValue }
    }
}

struct ExploreFixtureCanvas: View {
    enum Panel: Equatable {
        case editorial, bento, shelves, asymmetric, chart, topicStack, topicBento

        var height: CGFloat {
            switch self {
            case .editorial, .bento: return 410
            case .shelves: return 490
            case .asymmetric, .chart: return 350
            case .topicStack, .topicBento: return 700
            }
        }
    }

    let panel: Panel
    let scheme: ColorScheme
    let report: ([String: CGRect]) -> Void

    private var look: ExploreLook { ExploreLook(isDark: scheme == .dark) }
    private let palette = ExploreTopicPalette(index: 0)
    private var books: [Book] { ExploreFixture.books }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                switch panel {
                case .editorial:
                    section("Featured topics", .editorial) {
                        // Same rail arguments as ExploreBlocks; the store-backed board is not hosted.
                        ExploreRail(spacing: 16, trailing: 24, top: 4, bottom: 20) {
                            ExploreEditorialTopicCard(books: books, title: "After Hours", subtitle: "Stories after dark",
                                                      kicker: "STAFF PICKS", style: .stack, palette: palette)
                                .measureExploreFrame("stack")
                            bento.measureExploreFrame("bento")
                        }
                        .measureExploreFrame("editorial-rail")
                    }
                case .bento:
                    section("Featured topics", .editorial) {
                        ExploreRail(spacing: 16, trailing: 24, top: 4, bottom: 20) {
                            bento.measureExploreFrame("bento-full")
                        }
                    }
                case .shelves:
                    section("Popular reads", .bookCarousel) {
                        ExploreCoverShelf(books: Array(books.prefix(3)), size: .standard)
                            .environment(\.coverProbeScope, "standard")
                    }
                    section("Latest updates", .compactRow) {
                        ExploreCoverShelf(books: books, size: .compact)
                            .environment(\.coverProbeScope, "compact")
                    }
                case .asymmetric:
                    section("Featured shelf", .asymmetricShelf) {
                        ExploreAsymmetricShelf(books: books)
                            .environment(\.coverProbeScope, "asymmetric")
                    }
                case .chart:
                    section("Top reads", .chart) {
                        ExploreChartShelf(books: books)
                            .environment(\.coverProbeScope, "chart")
                    }
                case .topicStack, .topicBento:
                    let style: ExploreEditorialStyle = panel == .topicStack ? .stack : .bento
                    ExploreTopicContent(style: style, palette: palette, title: "After Hours", subtitle: "Stories after dark",
                                        metadata: "LOCAL FIXTURE", books: books) { EmptyView() }
                        .environment(\.coverProbeScope, "topic")
                }
            }
            .frame(width: ExploreFixture.width, height: panel.height, alignment: .top)
            .background(look.page)
            .coordinateSpace(name: ExploreFrames.space)
            .onPreferenceChange(ExploreFrames.self, perform: report)
            .toolbar(.hidden, for: .navigationBar)
        }
        .frame(width: ExploreFixture.width, height: panel.height)
        .environment(\.colorScheme, scheme)
        .environment(\.layoutDirection, .leftToRight)
        .environment(\.locale, Locale(identifier: "en_US"))
        .environment(\.dynamicTypeSize, .medium)
    }

    private var bento: some View {
        ExploreEditorialTopicCard(books: Array(books.reversed()), title: "Lost Cities", subtitle: "Five escapes",
                                  kicker: "WEEKEND READS", style: .bento, palette: palette)
            .environment(\.coverProbeScope, "bento")
    }

    private func section<Content: View>(_ title: String, _ layout: ExploreLayout,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ExploreSectionHeading(title: title)
            content()
        }
        .padding(.top, 12)
        .background(look.section(layout))
    }
}

@MainActor final class ExploreScrollProbe: ObservableObject {
    @Published var showTail = false
    @Published var loadedNextPage = false
}

struct ExploreScrollFixture: View {
    @ObservedObject var probe: ExploreScrollProbe
    var report: ([String: CGRect]) -> Void = { _ in }
    let onTail: () -> Void

    var body: some View {
        let books = ExploreFixture.books + (5...(probe.loadedNextPage ? 8 : 7)).map {
            Book(bookUrl: "fixture://book/\($0)", name: "Fixture \($0)",
                 coverUrl: "fixture://cover/\($0)", origin: "fixture://source")
        }
        ScrollView {
            ScrollViewReader { proxy in
                ExploreAsymmetricShelf(books: books) {
                    Color.clear.frame(width: 62, height: 236)
                        .modifier(ExploreEndVisibility(axis: .horizontal, onVisible: onTail))
                        .id("load-next-page")
                }
                .environment(\.coverProbeScope, "append")
                .onChange(of: probe.showTail) { _, show in
                    if show { proxy.scrollTo("load-next-page", anchor: .trailing) }
                }
            }
        }
        .frame(width: ExploreFixture.width, height: 300)
        .coordinateSpace(name: ExploreFrames.space)
        .onPreferenceChange(ExploreFrames.self, perform: report)
    }
}

@MainActor final class ExploreTopicNavProbe: ObservableObject {
    @Published var open = false
    @Published var booksLoaded = false
    @Published var showTail = false
}

struct ExploreTopicNavFixture: View {
    @ObservedObject var probe: ExploreTopicNavProbe
    let style: ExploreEditorialStyle
    let report: ([String: CGRect]) -> Void
    private let palette = ExploreTopicPalette(index: 0)
    private let books: [Book] = ExploreFixture.books + (5...28).map {
        Book(bookUrl: "fixture://book/\($0)", name: "Fixture \($0)", origin: "fixture://source")
    }

    var body: some View {
        NavigationStack {
            Group {
                if #available(iOS 26.0, *) {
                    TabView {
                        home.tabItem { Label("Explore", systemImage: "binoculars") }
                    }
                } else {
                    home
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $probe.open) {
                ScrollViewReader { proxy in
                    ExploreTopicContent(style: style, palette: palette, title: "月票榜单",
                                        subtitle: nil, metadata: "LOCAL FIXTURE", books: probe.booksLoaded ? books : []) {
                        Color.yellow.frame(height: 30)
                            .measureExploreFrame("topic-tail", in: .global).id("topic-tail")
                    }
                    .environment(\.coverProbeScope, "native-topic")
                    // Use the same window-global origin as the UIKit navigation bar.
                    .measureExploreFrame("topic-viewport", in: .global)
                    .onChange(of: probe.showTail) { _, show in
                        if show { proxy.scrollTo("topic-tail", anchor: .bottom) }
                    }
                }
                .modifier(ExploreTopicChrome(style: style, palette: palette, back: {
                    Button { probe.open = false } label: {
                        ExploreCircleControl(symbol: "chevron.backward", tint: style == .stack ? palette.control : nil)
                    }.buttonStyle(.plain)
                }, options: {
                    Menu("Options", systemImage: "ellipsis") { Button("Refresh") {} }
                }))
            }
        }
        .onPreferenceChange(ExploreFrames.self, perform: report)
        .environment(\.dynamicTypeSize, .medium)
    }

    private var home: some View {
        ExploreHomeViewport {
            ScrollView {
                ExploreChartShelf(books: ExploreFixture.books)
            }
            .measureExploreFrame("home-scroll", in: .global)
        }
    }
}

// The only dependency substitutes. The actual BookCoverLocation resolves the fixture URL;
// this artwork never interprets it as a file or network request.
struct DiscoverCoverImage: View {
    let url: URL?
    var origin: String? = nil
    var preparesDetailTint = false
    var usesExternalPlaceholder = false
    @Environment(\.coverProbeScope) private var scope
    private static let palette: [UInt32] = [0x6e5877, 0x216a72, 0x963920, 0x30457a, 0x986621]

    var body: some View {
        if let url, url.scheme == "fixture", let index = Int(url.lastPathComponent), index >= 0 {
            Canvas { context, size in
                let bounds = CGRect(origin: .zero, size: size)
                context.fill(Path(bounds), with: .color(ExploreLook.rgb(Self.palette[index % Self.palette.count])))
                let w = size.width, h = size.height
                let disc = CGRect(x: w * 0.22, y: h * 0.19, width: w * 0.7, height: w * 0.7)
                context.fill(Path(ellipseIn: disc), with: .color(.white.opacity(0.25)))
                for line in 0..<3 {
                    let rule = CGRect(x: w * 0.18, y: h * (0.72 + CGFloat(line) * 0.06),
                                      width: w * (0.64 - CGFloat(line) * 0.1), height: h * 0.018)
                    context.fill(Path(rule), with: .color(.white.opacity(0.58)))
                }
            }
            .background {
                if let scope {
                    GeometryReader { geometry in
                        // Topic stacks reuse each cover in the hero and the list; distinguish by width.
                        let width = geometry.size.width
                        let isNativeTopic = scope == "native-topic"
                        let variant = (scope == "topic" || isNativeTopic)
                            ? (width >= 100 ? "-wide" : width >= 70 ? "-narrow" : "-row") : ""
                        Color.clear.preference(key: ExploreFrames.self, value: [
                            "\(isNativeTopic ? "topic" : scope)-\(index)\(variant)":
                                geometry.frame(in: isNativeTopic ? .global : .named(ExploreFrames.space))
                        ])
                    }
                }
            }
        } else {
            Color.gray
        }
    }
}

struct BookDetailView: View {
    let book: Book
    var categoryBooks: [Book] = []
    var body: some View { Text(book.name) }
}
