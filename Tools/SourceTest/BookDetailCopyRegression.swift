import Foundation

enum BookDetailCopyRegression {
    static func run(_ check: (Bool, String) -> Void) {
        let chapter = BookDetailCopy.chapterCaption("第１２章：回到海边")
        check(chapter.title == "第１２章" && chapter.subtitle == "回到海边", "详情：从真实章名拆出标题和副标题")
        let prologue = BookDetailCopy.chapterCaption("序曲 · 山间")
        check(prologue.title == "序曲 · 山间" && prologue.subtitle == nil, "详情：没有源编号就不编造章号")
        check(BookDetailCopy.authorKey("作者：佚名") == nil && BookDetailCopy.authorKey("作者: BEN") == "ben",
              "详情：作者匹配去前缀，排除匿名或未知作者")
        func book(_ id: String, _ name: String, _ author: String, _ kind: String) -> Book {
            Book(bookUrl: id, name: name, author: author, kind: kind, origin: "source.invalid")
        }
        let current = book("1", "书一", "林小叶", "奇幻、连载中")
        let sameAuthor = book("2", "书二", "作者：林小叶", "悬疑")
        let duplicate = book("3", "书一", "林小叶", "奇幻")
        let similar = book("4", "书四", "另一位", "奇幻;完结")
        let unrelated = book("5", "书五", "另一位", "都市、连载中")
        let lookupMatch = book("6", "书六", "林小叶", "悬疑")
        let lookupNoise = book("7", "书七", "另一位", "奇幻")
        let works = BookDetailCopy.works(for: current, candidates: [current, sameAuthor, duplicate, similar, unrelated],
                                         authorResults: [lookupMatch, lookupNoise])
        check(works.byAuthor.map(\.id) == ["2", "6"] && works.similar.map(\.id) == ["4"],
              "详情：同作者精确匹配，同类基于已知题材，去掉当前书和重复版本")
    }
}
