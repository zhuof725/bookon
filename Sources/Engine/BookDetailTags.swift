import Foundation

/// 保留书源标签顺序；兼容书源返回的中英文标点和换行分隔符。
enum BookDetailTags {
    static func parse(_ raw: String?) -> [String] {
        var seen = Set<String>()
        return (raw ?? "").components(separatedBy: CharacterSet(charactersIn: ",，、;；|｜/·\n\r\t"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
