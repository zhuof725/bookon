import Foundation
import Combine

/// 「探索」页的数据层：板块配置 + 每个分类的书单。
///
/// - 板块配置落 UserDefaults（顺序即页面顺序）。
/// - 书单复用发现页的 `DiscoverBlockCache`：缓存期内进出页面直接显示本地数据。
/// - 请求并发受 `BlockRequestGate` 限制，和发现页共用同一个闸门。
@MainActor
final class ExploreStore: ObservableObject {
    @Published private(set) var boards: [ExploreBoard]
    @Published private var pages: [String: ExploreBookPages] = [:]
    @Published private var loading: Set<String> = []
    @Published private var failed: Set<String> = []
    @Published private var loadingMore: Set<String> = []
    @Published private var failedMore: Set<String> = []
    @Published private(set) var refreshing = false
    private var firstRequests: [String: Task<Void, Never>] = [:]
    private var generations: [String: Int] = [:]

    init(boards: [ExploreBoard]? = nil) {
        self.boards = boards ?? ExploreBoardStore.load()
    }

    // MARK: - 书单

    func books(for category: ExploreCategory) -> [Book]? { pages[category.key]?.books }
    func isLoading(_ category: ExploreCategory) -> Bool { loading.contains(category.key) }
    func hasFailed(_ category: ExploreCategory) -> Bool { failed.contains(category.key) }
    func nextPage(for category: ExploreCategory) -> Int? { pages[category.key]?.nextPage }
    func isLoadingMore(_ category: ExploreCategory) -> Bool { loadingMore.contains(category.key) }
    func hasFailedMore(_ category: ExploreCategory) -> Bool { failedMore.contains(category.key) }

    func isIdle(_ category: ExploreCategory) -> Bool {
        books(for: category) == nil && !isLoading(category) && !hasFailed(category)
    }

    /// 读取一个分类的首屏：优先内存/新鲜缓存，`force` 用于下拉刷新与重试。
    func load(_ category: ExploreCategory, force: Bool = false) async {
        let key = category.key
        guard !category.isEmpty else { return }
        if let request = firstRequests[key] {
            await request.value
            return
        }
        if !force, pages[key] != nil { return }
        if !force, let cached = DiscoverBlockCache.cached(source: category.sourceURL, url: category.url) {
            pages[key] = ExploreBookPages(firstPage: cached, supportsPagination: category.supportsPagination)
            failed.remove(key)
            return
        }
        guard let source = AppStore.shared.source(for: category.sourceURL) else {
            failed.insert(key)
            return
        }
        loading.insert(key)
        failed.remove(key)
        // 首页卡片离屏不能取消一个详情页正在等待的首屏请求。
        let request = Task { await self.loadFirstPage(source, category: category) }
        firstRequests[key] = request
        await request.value
    }

    private func loadFirstPage(_ source: BookSource, category: ExploreCategory) async {
        let key = category.key
        defer {
            firstRequests.removeValue(forKey: key)
            loading.remove(key)
        }
        do {
            let list = try await fetch(source, category: category, page: 1)
            generations[key, default: 0] += 1
            pages[key] = ExploreBookPages(firstPage: list, supportsPagination: category.supportsPagination)
            failedMore.remove(key)
            DiscoverBlockCache.store(source: category.sourceURL, url: category.url, books: list)
        } catch where Task.isCancelled {
            // 离开视图取消时不显示失败，回来后可重新加载。
        } catch {
            // 已经有数据就保留：网络抖动不该把整页打成「加载失败」。
            if pages[key] == nil { failed.insert(key) }
        }
    }

    /// 横栏和专题详情复用同一分类的分页；同时经过末尾也只请求一次。
    func loadMore(_ category: ExploreCategory, page next: Int, retry: Bool = false) async {
        let key = category.key
        guard nextPage(for: category) == next, !loading.contains(key), !loadingMore.contains(key),
              retry || !failedMore.contains(key) else { return }
        guard let source = AppStore.shared.source(for: category.sourceURL) else {
            failedMore.insert(key)
            return
        }
        let generation = generations[key, default: 0]
        loadingMore.insert(key)
        failedMore.remove(key)
        defer { loadingMore.remove(key) }
        do {
            let list = try await fetch(source, category: category, page: next)
            guard generations[key, default: 0] == generation else { return }
            pages[key]?.append(list)
        } catch where Task.isCancelled {
            // 不推进页码，返回后可以继续请求同一页。
        } catch {
            if generations[key, default: 0] == generation { failedMore.insert(key) }
        }
    }

    private func fetch(_ source: BookSource, category: ExploreCategory, page: Int) async throws -> [Book] {
        await BlockRequestGate.shared.acquire()
        let result: Result<[Book], any Error>
        do {
            try Task.checkCancellation()
            result = .success(try await SourceDiagnostics.explore(source: source, url: category.url, page: page))
        } catch {
            result = .failure(error)
        }
        await BlockRequestGate.shared.release()
        try Task.checkCancellation()
        return try result.get()
    }

    /// 下拉只刷新已加载或失败的分类；管理菜单可刷新全部实际展示的分类。
    func refreshAll(onlyLoaded: Bool = false) async {
        guard !refreshing else { return }
        refreshing = true
        defer { refreshing = false }
        var seen = Set<String>()
        let categories = boards.flatMap(\.loadCategories).filter { category in
            (!onlyLoaded || pages[category.key] != nil || failed.contains(category.key))
                && seen.insert(category.key).inserted
        }
        await withTaskGroup(of: Void.self) { group in
            for category in categories {
                group.addTask { await self.load(category, force: true) }
            }
        }
    }

    // MARK: - 板块配置

    func add(_ board: ExploreBoard) {
        boards.append(board)
        save()
    }

    func add(_ newBoards: [ExploreBoard]) {
        guard !newBoards.isEmpty else { return }
        // 编辑页的 @State 在重复呈现时可能保留上一份草稿（同一个 id）：
        // 追加前修掉重复 id，否则 ForEach 会把两张卡当成同一张只画一张。
        boards = ExploreBoardStore.uniqueIDs(boards + newBoards)
        save()
    }

    func update(_ board: ExploreBoard) {
        guard let index = boards.firstIndex(where: { $0.id == board.id }) else { return }
        boards[index] = board
        save()
    }

    func remove(id: String) {
        boards.removeAll { $0.id == id }
        save()
    }

    func remove(at offsets: IndexSet) {
        boards.remove(atOffsets: offsets)
        save()
    }

    func move(from offsets: IndexSet, to destination: Int) {
        boards.move(fromOffsets: offsets, toOffset: destination)
        save()
    }

    private func save() {
        ExploreBoardStore.save(boards)
    }
}
