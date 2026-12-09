import SwiftUI
import UIKit

// Presentation-only fixture. Callbacks never navigate, fetch, persist, or delete.
enum DetailFixture {
    static let chapterBodies = [
        "山风吹过林间，旅人沿着溪流寻找旧日的书屋。",
        "夜色降临，书屋的灯亮了，窗外传来清晰的雨声。",
        "清晨雨停，旅人收好笔记，沿山路踏上新的旅程。"
    ]
    static let wordCount = "\(chapterBodies.reduce(0) { $0 + $1.count }) 字"
    static let intro = "山风吹过旧书屋，旅人翻开林间笔记。\n灯下记录远行见闻，也记录归途。\n下一段故事，从清晨开始。"
    static let longIntro = """
        山风吹过旧书屋，旅人翻开林间笔记。
        第一页夹着一封还没有寄出的信。
        信中画了一条沿着溪谷前行的小路。
        路口的石桥下，去年留下的木船还在。
        旅人听着窗外的雨，想起许久未见的朋友。
        清晨，他背上行囊，沿着图上的小路出发。
        到了海边，他把最后一页交给了守塔人。
        """
    // Keep the original three chapters available to CustomThemeHarness.
    static let chapters = [
        BookChapter(url: "fixture-detail/chapter-1", title: "第一章 山间书屋", index: 0),
        BookChapter(url: "fixture-detail/chapter-2", title: "第二章 灯下听雨", index: 1),
        BookChapter(url: "fixture-detail/chapter-3", title: "第三章 清晨出发", index: 2)
    ]

    // Exercise filtering and ensure preview IDs use source indices, not row offsets.
    static let previewChapters: [BookChapter] = {
        var result = chapters
        result[2].index = 3
        result.insert(BookChapter(url: "fixture-detail/volume", title: "旅途卷", index: 2, isVolume: true), at: 2)
        return result
    }()

    static func book(missingMetadata: Bool) -> Book {
        var book = Book(bookUrl: "fixture-detail", name: "林间札记", origin: "local")
        // Deliberate sentinels: these are not chapter update dates.
        book.addedAt = Date(timeIntervalSince1970: 0)
        book.lastReadAt = Date(timeIntervalSince1970: 0)
        guard !missingMetadata else { return book }
        book.author = "离线作者"
        book.intro = intro
        book.kind = "幻想,旅行,成长,见闻,自然,短篇"
        book.wordCount = wordCount
        book.lastChapter = chapters.last?.title
        book.durChapterIndex = 1
        book.durChapterTitle = chapters[1].title
        return book
    }

    static let authorWorks = [
        Book(bookUrl: "fixture-author-lighthouse", name: "灯塔来信", author: "离线作者", origin: "local")
    ]
    static let similarWorks = [
        Book(bookUrl: "fixture-similar-fog", name: "雾谷手记", author: "山间客", origin: "local"),
        Book(bookUrl: "fixture-similar-island", name: "岛屿绘本", author: "拾贝人", origin: "local"),
        Book(bookUrl: "fixture-similar-north", name: "北岸邮局", author: "归帆", origin: "local"),
        Book(bookUrl: "fixture-similar-cloud", name: "云上车站", author: "过路人", origin: "local"),
        Book(bookUrl: "fixture-similar-tide", name: "潮汐书屋", author: "听海客", origin: "local")
    ]

    // Draw a small original PNG in the harness sandbox, not from the reference.
    // Imported books resolve through the canonical local-cover path, so isolate
    // the opt-in cover under its own book identity. Source books use a tmp file.
    @MainActor static func withCover(_ original: Book) -> Book {
        var book = original
        book.bookUrl += "-with-cover"
        let url = book.origin == "local"
            ? BookCoverLocation.localURL(for: book.bookUrl)
            : FileManager.default.temporaryDirectory.appendingPathComponent("fixture-detail-cover.png")
        if !FileManager.default.fileExists(atPath: url.path) {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let size = CGSize(width: 240, height: 336)
            let data = UIGraphicsImageRenderer(size: size, format: format).pngData { context in
                let cg = context.cgContext
                cg.setFillColor(UIColor(red: 0.06, green: 0.23, blue: 0.26, alpha: 1).cgColor)
                cg.fill(CGRect(origin: .zero, size: size))
                cg.setFillColor(UIColor(red: 0.98, green: 0.81, blue: 0.45, alpha: 1).cgColor)
                cg.fillEllipse(in: CGRect(x: 88, y: 48, width: 64, height: 64))
                cg.setFillColor(UIColor(red: 0.15, green: 0.39, blue: 0.40, alpha: 1).cgColor)
                cg.move(to: CGPoint(x: 0, y: 248))
                cg.addLines(between: [CGPoint(x: 0, y: 248), CGPoint(x: 82, y: 132),
                                      CGPoint(x: 145, y: 210), CGPoint(x: 186, y: 157),
                                      CGPoint(x: 240, y: 232), CGPoint(x: 240, y: 336),
                                      CGPoint(x: 0, y: 336)])
                cg.closePath()
                cg.fillPath()
            }
            do {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                        withIntermediateDirectories: true)
                try data.write(to: url, options: .atomic)
            } catch { assertionFailure("Could not create the offline cover: \(error)") }
        }
        book.coverUrl = url.absoluteString
        return book
    }
}

struct DetailHarnessView: View {
    @State private var events: [String] = []
    @State private var opensNativeDetail = false
    private let arguments = ProcessInfo.processInfo.arguments
    private var missing: Bool { arguments.contains("--detail-missing") }
    private var narrow: Bool { arguments.contains("--detail-width-320") }
    private var dark: Bool { arguments.contains("--detail-dark") }
    private var nativeChrome: Bool { arguments.contains("--detail-native-chrome") }
    private var onShelf: Bool { !arguments.contains("--detail-off-shelf") }
    private var sourceBook: Bool { arguments.contains("--detail-source-book") }
    private var hasWorks: Bool { !missing && arguments.contains("--detail-works") }
    private var chapters: [BookChapter] { missing ? [] : DetailFixture.previewChapters }

    @MainActor private var fixtureBook: Book {
        var book = DetailFixture.book(missingMetadata: missing)
        if sourceBook {
            book.origin = "https://fixture.invalid/source"
            book.originName = "离线书源"
        }
        if !missing && arguments.contains("--detail-long-intro") { book.intro = DetailFixture.longIntro }
        if !missing && arguments.contains("--detail-cover") { book = DetailFixture.withCover(book) }
        if arguments.contains("--detail-preview-tint") {
            // A separate identity with no full-size cover on disk. The first
            // frame has only the swatches prepared by the source preview.
            book.bookUrl += "-preview-tint"
            book.coverUrl = BookCoverLocation.localReference(for: book.bookUrl)
            let key = BookDetailSwatches.coverKey(origin: book.origin, url: BookCoverLocation.url(for: book))
            if BookDetailSwatches.preview(for: key) == nil {
                let view = UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32)).image { context in
                    context.cgContext.setFillColor(UIColor(red: 0.06, green: 0.34, blue: 0.38, alpha: 1).cgColor)
                    context.cgContext.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
                }
                BookDetailSwatches.preparePreview(view, for: key)
            }
        }
        return book
    }

    var body: some View {
        Group {
            if nativeChrome {
                NavigationStack {
                    Button("打开测试详情") { opensNativeDetail = true }
                        .accessibilityIdentifier("detail.fixture.open")
                        .toolbar(.hidden, for: .navigationBar)
                        .navigationDestination(isPresented: $opensNativeDetail) { detail }
                }
            } else { detail }
        }
        .preferredColorScheme(dark ? .dark : .light)
        .dynamicTypeSize(.large)
    }

    private var detail: some View {
        BookDetailScreen(
            book: fixtureBook, onShelf: onShelf,
            category: missing ? "" : "随笔", chapters: chapters,
            loading: false, message: nil, sourceType: sourceBook ? "文本" : "本地",
            onTypeChange: sourceBook ? { record("type:\($0.rawValue)") } : nil,
            onBack: { record("back") }, onMore: { record("more") },
            onRead: { record("read") }, onCategory: { record("category") },
            onSource: { record("source") }, onShelfAction: { record(onShelf ? "remove" : "add") },
            onEditIntro: { record("editor") }, onTOC: { record("toc") },
            onOpenChapter: { record("chapter:\($0.index):\($0.url)") },
            authorWorks: hasWorks ? DetailFixture.authorWorks : [],
            similarWorks: hasWorks ? DetailFixture.similarWorks : [],
            onOpenWork: hasWorks ? { record("work:\($0.bookUrl)") } : nil,
            usesNativeChrome: nativeChrome
        )
        .frame(width: narrow ? 320 : nil)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .overlay(alignment: .topLeading) {
            DetailFixtureReport(events: events)
        }
    }

    private func record(_ event: String) { events.append(event) }
}

private struct DetailFixtureReport: View {
    @Environment(\.colorScheme) private var scheme
    let events: [String]

    var body: some View {
        // A standalone leaf avoids overwriting the production accessibility IDs.
        Color.clear.frame(width: 1, height: 1)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Offline detail fixture")
            .accessibilityValue("\(scheme == .dark ? "dark" : "light")|" + events.joined(separator: ";"))
            .accessibilityIdentifier("detail.fixture.report")
            .allowsHitTesting(false)
    }
}
