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

    private static func subjects(_ value: String?) -> Set<String> {
        let ignored = ["连载", "连载中", "更新中", "完结", "已完结", "全本", "全卷", "免费", "付费", "小说", "轻小说", "漫画", "有声书", "音频", "文本", "本地", "VIP"].map(normalize)
        return Set(tags(value).map(normalize).filter {
            !ignored.contains($0) && !$0.unicodeScalars.contains(where: { CharacterSet.decimalDigits.contains($0) })
        })
    }

    struct Works: Equatable {
        var byAuthor: [Book] = []
        var similar: [Book] = []
    }

    static func works(for current: Book, candidates: [Book], authorResults: [Book] = []) -> Works {
        func identity(_ book: Book) -> String { normalize(book.name) + "\u{1f}" + (authorKey(book.author) ?? "") }
        let author = authorKey(current.author)
        let currentTags = subjects(current.kind)
        var usedIDs: Set<String> = [current.id]
        var usedTitles: Set<String> = [identity(current)]
        var result = Works()
        for (index, candidate) in (candidates + authorResults).enumerated() {
            guard let URLKey = text(candidate.id), text(candidate.name) != nil,
                  !usedIDs.contains(URLKey), !usedTitles.contains(identity(candidate)) else { continue }
            if let author, authorKey(candidate.author) == author {
                guard result.byAuthor.count < 6 else { continue }
                result.byAuthor.append(candidate)
            } else if index < candidates.count && result.similar.count < 12,
                      !currentTags.isDisjoint(with: subjects(candidate.kind)) {
                result.similar.append(candidate)
            } else { continue }
            usedIDs.insert(URLKey)
            usedTitles.insert(identity(candidate))
            if result.byAuthor.count == 6 && result.similar.count == 12 { break }
        }
        return result
    }
}
