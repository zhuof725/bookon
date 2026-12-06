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
    func measureExploreFrame(_ key: String) -> some View {
        background {
            GeometryReader { geometry in
                Color.clear.preference(key: ExploreFrames.self,
                                       value: [key: geometry.frame(in: .named(ExploreFrames.space))])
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
    enum Panel {
        case editorial, bento, shelves, asymmetric, chart

        var height: CGFloat {
            switch self {
            case .editorial, .bento: return 410
            case .shelves: return 490
            case .asymmetric, .chart: return 350
            }
        }
    }

    let panel: Panel
    let scheme: ColorScheme
    let report: ([String: CGRect]) -> Void

    private var look: ExploreLook { ExploreLook(isDark: scheme == .dark) }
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
                                                      kicker: "STAFF PICKS", style: .stack, paletteIndex: 0)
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
                                  kicker: "WEEKEND READS", style: .bento, paletteIndex: 0)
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

// The only dependency substitutes. The actual BookCoverLocation resolves the fixture URL;
// this artwork never interprets it as a file or network request.
struct DiscoverCoverImage: View {
    let url: URL?
    var origin: String? = nil
    @Environment(\.coverProbeScope) private var scope
    private static let palette: [UInt32] = [0x6e5877, 0x216a72, 0x963920, 0x30457a, 0x986621]

    var body: some View {
        if let url, url.scheme == "fixture", let index = Int(url.lastPathComponent),
           Self.palette.indices.contains(index) {
            Canvas { context, size in
                let bounds = CGRect(origin: .zero, size: size)
                context.fill(Path(rect: bounds), with: .color(ExploreLook.rgb(Self.palette[index])))
                let w = size.width, h = size.height
                let disc = CGRect(x: w * 0.22, y: h * 0.19, width: w * 0.7, height: w * 0.7)
                context.fill(Path(ellipseIn: disc), with: .color(.white.opacity(0.25)))
                for line in 0..<3 {
                    let rule = CGRect(x: w * 0.18, y: h * (0.72 + CGFloat(line) * 0.06),
                                      width: w * (0.64 - CGFloat(line) * 0.1), height: h * 0.018)
                    context.fill(Path(rect: rule), with: .color(.white.opacity(0.58)))
                }
            }
            .background {
                if let scope {
                    Color.clear.measureExploreFrame("\(scope)-\(index)")
                }
            }
        } else {
            Color.gray
        }
    }
}

struct BookDetailView: View {
    let book: Book
    var body: some View { Text(book.name) }
}
