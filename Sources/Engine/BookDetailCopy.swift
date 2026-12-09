import Foundation

/// 只拆分确实存在的书源文本，不补造卷、章号、连载状态或书目。
enum BookDetailCopy {
    static func text(_ value: String?) -> String? {
        guard let text = value?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }

    static func tags(_ value: String?) -> [String] {
        var seen = Set<String>()
        return (value ?? "").components(separatedBy: CharacterSet(charactersIn: ",，、;；|｜/·\n\r\t"))
            .compactMap { text($0) }.filter { seen.insert(normalize($0)).inserted }
    }

    static func chapterCaption(_ raw: String) -> (title: String, subtitle: String?) {
        let title = text(raw) ?? raw
        let pattern = #"^第\s*[0-9０-９零〇一二两三四五六七八九十百千万]+\s*[章话話回卷节節集篇]"#
        guard let head = title.range(of: pattern, options: .regularExpression) else { return (title, nil) }
        let rest = title[head.upperBound...].trimmingCharacters(in:
            .whitespacesAndNewlines.union(CharacterSet(charactersIn: "·：:、.．-—")))
        return (String(title[head]), text(rest))
    }

    static func authorKey(_ value: String?) -> String? {
        guard let author = text(value) else { return nil }
        let stripped = author.replacingOccurrences(of: #"^作者\s*[:：]\s*"#, with: "", options: .regularExpression)
        let key = normalize(stripped)
        return ["", "未知", "作者未知", "未知作者", "佚名", "匿名", "暂无", "unknown"].contains(key) ? nil : key
    }

    static func authorQuery(_ value: String) -> String? {
        guard authorKey(value) != nil else { return nil }
        return text(value)?.replacingOccurrences(of: #"^作者\s*[:：]\s*"#, with: "", options: .regularExpression)
    }

    private static func normalize(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .widthInsensitive], locale: nil)
            .components(separatedBy: .whitespacesAndNewlines).joined()
    }

    struct Works: Equatable {
        var byAuthor: [Book] = []
        var similar: [Book] = []
    }

    /// 同类只取当前书实际所在的分类书单；书架和作者搜索只参与同作者匹配。
    static func works(for current: Book, categoryBooks: [Book], shelfBooks: [Book], authorResults: [Book] = []) -> Works {
        let category = categoryBooks.contains(where: { $0.id == current.id && $0.origin == current.origin })
            ? categoryBooks : []
        func identity(_ book: Book) -> String { normalize(book.name) + "\u{1f}" + (authorKey(book.author) ?? "") }
        var usedIDs: Set<String> = [text(current.id) ?? current.id]
        var usedTitles: Set<String> = [identity(current)]

        func take(_ candidates: [Book], limit: Int, matching matches: (Book) -> Bool = { _ in true }) -> [Book] {
            var works: [Book] = []
            for candidate in candidates {
                guard let id = text(candidate.id), text(candidate.name) != nil, !usedIDs.contains(id),
                      matches(candidate), usedTitles.insert(identity(candidate)).inserted else { continue }
                usedIDs.insert(id)
                works.append(candidate)
                if works.count == limit { break }
            }
            return works
        }

        // 同作者先占位，让同一本书不会在两个栏重复；各栏保留输入顺序。
        let byAuthor: [Book]
        if let author = authorKey(current.author) {
            byAuthor = take(category + shelfBooks + authorResults, limit: 6) { authorKey($0.author) == author }
        } else {
            byAuthor = []
        }
        return Works(byAuthor: byAuthor, similar: take(category, limit: 12))
    }
}
