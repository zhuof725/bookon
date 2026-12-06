import Foundation

enum BookDetailSuggestionsRegression {
    static func run(_ check: (Bool, String) -> Void) {
        func book(_ id: String, _ name: String, _ kind: String?) -> Book {
            Book(bookUrl: "https://detail.invalid/\(id)", name: name, author: "作者", kind: kind,
                 origin: "https://detail.invalid")
        }
        let current = book("current", "风雪旅人", "奇幻、旅行、连载中")
        let sameTitle = book("other-source", "风雪旅人", "奇幻")
        let sameSection = book("section", "真正的专题书目", nil)
        let sharedTag = book("tags", "浪游的风", "奇幻,仙侠")
        let unrelated = book("unrelated", "不是同类", "科幻、连载中")
        let related = book("spinoff", "衍生作品", "奇幻")
        let results = BookDetailSuggestions.similar(to: current, categoryBooks: [current, sameTitle, sameSection],
           shelf: [sameSection, unrelated, sharedTag, related], excluding: [related.id])
        check(results.map(\.id) == [sameSection.id, sharedTag.id], "详情同类：按真实专题、书架共同标签排序并去重")
        check(BookDetailSuggestions.tags(" 奇幻/连载中、奇幻 ") == ["奇幻", "连载中"], "详情标签保留顺序并去重")
        check(BookDetailSuggestions.similar(to: unrelated, categoryBooks: [], shelf: [current]).isEmpty,
              "详情同类：不会按连载状态或使用虚构书目凑数")
    }
}
