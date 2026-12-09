import SwiftUI

/// 普通封面横栏没有书名底条；书名仍作为原生无障碍标签。
struct ExploreCoverShelf: View {
    let books: [Book]
    let size: ExploreReferenceCover.Size
    var categoryBooks: [Book] = []

    var body: some View {
        ExploreRail(spacing: 15, trailing: 20, top: 4, bottom: 24) {
            ForEach(Array(books.enumerated()), id: \.offset) { _, book in
                ExploreCoverLink(book: book, size: size, categoryBooks: categoryBooks)
            }
        }
    }
}

struct ExploreCoverLink: View {
    let book: Book
    let size: ExploreReferenceCover.Size
    let categoryBooks: [Book]

    var body: some View {
        NavigationLink {
            BookDetailView(book: book, categoryBooks: categoryBooks)
        } label: {
            ExploreReferenceCover(book: book, size: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(ExplorePress())
        .accessibilityLabel(book.name)
    }
}

/// 一张 156×236 主封面，右侧每列上下两张 74×112，所有列共用一个横滑栏。
struct ExploreAsymmetricShelf<Tail: View>: View {
    let books: [Book]
    @ViewBuilder let tail: () -> Tail

    private struct Column: Identifiable {
        let top: Book
        let bottom: Book?
        var id: Book.ID { top.id }
    }

    private var columns: [Column] {
        stride(from: 1, to: books.count, by: 2).map { index in
            let next = index + 1
            return Column(top: books[index], bottom: books.indices.contains(next) ? books[next] : nil)
        }
    }

    var body: some View {
        if let first = books.first {
            ExploreRail(spacing: 12, trailing: 28, top: 6, bottom: 26) {
                ExploreCoverLink(book: first, size: .main, categoryBooks: books)
                ForEach(columns) { column in
                    VStack(alignment: .leading, spacing: 12) {
                        ExploreCoverLink(book: column.top, size: .mini, categoryBooks: books)
                        if let bottom = column.bottom {
                            ExploreCoverLink(book: bottom, size: .mini, categoryBooks: books)
                        }
                    }
                    // Each lazy child is one full-height column. An odd batch leaves
                    // only its trailing bottom slot open; an append fills it in place.
                    .frame(width: ExploreReferenceCover.Size.mini.width,
                           height: ExploreReferenceCover.Size.main.height, alignment: .topLeading)
                }
                tail()
            }
        }
    }
}

extension ExploreAsymmetricShelf where Tail == EmptyView {
    init(books: [Book]) { self.init(books: books) { EmptyView() } }
}

/// 参考页每一滑列展示三条；编号取整栏顺序而不是每列重新计数。
struct ExploreChartShelf: View {
    @Environment(\.colorScheme) private var scheme
    let books: [Book]
    var categoryBooks: [Book] = []

    var body: some View {
        let columns = ExploreShelfRows.groups(books, size: 3)
        let look = ExploreLook(isDark: scheme == .dark)
        ExploreRail(spacing: 18, trailing: 24, top: 4, bottom: 24) {
            ForEach(columns.indices, id: \.self) { column in
                VStack(alignment: .leading, spacing: 11) {
                    ForEach(Array(columns[column].enumerated()), id: \.offset) { row, book in
                        NavigationLink {
                            BookDetailView(book: book, categoryBooks: categoryBooks)
                        } label: {
                            ExploreChartEntry(book: book, rank: column * 3 + row + 1)
                        }
                        .buttonStyle(ExplorePress())
                        if row + 1 < columns[column].count {
                            Rectangle().fill(look.hairline).frame(height: 0.5)
                        }
                    }
                }
                .frame(width: 286, alignment: .leading)
            }
        }
    }
}

private struct ExploreChartEntry: View {
    @Environment(\.colorScheme) private var scheme
    let book: Book
    let rank: Int

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        let author = book.author.trimmingCharacters(in: .whitespacesAndNewlines)
        let meta = [book.kind, book.lastChapter].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 14) {
            ExploreReferenceCover(book: book, size: .chart)
            Text("\(rank)")
                .font(.system(size: 17, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(look.heading)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 2) {
                Text(book.name)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(look.title)
                    .lineLimit(1)
                if !author.isEmpty {
                    Text(author).font(.system(size: 12)).foregroundStyle(look.secondary).lineLimit(1)
                }
                if !meta.isEmpty {
                    Text(meta).font(.system(size: 11)).foregroundStyle(look.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: 75)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// 只负责把原顺序的书目分列，不排序或填造额外书籍。
enum ExploreShelfRows {
    static func groups<T>(_ items: [T], size: Int) -> [[T]] {
        guard size > 0 else { return [] }
        return stride(from: 0, to: items.count, by: size).map { start in
            Array(items[start..<min(start + size, items.count)])
        }
    }
}
