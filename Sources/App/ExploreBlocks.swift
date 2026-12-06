import SwiftUI

/// 探索模块卡片：所有书目只来自用户配置的现有书源。
struct ExploreBoardCard: View {
    @ThemePalette private var palette
    @ObservedObject var store: ExploreStore
    let board: ExploreBoard
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    private var categories: [ExploreCategory] { board.displayedCategories }
    private var activeCategory: ExploreCategory? { board.layout == .genreStack ? nil : categories.first }
    private var visibleBooks: [Book] {
        guard let activeCategory else { return [] }
        return store.books(for: activeCategory) ?? []
    }
    private var isLoading: Bool {
        guard let activeCategory else { return false }
        return store.isLoading(activeCategory) || store.isIdle(activeCategory)
    }
    private var hasFailed: Bool {
        guard let activeCategory else { return false }
        return store.hasFailed(activeCategory)
    }

    var body: some View {
        ExploreCard {
            header
            if board.layout == .genreStack { genreStackContent } else { content }
        }
        .task(id: activeCategory?.key) {
            guard let activeCategory else { return }
            await store.load(activeCategory)
        }
        .contextMenu {
            if let onEdit { Button { onEdit() } label: { Label("编辑板块", systemImage: "slider.horizontal.3") } }
            if let onDelete { Button(role: .destructive) { onDelete() } label: { Label("删除板块", systemImage: "trash") } }
        }
        .accessibilityIdentifier("explore.board.\(board.id)")
    }

    @ViewBuilder private var header: some View {
        ExploreCardHeader(title: board.displayTitle,
                          subtitle: board.layout.usesSubtitle ? board.displaySubtitle : nil,
                          more: board.layout == .genreStack ? nil : board.moreCategory)
    }

    @ViewBuilder private var content: some View {
        if categories.isEmpty {
            emptyBoard
        } else if hasFailed {
            ExploreStateRow(loading: false, failed: true, onRetry: retry)
        } else if visibleBooks.isEmpty {
            ExploreStateRow(loading: isLoading, failed: false)
        } else {
            switch board.layout {
            case .editorial: editorialLayout
            case .compactRow: compactRowLayout
            case .bookCarousel: bookCarouselLayout
            case .asymmetricShelf: asymmetricShelfLayout
            case .chart: chartLayout
            case .genreStack: EmptyView()
            }
        }
    }

    private var emptyBoard: some View {
        Text("这个板块还没有选分类。长按卡片可以编辑。")
            .appFont(.footnote).foregroundStyle(palette.secondary).padding(.vertical, 6)
    }

    private var genreStackContent: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            if categories.isEmpty { emptyBoard }
            ForEach(categories) { category in
                let list = store.books(for: category) ?? []
                VStack(alignment: .leading, spacing: 9) {
                    HStack {
                        Text(category.title).appFont(.system(size: 17, weight: .bold))
                            .foregroundStyle(palette.primary).lineLimit(1)
                        Spacer(minLength: 6)
                        if let source = AppStore.shared.source(for: category.sourceURL) {
                            NavigationLink {
                                DiscoverBooksView(source: source, kindTitle: category.title, kindUrl: category.url)
                            } label: {
                                HStack(spacing: 3) {
                                    Text("更多").appFont(.system(size: 12))
                                    Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                                }.foregroundStyle(palette.secondary)
                            }.buttonStyle(.plain)
                        }
                    }
                    Group {
                        if store.hasFailed(category) {
                            ExploreStateRow(loading: false, failed: true) {
                                Task { await store.load(category, force: true) }
                            }
                        } else if list.isEmpty {
                            ExploreStateRow(loading: store.isLoading(category) || store.isIdle(category), failed: false)
                        } else {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 11) {
                                    ForEach(list.prefix(board.count)) { book in
                                        ExploreBookLink(book: book) {
                                            ExploreCompactTile(book: book, width: 76, coverHeight: 108)
                                        }
                                    }
                                }.padding(.horizontal, 1).padding(.vertical, 2)
                            }
                        }
                    }
                }
                .task(id: category.key) { await store.load(category) }
            }
        }
    }

    private var compactRowLayout: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 11) {
                ForEach(visibleBooks.prefix(board.count)) { book in
                    ExploreBookLink(book: book) { ExploreCompactTile(book: book, width: 68, coverHeight: 96) }
                }
            }
        }
    }

    private var bookCarouselLayout: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                ForEach(visibleBooks.prefix(board.count)) { book in
                    ExploreBookLink(book: book) {
                        ExploreCompactTile(book: book, width: 112, coverHeight: 158, showAuthor: true)
                    }
                }
            }
        }
    }

    private var editorialLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let first = visibleBooks.first {
                ExploreBookLink(book: first) { ExploreEditorialFeature(book: first, fallbackTags: board.tags) }
                let rest = Array(visibleBooks.dropFirst().prefix(max(board.count - 1, 0)))
                if !rest.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 11) {
                            ForEach(rest) { book in
                                ExploreBookLink(book: book) { ExploreCompactTile(book: book, width: 62, coverHeight: 88) }
                            }
                        }
                    }
                }
            }
        }
    }

    private var asymmetricShelfLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let first = visibleBooks.first {
                ExploreBookLink(book: first) { ExploreEditorialFeature(book: first, fallbackTags: board.tags) }
            }
            let rest = Array(visibleBooks.dropFirst().prefix(max(board.count - 1, 0)))
            if !rest.isEmpty {
                LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 12) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, book in
                        ExploreBookLink(book: book) {
                            ExploreCoverRow(book: book, rank: index + 2, coverWidth: 46,
                                            coverHeight: 62, titleSize: 12, tags: board.tags)
                        }
                    }
                }
            }
        }
    }

    private var chartLayout: some View {
        VStack(spacing: 10) {
            ForEach(Array(visibleBooks.prefix(board.count).enumerated()), id: \.element.id) { index, book in
                ExploreBookLink(book: book) {
                    HStack(alignment: .center, spacing: 10) {
                        ExploreRankBadge(rank: index + 1, size: 25)
                        ExploreCover(book: book).frame(width: 42, height: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(book.name).appFont(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.primary).lineLimit(1)
                            if let intro = ExploreBookText.intro(book) {
                                Text(intro).appFont(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1)
                            }
                            if let kind = ExploreBookText.kind(book) {
                                Text(kind).appFont(.system(size: 10.5)).foregroundStyle(palette.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if index < min(visibleBooks.count, board.count) - 1 {
                    Divider().overlay(palette.border.opacity(0.4))
                }
            }
        }
    }

    private func retry() {
        guard let activeCategory else { return }
        Task { await store.load(activeCategory, force: true) }
    }

    private var twoColumns: [GridItem] {
        [GridItem(.flexible(), spacing: 14, alignment: .topLeading),
         GridItem(.flexible(), spacing: 14, alignment: .topLeading)]
    }
}

// MARK: - 行 / 卡

struct ExploreCompactTile: View {
    @ThemePalette private var palette
    let book: Book
    let width: CGFloat
    let coverHeight: CGFloat
    var showAuthor = false
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ExploreCover(book: book).frame(width: width, height: coverHeight)
            Text(book.name).appFont(.system(size: width < 75 ? 11 : 12, weight: .medium))
                .foregroundStyle(palette.primary).lineLimit(2).frame(width: width, alignment: .leading)
            if showAuthor {
                Text(book.author.isEmpty ? "未知作者" : book.author).appFont(.system(size: 10.5))
                    .foregroundStyle(palette.secondary).lineLimit(1).frame(width: width, alignment: .leading)
            }
        }
        .contentShape(Rectangle())
    }
}

/// 大幅编辑精选卡，含主封面、标题、简介与标签。
struct ExploreEditorialFeature: View {
    @ThemePalette private var palette
    let book: Book
    let fallbackTags: [String]
    var compact = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ExploreCover(book: book)
                .frame(width: compact ? 92 : 104, height: compact ? 126 : 142)
            VStack(alignment: .leading, spacing: 6) {
                Text(book.name)
                    .appFont(.system(size: compact ? 15 : 17, weight: .bold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(2)
                if !book.author.isEmpty {
                    Text(book.author)
                        .appFont(.system(size: 11.5))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                if let intro = ExploreBookText.intro(book) {
                    Text(intro)
                        .appFont(.system(size: 11.5))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(compact ? 3 : 4)
                        .multilineTextAlignment(.leading)
                }
                if let meta = ExploreBookText.meta(book) {
                    Text(meta)
                        .appFont(.system(size: 10.5))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(1)
                }
                if !fallbackTags.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(Array(fallbackTags.prefix(2).enumerated()), id: \.offset) { index, tag in
                            ExploreTagPill(text: tag, kind: index == 0 ? .warm : .plain)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}

/// 主推书单下方的双列小卡：封面、序号、书名、手动标签和简介。
struct ExploreCoverRow: View {
    @ThemePalette private var palette
    let book: Book
    let rank: Int?
    let coverWidth: CGFloat
    let coverHeight: CGFloat
    let titleSize: CGFloat
    let tags: [String]

    var body: some View {
        HStack(alignment: .top, spacing: 9) {
            ExploreCover(book: book)
                .frame(width: coverWidth, height: coverHeight)
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    if let rank {
                        ExploreRankNumber(rank: rank)
                    }
                    Text(book.name)
                        .appFont(.system(size: titleSize, weight: .semibold))
                        .foregroundStyle(palette.primary)
                        .lineLimit(1)
                }
                HStack(alignment: .top, spacing: 5) {
                    if let tag = tags.first {
                        ExploreTagPill(text: tag, kind: .hot)
                            .fixedSize()
                    }
                    if let intro = ExploreBookText.intro(book) {
                        Text(intro)
                            .appFont(.system(size: 11.5))
                            .foregroundStyle(palette.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(height: max(coverHeight, 66), alignment: .top)
        .contentShape(Rectangle())
    }
}
