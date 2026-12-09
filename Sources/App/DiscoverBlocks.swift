import SwiftUI

/// 板块书单请求并发闸门（预加载会同时发起多个请求）。
actor BlockRequestGate {
    static let shared = BlockRequestGate()
    private let limit = 4
    private var active = 0
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func acquire() async {
        if active < limit {
            active += 1
            return
        }
        await withCheckedContinuation { waiters.append($0) }
    }

    func release() {
        if waiters.isEmpty {
            active = max(0, active - 1)
        } else {
            waiters.removeFirst().resume()
        }
    }
}

/// 发现板块数据：负责书单请求、缓存（缓存有效期）与预加载。
///
/// 关键约束：一个书源的发现页可能有 **255 个板块**（三八小说），滚动时每个板块
/// 出现都会触发预加载。原实现「来一个排一个」，队列会长到几十上百，用户滚到
/// 后面时要等前面全部跑完。现在按「重要性」排队：
///   可见/当前分类（1） > 预加载（2）
/// 并在请求前重新检查缓存与在途状态，避免排队期间已被别人加载过还再跑一遍。
@MainActor
final class DiscoverBlockLoader: ObservableObject {
    @Published private(set) var books: [String: [Book]] = [:]
    @Published private(set) var failed: Set<String> = []
    @Published private(set) var loading: Set<String> = []

    let source: BookSource
    /// 排队中的请求，优先级小的先跑。
    private var queue: [(url: String, priority: Int, force: Bool)] = []
    /// 正在跑（含已出队等待闸门）的 url。
    private var inFlight: Set<String> = []
    /// 只允许一个调度循环存在。多个并发 pump Task 会在 await 后同时消费同一队列，
    /// 可能一起通过旧的非空判断，随后对空数组调用 removeFirst() 并触发 SIGTRAP。
    private var isPumping = false

    /// 可见板块 / 当前选中分类：最先加载。
    static let priorityVisible = 1
    /// 预加载：可见区之后才轮到。
    static let priorityPreload = 2

    init(source: BookSource) { self.source = source }

    func books(for url: String) -> [Book]? { books[url] }
    func hasFailed(_ url: String) -> Bool { failed.contains(url) }
    func isLoading(_ url: String) -> Bool { loading.contains(url) }

    /// 读取板块：优先新鲜缓存，否则排队请求一次；force 用于下拉刷新/重试。
    ///
    /// 只负责入队，不等请求跑完——并发与顺序都由内部调度统一管。
    /// 视图看到的是 `books` / `loading` / `failed` 的发布变化。
    func load(_ url: String, force: Bool = false, priority: Int = priorityVisible) {
        if url.isEmpty { return }
        if !force, books[url] != nil { return }
        if !force, let cached = DiscoverBlockCache.cached(source: source.bookSourceUrl, url: url) {
            books[url] = cached
            return
        }
        enqueue(url, priority: priority, force: force)
    }

    /// 入队。同一个 url 已在队列或已在下达请求时直接复用，不会重复请求。
    private func enqueue(_ url: String, priority: Int, force: Bool) {
        if inFlight.contains(url) {
            // 已经在下达请求：等它结束（perform 完成时会 resume）。
            return
        }
        if let index = queue.firstIndex(where: { $0.url == url }) {
            // 已在队列：只在优先级更高时提前，不重复入队。
            if priority < queue[index].priority {
                queue[index].priority = priority
                queue.sort { $0.priority < $1.priority }
            }
            if force { queue[index].force = true }
            return
        }
        queue.append((url, priority, force))
        // 稳定排序：同优先级保持入队顺序（用户的阅读/滚动顺序）。
        queue.sort { $0.priority < $1.priority }
        pump()
    }

    private func pump() {
        // MainActor 方法在创建 Task 前同步占用调度权，保证同一 loader 只有一个
        // 队列消费循环。取队列项前先 await gate.acquire() 原子预留并发槽位，
        // 避免「检查 hasCapacity → await → removeFirst」期间 actor 重入造成越界。
        guard !isPumping else { return }
        isPumping = true
        Task { @MainActor in
            while !self.queue.isEmpty {
                // acquire 要么立即占用槽位，要么排队等待；不会因 capacity 检查竞态超额派发。
                await BlockRequestGate.shared.acquire()
                // reset() 可能在 await 期间清空队列；归还已预留槽位后安全退出。
                guard !self.queue.isEmpty else {
                    await BlockRequestGate.shared.release()
                    break
                }
                let next = self.queue.removeFirst()
                let url = next.url
                if self.inFlight.contains(url) {
                    await BlockRequestGate.shared.release()
                    continue
                }
                self.inFlight.insert(url)
                Task { await self.perform(url, force: next.force, gateReserved: true) }
            }
            self.isPumping = false
            // actor 在 acquire 期间可能重入并追加新队列项；退出前再确认一次。
            if !self.queue.isEmpty { self.pump() }
        }
    }

    private func perform(_ url: String, force: Bool, gateReserved: Bool = false) async {
        loading.insert(url)
        failed.remove(url)
        if !gateReserved { await BlockRequestGate.shared.acquire() }
        // 出队到真正发出的间隔里，别的路径（列表布局 / 查看全部）可能已经加载好了；
        // force（下拉刷新）时跳过这个复查，保证真的重新请求。
        if !force, let cached = DiscoverBlockCache.cached(source: source.bookSourceUrl, url: url) {
            books[url] = cached
        } else {
            do {
                let list = try await SourceDiagnostics.explore(source: source, url: url, page: 1)
                books[url] = list
                DiscoverBlockCache.store(source: source.bookSourceUrl, url: url, books: list)
            } catch {
                failed.insert(url)
            }
        }
        await BlockRequestGate.shared.release()
        loading.remove(url)
        inFlight.remove(url)
        pump()
    }

    /// 预加载：滚动到某个板块时，向后多加载几个板块（低优先级）。
    func preload(_ urls: [String]) {
        for url in urls where !url.isEmpty {
            if books[url] != nil || inFlight.contains(url) { continue }
            enqueue(url, priority: Self.priorityPreload, force: false)
        }
    }

    /// 清空（下拉刷新）。
    func reset() {
        books.removeAll()
        failed.removeAll()
        loading.removeAll()
        queue.removeAll()
        inFlight.removeAll()
    }
}

/// 发现分类的板块：标题 +「查看全部」+ 前几本书预览。
/// 竖排（榜单）用排名横条，横滑用一行可左右滑动的封面卡。
struct DiscoverSectionBlock: View {
    @ThemePalette private var palette
    @ObservedObject var loader: DiscoverBlockLoader
    let kind: SourceDiagnostics.ExploreKind
    let vertical: Bool
    let itemCount: Int
    var onAppear: (() -> Void)? = nil
    /// 是否已经进入过可视区。LazyVStack 会提前构造屏幕外的几个板块，
    /// `.task(id:)` 会在构造时就发起请求（255 个板块的书源会瞬间排满队列）。
    /// 改成首次真正 onAppear 才请求，滚动到哪加载到哪。
    @State private var appeared = false

    private var url: String { kind.url ?? "" }
    private var books: [Book] { loader.books(for: url) ?? [] }
    private var isLoading: Bool {
        loader.isLoading(url) || (loader.books(for: url) == nil && !loader.hasFailed(url))
    }
    private var isFailed: Bool { loader.hasFailed(url) && loader.books(for: url) == nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header
            content
        }
        .onAppear {
            appeared = true
            onAppear?()
            // 首次进入可视区就在这里发起请求。不能只靠 .task(id:)：
            // LazyVStack 会在构造屏幕外板块时就让 task 跑起来（255 个板块的
            // 书源会瞬间排满队列），而首次算完 appeared 后 task 不会再触发。
            loader.load(url)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(kind.title)
                .appFont(.title3.weight(.bold))
                .foregroundStyle(palette.primary)
                .lineLimit(1)
            Spacer(minLength: 8)
            if !url.isEmpty {
                NavigationLink {
                    DiscoverBooksView(source: loader.source, kindTitle: kind.title, kindUrl: url)
                } label: {
                    HStack(spacing: 3) {
                        Text("查看全部").appFont(.footnote)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(palette.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("discover.block.more.\(kind.title)")
            }
        }
    }

    @ViewBuilder private var content: some View {
        let books = self.books
        if isFailed {
            HStack(spacing: 10) {
                Text("加载失败").appFont(.footnote).foregroundStyle(palette.secondary)
                Button("重试") { loader.load(url, force: true) }
                    .appFont(.footnote.weight(.semibold))
                    .accessibilityIdentifier("discover.block.retry.\(kind.title)")
            }
        } else if books.isEmpty {
            HStack(spacing: 8) {
                if isLoading { ProgressView().controlSize(.small) }
                Text(isLoading ? "加载中…" : "暂无内容")
                    .appFont(.footnote).foregroundStyle(palette.secondary)
            }
            .padding(.vertical, 6)
        } else if vertical {
            VStack(spacing: 12) {
                ForEach(Array(books.prefix(itemCount).enumerated()), id: \.element.id) { pair in
                    NavigationLink {
                        BookDetailView(book: pair.element, categoryBooks: books)
                    } label: {
                        DiscoverRankRow(rank: pair.offset + 1, book: pair.element)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("discover.book.\(pair.element.id)")
                }
            }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(books.prefix(itemCount)) { book in
                        NavigationLink {
                            BookDetailView(book: book, categoryBooks: books)
                        } label: {
                            DiscoverCoverCard(book: book)
                                .frame(width: 108)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("discover.book.\(book.id)")
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }
}

/// 榜单板块的排名横条：排名徽章 + 封面 + 书名 / 作者 / 简介。
struct DiscoverRankRow: View {
    @ThemePalette private var palette
    let rank: Int
    let book: Book

    private var badgeColor: Color {
        switch rank {
        case 1: return Color(red: 0.93, green: 0.26, blue: 0.27)
        case 2: return Color(red: 0.98, green: 0.62, blue: 0.20)
        default: return Color(red: 0.98, green: 0.78, blue: 0.20)
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(rank)")
                .appFont(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(badgeColor, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            DiscoverCoverImage(url: BookCoverLocation.url(for: book), origin: book.origin)
                .frame(width: 58, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(book.name)
                    .appFont(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(1)
                if !book.author.isEmpty {
                    Text(book.author)
                        .appFont(.system(size: 12))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                if let intro = Self.intro(book) {
                    Text(intro)
                        .appFont(.system(size: 12))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    static func intro(_ book: Book) -> String? {
        // `<useweb>` 等富简介在列表里只取纯文本，不能把 HTML 标签露出来。
        let value = BookIntro.parse(book.intro)?.plainText.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return value.isEmpty ? nil : value
    }
}

/// 横滑封面卡：封面 + 书名（两行）+ 简介或作者（两行）。
struct DiscoverCoverCard: View {
    @ThemePalette private var palette
    let book: Book

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Color.clear
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .overlay { DiscoverCoverImage(url: BookCoverLocation.url(for: book), origin: book.origin) }
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            Text(book.name)
                .appFont(.system(size: 13, weight: .medium))
                .foregroundStyle(palette.primary)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let line = subtitle {
                Text(line)
                    .appFont(.system(size: 11))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    private var subtitle: String? {
        if let intro = DiscoverRankRow.intro(book) { return intro }
        let author = book.author.trimmingCharacters(in: .whitespacesAndNewlines)
        return author.isEmpty ? nil : author
    }
}

/// 列表布局的书行：封面 + 书名 / 作者 / 简介（无排名）。
struct DiscoverBookListRow: View {
    @ThemePalette private var palette
    let book: Book

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            DiscoverCoverImage(url: BookCoverLocation.url(for: book), origin: book.origin)
                .frame(width: 58, height: 78)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(book.name)
                    .appFont(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(1)
                if !book.author.isEmpty {
                    Text(book.author)
                        .appFont(.system(size: 12))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                if let intro = DiscoverRankRow.intro(book) {
                    Text(intro)
                        .appFont(.system(size: 12))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }
}

/// 发现页筛选控件行（书山聚合扩展）：select 控件显示为胶囊，点开选择后执行书源 action。
struct DiscoverFilterBar: View {
    @ThemePalette private var palette
    let controls: [SourceDiagnostics.ExploreKind]
    let values: [String: String]
    let onSelect: (SourceDiagnostics.ExploreKind, String) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(controls, id: \.title) { control in
                    Menu {
                        ForEach(control.chars ?? [], id: \.self) { option in
                            Button {
                                onSelect(control, option)
                            } label: {
                                if values[control.title] == option {
                                    Label(option, systemImage: "checkmark")
                                } else {
                                    Text(option)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(control.title)
                                .appFont(.system(size: 13))
                                .foregroundStyle(palette.secondary)
                            Text(values[control.title] ?? control.defaultValue ?? "")
                                .appFont(.system(size: 13, weight: .semibold))
                                .foregroundStyle(palette.primary)
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.secondary)
                        }
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background { ThemeSurface(shape: Capsule()) }
                    }
                    .accessibilityIdentifier("discover.filter.\(control.title)")
                }
            }
            .padding(.vertical, 2)
        }
    }
}
