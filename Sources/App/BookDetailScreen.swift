import SwiftUI
import UIKit

/// 详情页仅呈现；读取、换源、书架变更和作品跳转由协调层处理。
struct BookDetailScreen: View {
    @ThemePalette private var palette
    @Environment(\.colorScheme) private var scheme
    @State private var coverTint: (key: String, swatches: BookDetailSwatches?)?
    @State private var showsInfo = false
    @State private var opensCategoryAfterInfo = false

    let book: Book
    let onShelf: Bool
    let category: String
    let chapters: [BookChapter]
    let loading: Bool
    let message: String?
    var sourceType = "文本"
    var isManga = false
    var onTypeChange: ((BookKind) -> Void)? = nil
    var sourceUpstream: String? = nil
    var similarBooks: [Book] = []
    let onBack: () -> Void
    let onMore: () -> Void
    let onRead: () -> Void
    let onCategory: () -> Void
    let onSource: () -> Void
    let onShelfAction: () -> Void
    let onEditIntro: () -> Void
    let onTOC: () -> Void
    var onOpenChapter: ((BookChapter) -> Void)? = nil
    var onOpenRelated: ((Book) -> Void)? = nil
    var onDownload: (() -> Void)? = nil

    private var colors: BookDetailHeroColors {
        BookDetailHeroColors(swatches: coverTint?.key == coverKey ? coverTint?.swatches : nil,
                             isManga: isManga, isDark: scheme == .dark)
    }
    private var coverURL: URL? { BookCoverLocation.url(for: book) }
    private var coverKey: String { book.origin + "\u{1f}" + (coverURL?.absoluteString ?? "") }
    private var hasStarted: Bool {
        book.durChapterIndex > 0 || book.durChapterPos > 0 || nonempty(book.durChapterTitle) != nil
    }
    private var readable: [BookChapter] { chapters.filter { !$0.isVolume && !$0.url.isEmpty } }
    private var sourceName: String { nonempty(book.originName) ?? (book.origin == "local" ? "本地书籍" : "当前书源") }
    private var sourceText: String {
        guard let upstream = nonempty(sourceUpstream), upstream != sourceName else { return sourceName }
        return sourceName + " · " + upstream
    }
    private var meta: String? {
        let tags = BookDetailSuggestions.tags(book.kind)
        return tags.isEmpty ? nil : tags.joined(separator: " · ")
    }
    private var introInHero: Bool { isManga && BookIntro.parse(book.intro)?.kind.isRich == false }
    private var horizontalInset: CGFloat { isManga ? 16 : 24 }

    var body: some View {
        ScrollView(.vertical) {
            VStack(spacing: 0) {
                heroArea
                if !introInHero {
                    introSection(inHero: false)
                    rule
                }
                if isManga {
                    chapterSection
                }
                if let open = onOpenRelated {
                    BookDetailRelatedSections(book: book, similar: similarBooks, inset: horizontalInset, onOpen: open)
                }
                if !isManga {
                    chapterSection
                }
            }
            .padding(.bottom, 38)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .top) { chrome }
        .foregroundStyle(palette.primary)
        .background(alignment: .top) {
            if isManga || scheme == .dark {
                Rectangle().fill(colors.top).frame(height: 1).ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .background { AppThemeCanvas().ignoresSafeArea() }
        .sheet(isPresented: $showsInfo, onDismiss: finishInfo) { infoSheet }
    }

    private func finishInfo() {
        guard opensCategoryAfterInfo else { return }
        opensCategoryAfterInfo = false
        onCategory()
    }

    private var heroArea: some View {
        VStack(spacing: 0) {
            BookDetailHero(book: book, isManga: isManga, colors: colors,
                           sourceType: sourceType, meta: meta, hasStarted: hasStarted, onShelf: onShelf,
                           onRead: onRead, onTOC: onTOC, onShelfAction: onShelfAction,
                           onBookInfo: { showsInfo = true }) {
                BookCoverImage(url: coverURL, pixelSize: 960, origin: book.origin, onImage: { image in
                    let key = coverKey
                    let sampled = image.flatMap { BookDetailSwatches.sample($0) }
                    if coverTint?.key != key || coverTint?.swatches != sampled {
                        coverTint = (key, sampled)
                    }
                })
                .id(coverKey)
            }
            if introInHero { introSection(inHero: true) }
            if isManga {
                LinearGradient(colors: [colors.bottom, palette.background], startPoint: .top, endPoint: .bottom)
                    .frame(height: 40).accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .background {
            ZStack {
                LinearGradient(colors: [colors.top, colors.bottom], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [colors.glow, .clear], center: .init(x: 0.76, y: 0.48),
                               startRadius: 8, endRadius: 280)
                if isManga {
                    VStack(spacing: 0) {
                        Spacer(minLength: 0)
                        LinearGradient(colors: [colors.bottom.opacity(0), colors.bottom],
                                       startPoint: .top, endPoint: .bottom).frame(height: 95)
                    }
                }
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    private var chrome: some View {
        HStack(spacing: 0) {
            chromeButton(isManga ? "返回" : "关闭", icon: isManga ? "chevron.backward" : "xmark",
                         id: "detail.back", action: onBack)
                .modifier(DetailGlassCapsule(colors: colors))
            Spacer(minLength: 14)
            HStack(spacing: 2) {
                if isManga {
                    if let onDownload {
                        chromeButton("缓存漫画章节", icon: "arrow.down.circle", id: "detail.download", action: onDownload)
                    }
                } else {
                    chromeButton(onShelf ? "移除书架" : "加入书架", icon: onShelf ? "checkmark" : "plus",
                                 id: "detail.shelfAction", action: onShelfAction)
                }
                chromeButton("更多操作", icon: "ellipsis", id: "detail.more", action: onMore)
            }
            .modifier(DetailGlassCapsule(colors: colors))
        }
        .frame(maxWidth: 680)
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func chromeButton(_ label: String, icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 21, weight: .semibold))
                .foregroundStyle(colors.foreground)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func introSection(inHero: Bool) -> some View {
        BookDetailIntro(book: book, title: inHero ? nil : "剧情简介",
                        foreground: inHero ? colors.foreground : palette.primary,
                        secondary: inHero ? colors.secondary : palette.secondary,
                        backdrop: inHero ? colors.bottom : palette.background,
                        onEdit: book.origin == "local" ? onEditIntro : nil)
            .id(book.id)
            .padding(.top, inHero ? 19 : 18)
            .padding(.bottom, inHero ? 8 : 22)
            .pageWidth(inset: horizontalInset)
            .background(alignment: .bottom) {
                if inHero {
                    LinearGradient(colors: [.clear, colors.bottom], startPoint: .top, endPoint: .bottom)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }

    private var chapterSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    chapterHeading.fixedSize()
                    Spacer(minLength: 0)
                    sourceButton.fixedSize()
                }
                VStack(alignment: .leading, spacing: 9) {
                    chapterHeading
                    sourceButton
                }
            }
            if loading || nonempty(message) != nil {
                HStack(alignment: .top, spacing: 8) {
                    if loading { ProgressView().controlSize(.small) }
                    Text(nonempty(message) ?? "正在加载章节…").appFont(.footnote)
                }
                .foregroundStyle(palette.secondary)
            }
            if !readable.isEmpty {
                ForEach(Array(readable.suffix(3).reversed())) { chapter in
                    chapterRow(chapter)
                }
            } else if let latest = nonempty(book.lastChapter) {
                Button(action: onTOC) {
                    chapterLabel(title: latest, note: nil)
                }.buttonStyle(.plain)
            } else if !loading {
                Text("暂无章节").appFont(.subheadline).foregroundStyle(palette.secondary)
            }
            Button(action: onTOC) {
                Label("查看目录", systemImage: "list.bullet")
                    .appFont(.subheadline.weight(.semibold))
                    .padding(.vertical, 5)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
            .foregroundStyle(palette.accent)
            .accessibilityIdentifier("detail.toc")
        }
        .padding(.vertical, 22)
        .pageWidth(inset: horizontalInset)
    }

    private var chapterHeading: some View {
        Text("章节").appFont(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("detail.chapters.heading")
    }

    private var sourceButton: some View {
        Button(action: onSource) {
            let count = readable.isEmpty ? "" : " · \(readable.count)"
            HStack(spacing: 7) {
                Text(sourceText + count).appFont(.subheadline.weight(.semibold)).lineLimit(2)
                Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minHeight: 40)
            .appGlass(in: Capsule(), tint: palette.surface, tintOpacity: 0.34)
            .overlay { Capsule().strokeBorder(palette.border, lineWidth: 0.6).allowsHitTesting(false) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityHint("选择其他书源")
        .accessibilityIdentifier("detail.changeSource")
    }

    private func chapterRow(_ chapter: BookChapter) -> some View {
        Button {
            if let onOpenChapter { onOpenChapter(chapter) } else { onTOC() }
        } label: {
            chapterLabel(title: chapter.title, note: chapter.updateTime, isVip: chapter.isVip)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("detail.preview.chapter.\(chapter.index)")
    }

    private func chapterLabel(title: String, note: String?, isVip: Bool = false) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).appFont(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if let note = nonempty(note) {
                    Text(note).appFont(.subheadline).foregroundStyle(palette.secondary)
                }
            }
            Spacer(minLength: 8)
            if isVip { Image(systemName: "lock.fill").foregroundStyle(palette.secondary).accessibilityLabel("会员章节") }
            Image(systemName: "chevron.forward").font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.secondary).accessibilityHidden(true)
        }
        .padding(.horizontal, 2)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Rectangle().fill(palette.border).frame(height: 0.5).allowsHitTesting(false) }
    }

    private var rule: some View {
        Rectangle().fill(palette.border).frame(height: 0.5).pageWidth(inset: horizontalInset)
            .accessibilityHidden(true)
    }

    private var infoSheet: some View {
        NavigationStack {
            List {
                infoLine("书名", book.name)
                infoLine("作者", nonempty(book.author) ?? "作者未知")
                infoLine("来源", sourceText)
                if let wordCount = nonempty(book.wordCount) { infoLine("字数", wordCount, id: "detail.wordCount") }
                infoLine("阅读状态", hasStarted ? "在读" : "未读", id: "detail.status")
                if let time = nonempty(readable.last?.updateTime) { infoLine("更新时间", time, id: "detail.update.value") }
                Button {
                    opensCategoryAfterInfo = true
                    showsInfo = false
                } label: {
                    infoLine("分组", nonempty(category) ?? "未分类", id: "detail.category")
                }
                .accessibilityIdentifier("detail.changeCategory")
                if let onTypeChange {
                    Menu {
                        Button("文本") { onTypeChange(.text) }
                        Button("漫画") { onTypeChange(.image) }
                        Button("音频") { onTypeChange(.audio) }
                    } label: {
                        infoLine("阅读类型", sourceType, id: "detail.type.value")
                    }
                    .accessibilityIdentifier("detail.changeType")
                } else {
                    infoLine("阅读类型", sourceType, id: "detail.type.value")
                }
            }
            .scrollContentBackground(.hidden)
            .background { AppThemeCanvas().ignoresSafeArea() }
            .navigationTitle("书籍信息").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showsInfo = false }.accessibilityIdentifier("detail.info.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func infoLine(_ label: String, _ value: String, id: String? = nil) -> some View {
        HStack(spacing: 12) {
            Text(label).foregroundStyle(palette.secondary)
            Spacer(minLength: 4)
            Text(value).foregroundStyle(palette.primary).multilineTextAlignment(.trailing)
                .accessibilityIdentifier(id ?? "detail.info." + label)
        }
        .appFont(.body)
    }
}

private struct DetailGlassCapsule: ViewModifier {
    let colors: BookDetailHeroColors

    func body(content: Content) -> some View {
        content.appGlass(in: Capsule(), tint: colors.control, tintOpacity: 0.55)
            .overlay {
                Capsule().strokeBorder(colors.outline, lineWidth: 0.75).allowsHitTesting(false)
            }
    }
}

extension View {
    fileprivate func pageWidth(inset: CGFloat) -> some View {
        padding(.horizontal, inset).frame(maxWidth: 680).frame(maxWidth: .infinity)
    }
}

private func nonempty(_ text: String?) -> String? {
    guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
    return value
}
