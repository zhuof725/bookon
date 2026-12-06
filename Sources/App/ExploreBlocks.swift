import SwiftUI

/// 「探索」页的一张板块卡片：按配置的版式，把书源分类的书单排成参考图的样式。
struct ExploreBoardCard: View {
    @ThemePalette private var palette
    @ObservedObject var store: ExploreStore
    let board: ExploreBoard
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil
    /// 外部（AI 生成推荐语）变化时递增，让卡片重新读取 ExploreMetaStore。
    var metaVersion: Int = 0

    @State private var tab = 0
    @State private var aiBusy = false
    @State private var aiMessage: String?
    @State private var metaTick = 0

    private var categories: [ExploreCategory] { board.visibleCategories }
    private var activeTab: Int {
        guard !categories.isEmpty else { return 0 }
        return min(max(tab, 0), categories.count - 1)
    }

    private var loadKey: String {
        board.layout == .genreStack
            ? categories.map(\.key).joined(separator: "\u{1E}")
            : (activeCategory?.key ?? "")
    }

    /// 当前正在看的分类：带标签的版式跟随选中标签，其余用第一个分类。
    private var activeCategory: ExploreCategory? {
        guard !categories.isEmpty else { return nil }
        if board.layout.supportsTabs { return categories[activeTab] }
        return categories.first
    }

    private var books: [Book] {
        // AI 推荐板块把书直接挂在板块上，不依赖分类加载。
        if let pinned = board.pinnedBooks, !pinned.isEmpty { return pinned }
        guard let activeCategory else { return [] }
        return store.books(for: activeCategory) ?? []
    }

    private var visibleBooks: [Book] { board.visibleBooks(books) }

    private var isLoading: Bool {
        guard let activeCategory else { return false }
        return store.isLoading(activeCategory) || store.isIdle(activeCategory)
    }

    private var hasFailed: Bool {
        guard let activeCategory else { return false }
        return store.hasFailed(activeCategory)
    }

    var body: some View {
        Group {
            if board.layout == .forYou {
                forYouLayout
            } else if board.layout == .genreStack {
                ExploreCard {
                    header
                    genreStackContent
                }
            } else {
                ExploreCard {
                    header
                    content
                }
            }
        }
        .task(id: loadKey) {
            // 直接挂书的板块不需要按分类拉取。
            if let pinned = board.pinnedBooks, !pinned.isEmpty { return }
            if board.layout == .genreStack { return }
            guard let activeCategory else { return }
            await store.load(activeCategory)
        }
        .contextMenu {
            Button { generateRecommendations() } label: {
                Label(aiBusy ? "正在生成…" : "AI 生成推荐语", systemImage: "sparkles")
            }
            .disabled(aiBusy || visibleBooks.isEmpty)
            if let onEdit {
                Button { onEdit() } label: { Label("编辑板块", systemImage: "slider.horizontal.3") }
            }
            if let onDelete {
                Button(role: .destructive) { onDelete() } label: { Label("删除板块", systemImage: "trash") }
            }
        }
        .id(metaTick)
        .overlay(alignment: .top) {
            if aiBusy {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("正在生成推荐语…").appFont(.footnote)
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background { AppGlassSurface(shape: Capsule(), tint: palette.surface, tintOpacity: 0.55) }
                .padding(.top, 6)
                .accessibilityIdentifier("explore.ai.busy")
            }
        }
        .alert("AI 推荐语", isPresented: Binding(get: { aiMessage != nil }, set: { if !$0 { aiMessage = nil } })) {
            Button("好", role: .cancel) { aiMessage = nil }
        } message: {
            Text(aiMessage ?? "")
        }
        .accessibilityIdentifier("explore.board.\(board.id)")
    }

    // MARK: - 页头

    /// AI 生成的板块在标题前显示星芒，和手工配置的板块区分开。
    private var isAIBoard: Bool { board.id == AIExplorePicks.boardID }

    @ViewBuilder private var header: some View {
        switch board.layout {
        case .bestseller, .coverGrid, .compactRow, .bookCarousel, .chart:
            ExploreCardHeader(title: board.displayTitle, more: board.moreCategory,
                              aiGenerated: isAIBoard)
        case .editorial, .asymmetricShelf:
            ExploreCardHeader(title: board.displayTitle,
                              subtitle: board.displaySubtitle,
                              more: board.moreCategory,
                              aiGenerated: isAIBoard)
        case .genreStack:
            ExploreCardHeader(title: board.displayTitle, aiGenerated: isAIBoard)
        case .rankColumns, .categoryFeed:
            VStack(alignment: .leading, spacing: 10) {
                // 默认让第一个分类当标题（参考图那样）；用户改了名字就把名字显示在标签上方。
                if !board.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ExploreCardHeader(title: board.displayTitle, aiGenerated: isAIBoard)
                }
                ExploreTabHeader(titles: categories.map(\.title),
                                 selection: activeTab,
                                 more: activeCategory) { index in
                    tab = index
                }
            }
        case .newBookRank:
            VStack(alignment: .leading, spacing: 12) {
                ExploreCardHeader(title: board.displayTitle,
                                  subtitle: board.displaySubtitle,
                                  more: activeCategory,
                                  aiGenerated: isAIBoard)
                chipRow
            }
        case .forYou:
            EmptyView()
        }
    }

    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                    ExploreChip(text: category.title, selected: index == activeTab) {
                        tab = index
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - 内容

    @ViewBuilder private var content: some View {
        if categories.isEmpty {
            Text("这个板块还没有选分类。长按卡片可以编辑。")
                .appFont(.footnote)
                .foregroundStyle(palette.secondary)
                .padding(.vertical, 6)
        } else if hasFailed {
            ExploreStateRow(loading: false, failed: true, onRetry: retry)
        } else if visibleBooks.isEmpty {
            ExploreStateRow(loading: isLoading, failed: false)
        } else {
            switch board.layout {
            case .bestseller:
                bestsellerList
            case .coverGrid:
                coverGrid
            case .rankColumns:
                rankColumns
            case .newBookRank:
                newBookList
            case .categoryFeed:
                categoryFeedList
            case .editorial:
                editorialLayout
            case .compactRow:
                compactRowLayout
            case .bookCarousel:
                bookCarouselLayout
            case .asymmetricShelf:
                asymmetricShelfLayout
            case .chart:
                chartLayout
            case .genreStack, .forYou:
                EmptyView()
            }
        }
    }

    private var genreStackContent: some View {
        LazyVStack(alignment: .leading, spacing: 18) {
            if categories.isEmpty {
                Text("这个板块还没有选分类。长按卡片可以编辑。")
                    .appFont(.footnote).foregroundStyle(palette.secondary)
            } else {
                ForEach(categories) { category in
                    let list = board.visibleBooks(store.books(for: category) ?? [])
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(category.title)
                                .appFont(.system(size: 17, weight: .bold))
                                .foregroundStyle(palette.primary)
                                .lineLimit(1)
                            Spacer(minLength: 6)
                            if let source = AppStore.shared.source(for: category.sourceURL) {
                                NavigationLink {
                                    DiscoverBooksView(source: source, kindTitle: category.title, kindUrl: category.url)
                                } label: {
                                    HStack(spacing: 3) {
                                        Text("更多").appFont(.system(size: 12))
                                        Image(systemName: "chevron.right").font(.system(size: 9, weight: .semibold))
                                    }
                                    .foregroundStyle(palette.secondary)
                                }
                                .buttonStyle(.plain)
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
                                    }
                                    .padding(.horizontal, 1)
                                    .padding(.vertical, 2)
                                }
                            }
                        }
                    }
                    .task(id: category.key) {
                        if let pinned = board.pinnedBooks, !pinned.isEmpty { return }
                        await store.load(category)
                    }
                }
            }
        }
    }

    /// 按类别数量生成高密度小封面列表。
    private var compactRowLayout: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 11) {
                ForEach(visibleBooks.prefix(board.count)) { book in
                    ExploreBookLink(book: book) {
                        ExploreCompactTile(book: book, width: 68, coverHeight: 96)
                    }
                }
            }
        }
    }

    /// 横向滚动的大封面书目。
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

    /// 编辑精选：一张大图主推 + 后续横向小封面。
    private var editorialLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let first = visibleBooks.first {
                ExploreBookLink(book: first) {
                    ExploreEditorialFeature(book: first, fallbackTags: board.tags)
                }
                let rest = Array(visibleBooks.dropFirst().prefix(max(board.count - 1, 0)))
                if !rest.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 11) {
                            ForEach(rest) { book in
                                ExploreBookLink(book: book) {
                                    ExploreCompactTile(book: book, width: 62, coverHeight: 88)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// 一张横跨卡片宽度的主推大卡 + 下方双列精选榜单。
    private var asymmetricShelfLayout: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let first = visibleBooks.first {
                ExploreBookLink(book: first) {
                    ExploreEditorialFeature(book: first, fallbackTags: board.tags)
                }
            }
            let rest = Array(visibleBooks.dropFirst().prefix(max(board.count - 1, 0)))
            if !rest.isEmpty {
                LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 12) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, book in
                        ExploreBookLink(book: book) {
                            ExploreCoverRow(book: book,
                                            rank: index + 2,
                                            coverWidth: 46,
                                            coverHeight: 62,
                                            titleSize: 12,
                                            tags: board.tags)
                        }
                    }
                }
            }
        }
    }

    /// 榜单版式：编号、封面与简介组成的纵向排行榜。
    private var chartLayout: some View {
        VStack(spacing: 10) {
            ForEach(Array(visibleBooks.prefix(board.count).enumerated()), id: \.element.id) { index, book in
                ExploreBookLink(book: book) {
                    HStack(alignment: .center, spacing: 10) {
                        ExploreRankBadge(rank: index + 1, size: 25)
                        ExploreCover(book: book).frame(width: 42, height: 56)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(book.name)
                                .appFont(.system(size: 14, weight: .semibold))
                                .foregroundStyle(palette.primary)
                                .lineLimit(1)
                            if let intro = ExploreBookText.intro(book) {
                                Text(intro).appFont(.system(size: 11))
                                    .foregroundStyle(palette.secondary).lineLimit(1)
                            }
                            if let kind = ExploreBookText.kind(book) {
                                Text(kind).appFont(.system(size: 10.5))
                                    .foregroundStyle(palette.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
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

    // MARK: - 畅销精选

    private var bestsellerList: some View {
        VStack(spacing: 18) {
            ForEach(Array(visibleBooks.prefix(board.count).enumerated()), id: \.element.id) { _, book in
                ExploreBookLink(book: book) {
                    ExploreBestsellerRow(book: book, fallbackTags: board.tags)
                }
            }
        }
    }

    // MARK: - 品质好书

    private var coverGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .topLeading), count: 4),
                  alignment: .leading, spacing: 14) {
            ForEach(visibleBooks.prefix(board.count)) { book in
                ExploreBookLink(book: book) {
                    VStack(alignment: .leading, spacing: 6) {
                        Color.clear
                            .aspectRatio(3.0 / 4.0, contentMode: .fit)
                            .overlay { ExploreCover(book: book) }
                            .frame(maxWidth: .infinity)
                        Text(book.name)
                            .appFont(.system(size: 12.5, weight: .medium))
                            .foregroundStyle(palette.primary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if let kind = ExploreBookText.kind(book) {
                            Text(kind)
                                .appFont(.system(size: 10.5))
                                .foregroundStyle(palette.secondary)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
    }

    // MARK: - 双列榜单

    private var rankColumns: some View {
        LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 16) {
            ForEach(Array(visibleBooks.prefix(board.count).enumerated()), id: \.element.id) { index, book in
                ExploreBookLink(book: book) {
                    HStack(alignment: .top, spacing: 8) {
                        ExploreRankBadge(rank: index + 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(book.name)
                                .appFont(.system(size: 16, weight: .semibold))
                                .foregroundStyle(palette.primary)
                                .lineLimit(1)
                            if let intro = ExploreBookText.intro(book) {
                                Text(intro)
                                    .appFont(.system(size: 11.5))
                                    .foregroundStyle(palette.secondary)
                                    .lineLimit(1)
                                    .multilineTextAlignment(.leading)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    // MARK: - 新书榜

    private var newBookList: some View {
        LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 18) {
            ForEach(Array(visibleBooks.prefix(board.count).enumerated()), id: \.element.id) { index, book in
                ExploreBookLink(book: book) {
                    ExploreCoverRow(book: book,
                                    rank: index + 1,
                                    coverWidth: 56,
                                    coverHeight: 74,
                                    titleSize: 15.5,
                                    tags: board.tags)
                }
            }
        }
    }

    // MARK: - 分类推荐

    private var categoryFeedList: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(board.displaySubtitle ?? "根据你感兴趣的分类推荐")
                .appFont(.system(size: 12.5))
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(palette.selection.opacity(0.5))
                }
            LazyVGrid(columns: twoColumns, alignment: .leading, spacing: 18) {
                ForEach(visibleBooks.prefix(board.count)) { book in
                    ExploreBookLink(book: book) {
                        ExploreCoverRow(book: book,
                                        rank: nil,
                                        coverWidth: 60,
                                        coverHeight: 80,
                                        titleSize: 15.5,
                                        tags: board.tags)
                    }
                }
            }
        }
    }

    // MARK: - 猜你喜欢

    private var forYouLayout: some View {
        VStack(alignment: .leading, spacing: 14) {
            ExploreCenteredTitle(title: board.displayTitle)
            if let subtitle = board.displaySubtitle {
                Text(subtitle)
                    .appFont(.system(size: 12.5))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
            }
            if categories.isEmpty && (board.pinnedBooks ?? []).isEmpty {
                Text("这个板块还没有选分类。长按标题可以编辑。")
                    .appFont(.footnote)
                    .foregroundStyle(palette.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else if hasFailed {
                ExploreStateRow(loading: false, failed: true, onRetry: retry)
            } else if visibleBooks.isEmpty {
                ExploreStateRow(loading: isLoading, failed: false)
            } else {
                ForEach(visibleBooks.prefix(board.count)) { book in
                    ExploreForYouCard(book: book,
                                      reason: ExploreBookText.reason(book),
                                      tags: ExploreBookText.tags(book, fallback: board.tags)) {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            store.hide(bookURL: book.bookUrl, in: board.id)
                        }
                    }
                }
            }
        }
    }

    /// 用已配置的 AI 服务给当前板块的书生成标签与推荐语。
    private func generateRecommendations() {
        let ai = AIServiceStore.shared
        guard let config = ai.activeConfig,
              let provider = AICatalog.provider(for: config),
              let key = ai.apiKey(for: config.id) else {
            aiMessage = "先在「我的 → AI 提供商」配置并启用一个服务。"
            return
        }
        let targets = Array(visibleBooks.prefix(AIRecommender.maxBooks))
        guard !targets.isEmpty else { return }

        aiBusy = true
        Task {
            do {
                let count = try await AIRecommender.generate(books: targets, provider: provider,
                                                             config: config, apiKey: key)
                metaTick += 1
                aiMessage = "已为 \(count) 本书生成推荐语。"
            } catch {
                aiMessage = error.localizedDescription
            }
            aiBusy = false
        }
    }

    private var twoColumns: [GridItem] {
        [GridItem(.flexible(), spacing: 14, alignment: .topLeading),
         GridItem(.flexible(), spacing: 14, alignment: .topLeading)]
    }
}

// MARK: - 行 / 卡

/// 小封面横向书架卡片，供题材分组、紧凑书架和编辑精选复用。
struct ExploreCompactTile: View {
    @ThemePalette private var palette
    let book: Book
    let width: CGFloat
    let coverHeight: CGFloat
    var showAuthor = false

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            ExploreCover(book: book)
                .frame(width: width, height: coverHeight)
            Text(book.name)
                .appFont(.system(size: width < 75 ? 11 : 12, weight: .medium))
                .foregroundStyle(palette.primary)
                .lineLimit(2)
                .frame(width: width, alignment: .leading)
            if showAuthor {
                Text(book.author.isEmpty ? "未知作者" : book.author)
                    .appFont(.system(size: 10.5))
                    .foregroundStyle(palette.secondary)
                    .lineLimit(1)
                    .frame(width: width, alignment: .leading)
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
                let tags = ExploreBookText.tags(book, fallback: fallbackTags)
                if !tags.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(Array(tags.prefix(2).enumerated()), id: \.offset) { index, tag in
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

/// 主推侧列中的紧凑榜单行。
struct ExploreRankedMiniRow: View {
    @ThemePalette private var palette
    let book: Book
    let rank: Int

    var body: some View {
        HStack(alignment: .top, spacing: 7) {
            ExploreRankNumber(rank: rank)
            ExploreCover(book: book).frame(width: 42, height: 58)
            Text(book.name)
                .appFont(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.primary)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }
}

/// 畅销精选的一行：大封面 + 书名 + 两行简介 + 分类字数与标签。
struct ExploreBestsellerRow: View {
    @ThemePalette private var palette
    let book: Book
    let fallbackTags: [String]

    private var tags: [String] { ExploreBookText.tags(book, fallback: fallbackTags) }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ExploreCover(book: book)
                .frame(width: 76, height: 100)
            VStack(alignment: .leading, spacing: 6) {
                Text(book.name)
                    .appFont(.system(size: 17.5, weight: .semibold))
                    .foregroundStyle(palette.primary)
                    .lineLimit(1)
                if let intro = ExploreBookText.intro(book) {
                    Text(intro)
                        .appFont(.system(size: 12.5))
                        .foregroundStyle(palette.secondary)
                        .lineLimit(2)
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 5) {
                        metaText
                        Spacer(minLength: 6)
                        tagPills
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        metaText
                        tagPills
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private var metaText: some View {
        if let meta = ExploreBookText.meta(book) {
            Text(meta)
                .appFont(.system(size: 11.5))
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
        }
    }

    private var tagPills: some View {
        HStack(spacing: 5) {
            ForEach(Array(tags.prefix(3).enumerated()), id: \.offset) { index, tag in
                ExploreTagPill(text: tag, kind: index == 0 ? .warm : .plain)
            }
        }
    }
}

/// 带封面的双列行（新书榜 / 分类推荐）：可选的序号 + 书名 + 徽标 + 两行简介。
struct ExploreCoverRow: View {
    @ThemePalette private var palette
    let book: Book
    let rank: Int?
    let coverWidth: CGFloat
    let coverHeight: CGFloat
    let titleSize: CGFloat
    let tags: [String]

    private var bookTags: [String] { ExploreBookText.tags(book, fallback: tags) }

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
                    if let tag = bookTags.first {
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

/// 猜你喜欢的一张卡：推荐理由 + 书目 + 关闭按钮。
struct ExploreForYouCard: View {
    @ThemePalette private var palette
    let book: Book
    let reason: String
    let tags: [String]
    var onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                ExploreReasonText(reason: reason, size: 13.5)
                Spacer(minLength: 6)
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(palette.secondary)
                        .frame(width: 22, height: 22)
                        .background { Circle().fill(palette.selection.opacity(0.55)) }
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("不感兴趣")
            }
            ExploreBookLink(book: book) {
                HStack(alignment: .top, spacing: 12) {
                    ExploreCover(book: book)
                        .frame(width: 78, height: 100)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(book.name)
                            .appFont(.system(size: 17, weight: .semibold))
                            .foregroundStyle(palette.primary)
                            .lineLimit(1)
                        if let intro = ExploreBookText.intro(book) {
                            Text(intro)
                                .appFont(.system(size: 12.5))
                                .foregroundStyle(palette.secondary)
                                .lineLimit(2)
                                .lineSpacing(1.5)
                                .multilineTextAlignment(.leading)
                        }
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 5) {
                                metaText
                                Spacer(minLength: 6)
                                tagPills
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                metaText
                                tagPills
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: AppLayout.radiusCard, style: .continuous).fill(palette.surface)
        }
    }

    @ViewBuilder private var metaText: some View {
        if let meta = ExploreBookText.meta(book) {
            Text(meta)
                .appFont(.system(size: 11))
                .foregroundStyle(palette.secondary)
                .lineLimit(1)
        }
    }

    private var tagPills: some View {
        HStack(spacing: 5) {
            ForEach(Array(tags.prefix(2).enumerated()), id: \.offset) { index, tag in
                ExploreTagPill(text: tag, kind: index == 0 ? .warm : .plain)
            }
        }
    }
}
