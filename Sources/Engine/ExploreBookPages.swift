import Foundation

/// 一个探索分类的内存分页状态。只有第一页进入发现缓存，避免其它页面读到拼接后的结果。
struct ExploreBookPages {
    private(set) var books: [Book]
    private(set) var nextPage: Int?
    private var known: Set<String>

    init(firstPage: [Book], supportsPagination: Bool) {
        var seen = Set<String>()
        let unique = firstPage.filter { seen.insert($0.id).inserted }
        books = unique
        known = seen
        nextPage = supportsPagination && !unique.isEmpty ? 2 : nil
    }

    mutating func append(_ page: [Book]) {
        guard let nextPage else { return }
        var fresh: [Book] = []
        for book in page where known.insert(book.id).inserted { fresh.append(book) }
        // 有些书源到末页后会重复末页（或把越界页重定向到首屏）。
        guard !fresh.isEmpty else { self.nextPage = nil; return }
        books.append(contentsOf: fresh)
        self.nextPage = nextPage + 1
    }
}
