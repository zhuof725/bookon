import Foundation

enum BookDetailCopyRegression {
    static func run(_ check: (Bool, String) -> Void) {
        let chapter = BookDetailCopy.chapterCaption("第１２章：回到海边")
        check(chapter.title == "第１２章" && chapter.subtitle == "回到海边", "详情：从真实章名拆出标题和副标题")
        let prologue = BookDetailCopy.chapterCaption("序曲 · 山间")
        check(prologue.title == "序曲 · 山间" && prologue.subtitle == nil, "详情：没有源编号就不编造章号")
        check(BookDetailCopy.authorKey("作者：佚名") == nil && BookDetailCopy.authorKey("作者: BEN") == "ben",
              "详情：作者匹配去前缀，排除匿名或未知作者")
        func book(_ id: String, _ name: String, _ author: String, _ kind: String? = nil) -> Book {
            Book(bookUrl: id, name: name, author: author, kind: kind, origin: "source.invalid")
        }
        let current = book("1", "书一", "林小叶", "奇幻、连载中")
        let categoryAuthor = book("2", "书二", "作者：林小叶", "悬疑")
        let currentDuplicate = book("3", "书一", "林小叶", "奇幻")
        let differentKind = book("9", "书九", "另一位", "都市")
        let missingKind = book("4", "书四", "另一位")
        let categoryDuplicate = book("10", "书九", "另一位", "奇幻")
        let shelfTagMatch = book("5", "书五", "另一位", "奇幻")
        let shelfAuthor = book("8", "书八", "林小叶")
        let lookupMatch = book("6", "书六", "林小叶", "悬疑")
        let lookupNoise = book("7", "书七", "林小叶子", "奇幻")
        let category = [differentKind, current, categoryAuthor, currentDuplicate, categoryDuplicate, missingKind, differentKind]
        let shelf = [shelfTagMatch, shelfAuthor]
        let lookup = [lookupMatch, lookupNoise]

        let works = BookDetailCopy.works(for: current, categoryBooks: category, shelfBooks: shelf, authorResults: lookup)
        check(works.similar.map(\.id) == ["9", "4"],
              "详情：同类按真实分类原顺序，允许不同或缺失标签，排除当前书、重复书及同标签书架书")
        check(works.byAuthor.map(\.id) == ["2", "8", "6"],
              "详情：同作者依次取分类、书架和精确作者搜索，不在同类栏重复")

        let noContext = BookDetailCopy.works(for: current, categoryBooks: [], shelfBooks: shelf, authorResults: lookup)
        check(noContext.similar.isEmpty && noContext.byAuthor.map(\.id) == ["8", "6"],
              "详情：没有分类上下文不显示同类，仍可用书架和精确作者搜索")

        var switchedSource = current
        switchedSource.origin = "other.invalid"
        let staleContext = BookDetailCopy.works(for: switchedSource, categoryBooks: category,
                                                shelfBooks: shelf, authorResults: lookup)
        check(staleContext.similar.isEmpty && staleContext.byAuthor.map(\.id) == ["8", "6"],
              "详情：换源后不能用另一书源同地址的分类上下文")
    }
}
