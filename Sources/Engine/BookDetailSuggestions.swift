import Foundation

/// 只使用当前分类和用户已有书架，不发额外请求，不把同名书猜作衍生作品。
enum BookDetailSuggestions {
    static func tags(_ raw: String?) -> [String] {
        var seen = Set<String>()
        return (raw ?? "").components(separatedBy: CharacterSet(charactersIn: ",，、;；|｜/·\n\r\t"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func similar(to book: Book, categoryBooks: [Book], shelf: [Book], excluding: Set<String> = []) -> [Book] {
        let subject = subjects(book.kind)
        let original = SearchRanking.mergeKey(book)
        let mode = BookKind.infer(source: nil, book: book)
        var seen = excluding.union([book.id])
        var works: Set<String> = [original]
        var result: [Book] = []
        func collect(_ candidates: [Book], needsSharedTag: Bool) {
            for other in candidates {
                if result.count >= 12 { return }
                guard !other.id.isEmpty, !other.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                if let mode, let otherMode = BookKind.infer(source: nil, book: other), mode != otherMode { continue }
                if needsSharedTag && subject.isDisjoint(with: subjects(other.kind)) { continue }
                let name = SearchRanking.mergeKey(other)
                guard !seen.contains(other.id), !works.contains(name) else { continue }
                seen.insert(other.id)
                works.insert(name)
                result.append(other)
            }
        }
        collect(categoryBooks, needsSharedTag: false)
        if !subject.isEmpty { collect(shelf, needsSharedTag: true) }
        return result
    }

    private static func subjects(_ raw: String?) -> Set<String> {
        let generic: Set<String> = ["连载", "连载中", "已完结", "完结", "更新中", "全本", "免费", "付费", "小说", "漫画", "音频", "有声书", "本地"]
        return Set(tags(raw).map(SearchRanking.normalize).filter { !$0.isEmpty && !generic.contains($0) })
    }
}
