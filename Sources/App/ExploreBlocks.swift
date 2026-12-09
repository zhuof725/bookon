import SwiftUI

/// 栏目整宽呈现，各种封面和榜单共用 BookOn 的书源和缓存。
struct ExploreBoardCard: View {
    @Environment(\.colorScheme) private var scheme
    @EnvironmentObject private var appStore: AppStore
    @ObservedObject var store: ExploreStore
    let board: ExploreBoard
    var onEdit: (() -> Void)? = nil
    var onDelete: (() -> Void)? = nil

    private var look: ExploreLook { ExploreLook(isDark: scheme == .dark) }
    private var categories: [ExploreCategory] { board.displayedCategories }
    private var primary: ExploreCategory? { board.moreCategory }

    private var topInset: CGFloat {
        switch board.layout {
        case .editorial: return 6
        case .genreStack: return 20
        case .categoryList: return 28
        default: return 22
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading
                .padding(.bottom, board.layout == .categoryList ? 16 : board.layout == .genreStack ? 6 : 12)
            content
        }
        .padding(.top, topInset)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(look.section(board.layout))
        .accessibilityIdentifier("explore.board.\(board.id)")
    }

    private var heading: some View {
        Group {
            if let primary {
                ExploreCategoryLink(category: primary) { available in
                    ExploreSectionHeading(title: board.displayTitle,
                                          subtitle: board.displaySubtitle, showsChevron: available)
                }
            } else {
                ExploreSectionHeading(title: board.displayTitle,
                                      subtitle: board.layout == .editorial ? nil : board.displaySubtitle)
            }
        }
        .contextMenu {
            if let onEdit {
                Button(action: onEdit) { Label("编辑模块", systemImage: "slider.horizontal.3") }
            }
            if let onDelete {
                Button(role: .destructive, action: onDelete) { Label("删除模块", systemImage: "trash") }
            }
        }
    }

    @ViewBuilder private var content: some View {
        if categories.isEmpty {
            ExploreModuleStatus(title: "这个模块还没有选择分类。")
        } else {
            switch board.layout {
            case .editorial:
                editorialShelf
            case .genreStack:
                genreShelf
            case .categoryList:
                categoryList
            case .compactRow, .bookCarousel, .asymmetricShelf, .chart:
                if let primary {
                    bookShelf(for: primary)
                        .task(id: primary.key) { await store.load(primary) }
                }
            }
        }
    }

    private var editorialShelf: some View {
        ExploreRail(spacing: 16, trailing: 24, top: 4, bottom: 20) {
            ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                let covers = Array((store.books(for: category) ?? []).prefix(board.previewCount))
                let sourceName = appStore.source(for: category.sourceURL)?.bookSourceName
                let style: ExploreEditorialStyle = index.isMultiple(of: 2) ? .stack : .bento
                let palette = ExploreTopicPalette(index: index / 2)
                let card = ExploreEditorialTopicCard(books: covers, title: category.title,
                                                    subtitle: sourceName == nil ? "书源已删除" : board.displaySubtitle,
                                                    kicker: board.tags.first ?? sourceName,
                                                    style: style, palette: palette)
                Group {
                    if let sourceName {
                        NavigationLink {
                            ExploreTopicView(store: store, category: category, sourceName: sourceName,
                                             subtitle: board.displaySubtitle, tags: board.tags, style: style,
                                             palette: palette)
                        } label: { card }
                        .buttonStyle(ExplorePress(scale: 0.97))
                    } else {
                        card.accessibilityHint("书源已删除，请在管理模块中更换分类。")
                    }
                }
                .task(id: category.key) { await store.load(category) }
                .accessibilityIdentifier("explore.topic.\(index)")
            }
        }
    }

    private var genreShelf: some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                VStack(alignment: .leading, spacing: 0) {
                    if index > 0 {
                        Rectangle().fill(look.hairline).frame(height: 0.5)
                            .padding(.top, 4)
                    }
                    ExploreCategoryLink(category: category) { available in
                        HStack(spacing: 4) {
                            Text(category.title).font(.system(size: 15.5, weight: .semibold)).lineLimit(1)
                            if available {
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(look.chevron)
                                    .accessibilityHidden(true)
                            }
                        }
                        .foregroundStyle(look.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, ExploreLook.leading)
                        .padding(.bottom, 10)
                        .contentShape(Rectangle())
                    }
                    .padding(.top, index == 0 ? 12 : 14)
                    bookShelf(for: category)
                }
                .task(id: category.key) { await store.load(category) }
            }
        }
        .padding(.bottom, 8)
    }

    private var categoryList: some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(categories.enumerated()), id: \.element.id) { index, category in
                ExploreCategoryLink(category: category) { available in
                    HStack(spacing: 13) {
                        Image(systemName: categoryIcon(category.title))
                            .font(.system(size: 23))
                            .frame(width: 28, height: 26)
                            .accessibilityHidden(true)
                        Text(category.title).font(.system(size: 16)).tracking(-0.1).lineLimit(1)
                        Spacer(minLength: 8)
                        if available {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(look.isDark ? look.chevron : ExploreLook.rgb(0xc7c7cc))
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(look.title)
                    .frame(minHeight: 52)
                    .contentShape(Rectangle())
                }
                if index + 1 < categories.count {
                    Rectangle().fill(look.hairline).frame(height: 0.5)
                }
            }
        }
        .padding(.horizontal, ExploreLook.leading)
        .padding(.bottom, 54)
    }

    @ViewBuilder private func bookShelf(for category: ExploreCategory) -> some View {
        if let list = store.books(for: category), !list.isEmpty {
            if board.layout == .asymmetricShelf {
                ExploreAsymmetricShelf(books: list) {
                    ExplorePaginationTail(store: store, category: category, axis: .horizontal)
                }
                .accessibilityIdentifier("explore.shelf.asymmetric")
            } else {
                let books = Array(list.prefix(board.previewCount))
                switch board.layout {
                case .bookCarousel: ExploreCoverShelf(books: books, size: .standard, categoryBooks: list)
                case .chart: ExploreChartShelf(books: books, categoryBooks: list)
                default: ExploreCoverShelf(books: books, size: .compact, categoryBooks: list)
                }
            }
        } else if store.hasFailed(category) {
            ExploreModuleStatus(title: "加载失败", retry: { Task { await store.load(category, force: true) } })
        } else if store.isLoading(category) || store.isIdle(category) {
            ExploreModuleStatus(title: "加载中…", loading: true)
        } else {
            ExploreModuleStatus(title: "暂无书目")
        }
    }

    private func categoryIcon(_ title: String) -> String {
        if title.contains("全部") || title.contains("所有") { return "square.grid.2x2" }
        if title.contains("热血") { return "bolt" }
        if title.contains("奇幻") || title.contains("冒险") { return "sparkles" }
        if title.contains("恋爱") || title.contains("纯爱") { return "heart" }
        if title.contains("耽美") || title.contains("百合") { return "heart.circle" }
        if title.contains("搞笑") || title.contains("治愈") { return "face.smiling" }
        if title.contains("悬疑") || title.contains("推理") { return "magnifyingglass" }
        return "books.vertical"
    }
}

/// 专题、标题和类型行走原有书单页；已删除的书源不显示成可点链接。
private struct ExploreCategoryLink<Label: View>: View {
    @EnvironmentObject private var appStore: AppStore
    let category: ExploreCategory
    var scale: CGFloat = 1
    @ViewBuilder let label: (Bool) -> Label

    var body: some View {
        if let source = appStore.source(for: category.sourceURL) {
            NavigationLink {
                DiscoverBooksView(source: source, kindTitle: category.title, kindUrl: category.url)
                    .toolbar(.visible, for: .navigationBar)
            } label: {
                label(true)
            }
            .buttonStyle(ExplorePress(scale: scale))
        } else {
            label(false)
                .accessibilityHint("书源已删除，请在管理模块中更换分类。")
        }
    }
}

private struct ExploreModuleStatus: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    var loading = false
    var retry: (() -> Void)? = nil

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        HStack(spacing: 8) {
            if loading { ProgressView().controlSize(.small) }
            Text(title).foregroundStyle(look.secondary)
            if let retry {
                Button("重试", action: retry)
                    .buttonStyle(.plain)
                    .foregroundStyle(look.title)
            }
        }
        .font(.system(size: 13))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, ExploreLook.leading)
        .padding(.bottom, 24)
    }
}
