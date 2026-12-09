import SwiftUI

/// 版式层只接收真实书目和目录，阅读进度、换源和书架变更由协调层管理。
struct BookDetailScreen: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appTheme) private var theme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @ThemePalette private var tone
    @State private var coverTint: (identity: String, swatches: BookDetailSwatches)?
    @State private var showsInfo = false
    @State private var changeGroupAfterDismissal = false
    @State private var atCoverTop = true

    let book: Book
    let onShelf: Bool
    let category: String
    let chapters: [BookChapter]
    let loading: Bool
    let message: String?
    var sourceType = "文本"
    var onTypeChange: ((BookKind) -> Void)? = nil
    var sourceUpstream: String? = nil
    let onBack: () -> Void
    let onMore: () -> Void
    let onRead: () -> Void
    let onCategory: () -> Void
    let onSource: () -> Void
    let onShelfAction: () -> Void
    let onEditIntro: () -> Void
    let onTOC: () -> Void
    var onOpenChapter: ((BookChapter) -> Void)? = nil
    var authorWorks: [Book] = []
    var similarWorks: [Book] = []
    var onOpenWork: ((Book) -> Void)? = nil
    /// 完整详情页在 NavigationStack 中使用原生导航；嵌入式主题预览保留自己的按钮行。
    var usesNativeChrome = false

    private let horizontal: CGFloat = 20
    private var coverURL: URL? { BookCoverLocation.url(for: book) }
    private var coverKey: String { BookDetailSwatches.coverKey(origin: book.origin, url: coverURL) }
    private var bookIdentity: String { book.origin + "\u{1f}" + book.id }
    private var currentSwatches: BookDetailSwatches? {
        if let coverTint, coverTint.identity == bookIdentity { return coverTint.swatches }
        return BookDetailSwatches.preview(for: coverKey)
    }
    private var heroColors: BookDetailHeroColors {
        BookDetailHeroColors(swatches: currentSwatches,
                             themeAccent: theme.swatches(for: scheme).accent, isDark: scheme == .dark)
    }
    private var chromeBackground: Color { atCoverTop ? heroColors.top : tone.backgroundEnd }
    private var readable: [BookChapter] { chapters.filter { !$0.isVolume && !$0.url.isEmpty } }
    private var hasStarted: Bool {
        book.durChapterIndex > 0 || book.durChapterPos > 0 || BookDetailCopy.text(book.durChapterTitle) != nil
    }
    private var tags: [String] { BookDetailCopy.tags(book.kind) }
    private var sourceName: String {
        let name = BookDetailCopy.text(book.originName) ?? (book.origin == "local" ? "本地书籍" : "当前书源")
        guard let upstream = BookDetailCopy.text(sourceUpstream), upstream != name else { return name }
        return name + " · " + upstream
    }
    private var workType: String {
        if sourceType == "文本", tags.contains(where: { $0 == "轻小说" }) { return "轻小说" }
        return sourceType == "文本" ? "文本作品" : sourceType == "本地" ? "本地书籍" : sourceType
    }
    private var authorAnchor: String { "book-detail-author-works" }

    var body: some View {
        Group {
            if usesNativeChrome {
                nativeScreen
            } else {
                VStack(spacing: 0) {
                    embeddedChrome
                    detailScroll
                }
            }
        }
        .foregroundStyle(tone.primary)
        .background(tone.backgroundEnd, ignoresSafeAreaEdges: .all)
        .onChange(of: bookIdentity, initial: true) { _, identity in
            guard coverTint?.identity != identity else { return }
            coverTint = BookDetailSwatches.preview(for: coverKey).map { (identity, $0) }
        }
        .sheet(isPresented: $showsInfo, onDismiss: showCategoryIfNeeded) { infoSheet }
    }

    private var nativeScreen: some View {
        GeometryReader { viewport in
            detailScroll
                // 和探索专题一样，将滚动视口放在系统导航安全区之内。
                .padding(.top, 1 / displayScale)
                .frame(width: viewport.size.width, height: viewport.size.height)
                .clipped()
        }
        // The destination paints its own top safe area before UIKit finishes
        // switching the toolbar during a push or interactive pop.
        .background(chromeBackground, ignoresSafeAreaEdges: [.top, .horizontal])
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(chromeBackground, for: .navigationBar)
        .toolbarBackground(.visible, for: .navigationBar)
        .toolbarColorScheme(atCoverTop ? .dark : scheme, for: .navigationBar)
        .toolbar {
            leadingControl
            trailingControls
        }
    }

    private var detailScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    hero(onAuthor: {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                            proxy.scrollTo(authorAnchor, anchor: .top)
                        }
                    })
                    .onGeometryChange(for: Bool.self) { geometry in
                        geometry.frame(in: .scrollView(axis: .vertical)).minY >= -12
                    } action: { atCoverTop = $0 }
                    paper
                }
            }
            .contentMargins(.top, 0, for: .scrollContent)
            .background(alignment: .top) {
                if atCoverTop {
                    // 只覆盖首屏下拉时露出的少量区域；不把封面色铺到列表末端。
                    heroColors.top.frame(height: 144).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .background(tone.backgroundEnd, ignoresSafeAreaEdges: [])
            .clipped()
            .accessibilityIdentifier("detail.scroll")
        }
    }

    @ToolbarContentBuilder private var leadingControl: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading) { closeButton }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading) { closeButton }
        }
    }

    @ToolbarContentBuilder private var trailingControls: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarTrailing) { actionButtons }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing) { actionButtons }
        }
    }

    private var controlBackground: Color { atCoverTop ? heroColors.control : tone.surface }

    private var closeButton: some View {
        iconButton("关闭", "xmark", id: "detail.back", action: onBack)
            .background(controlBackground, in: Circle())
            .overlay { Circle().strokeBorder(tone.border.opacity(atCoverTop ? 0 : 1), lineWidth: 0.5).allowsHitTesting(false) }
    }

    private var actionButtons: some View {
        HStack(spacing: 4) {
            iconButton(onShelf ? "移除书架" : "加入书架", onShelf ? "checkmark" : "plus",
                       id: "detail.shelfAction", action: onShelfAction)
            iconButton("更多操作", "ellipsis", id: "detail.more", action: onMore)
        }
        .padding(.horizontal, 3)
        .background(controlBackground, in: Capsule())
        .overlay { Capsule().strokeBorder(tone.border.opacity(atCoverTop ? 0 : 1), lineWidth: 0.5).allowsHitTesting(false) }
    }

    private var embeddedChrome: some View {
        HStack(spacing: 0) {
            closeButton
            Spacer(minLength: 16)
            actionButtons
        }
        .padding(.horizontal, horizontal)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .padding(.top, 5)
        .padding(.bottom, 6)
        .background(atCoverTop ? heroColors.top : .clear, ignoresSafeAreaEdges: [])
    }

    private func iconButton(_ label: String, _ icon: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 18, weight: .semibold))
                .foregroundStyle(atCoverTop ? .white : tone.primary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }

    private func hero(onAuthor: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            cover
            VStack(spacing: 9) {
                if let latest = BookDetailCopy.text(book.lastChapter) {
                    Button(action: onTOC) {
                        HStack(spacing: 6) {
                            Text(latest).appFont(.subheadline.weight(.semibold)).lineLimit(2)
                            Image(systemName: "chevron.forward").font(.system(size: 10, weight: .semibold))
                                .accessibilityHidden(true)
                        }
                        .padding(.bottom, 4)
                        .overlay(alignment: .bottom) { Rectangle().frame(height: 1).allowsHitTesting(false) }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(heroColors.highlight)
                    .accessibilityIdentifier("detail.latest")
                    .accessibilityHint("打开目录")
                }
                Text(book.name).appFont(.title.weight(.bold))
                    .foregroundStyle(.white).accessibilityAddTraits(.isHeader)
                    .accessibilityIdentifier("detail.title")
                authorLine(onAuthor: onAuthor)
                if !tags.isEmpty {
                    Text(tags.prefix(7).joined(separator: " · ")).appFont(.subheadline)
                        .foregroundStyle(heroColors.secondary)
                        .lineLimit(3)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 24)
            .padding(.top, 14)
            readingPanel.padding(.top, 24)
        }
        .frame(maxWidth: 625)
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 35)
        .background {
            LinearGradient(colors: [heroColors.top, heroColors.bottom], startPoint: .top, endPoint: .bottom)
        }
    }

    private var cover: some View {
        BookDetailPortraitLayout {
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            let key = coverKey
            let identity = bookIdentity
            BookCoverImage(url: coverURL, pixelSize: 900, origin: book.origin, onImage: { image in
                // Detail metadata may replace the URL while this view is loading.
                // Keep the last real tint for this book until a new image arrives.
                guard let image, let swatches = BookDetailSwatches.sample(image) else { return }
                guard coverTint?.identity != identity || coverTint?.swatches != swatches else { return }
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                    coverTint = (identity, swatches)
                }
            })
                .id(key)
                .clipShape(shape)
                .overlay { shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.5).allowsHitTesting(false) }
                .shadow(color: .black.opacity(0.24), radius: 16, y: 9)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("封面：\(book.name)")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("detail.cover")
        }
    }

    private func authorLine(onAuthor: @escaping () -> Void) -> some View {
        let label = HStack(spacing: 7) {
            Text(BookDetailCopy.text(book.author) ?? "作者未知")
                .appFont(.body).accessibilityIdentifier("detail.author")
            if !authorWorks.isEmpty {
                Image(systemName: "chevron.forward").font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(heroColors.secondary)
        return Group {
            if !authorWorks.isEmpty {
                Button(action: onAuthor) { label.padding(.vertical, 7).contentShape(Rectangle()) }
                    .buttonStyle(.plain).accessibilityHint("查看同作者作品")
            } else { label }
        }
    }

    private var readingPanel: some View {
        VStack(alignment: .leading, spacing: 11) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) { panelLabel; Spacer(minLength: 0); typePill.fixedSize() }
                VStack(alignment: .leading, spacing: 8) { panelLabel; typePill }
            }
            let actions = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
            actions {
                readingButton("目录", symbol: "list.bullet", primary: false, id: "detail.hero.toc", action: onTOC)
                readingButton(hasStarted ? "继续阅读" : "开始阅读", symbol: nil, primary: true,
                              id: "detail.read", action: onRead)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(heroColors.panel, in: RoundedRectangle(cornerRadius: 20))
        .padding(.horizontal, horizontal)
    }

    private var panelLabel: some View {
        VStack(alignment: .leading, spacing: 3) {
            Button { showsInfo = true } label: {
                HStack(spacing: 6) {
                    Text(workType).appFont(.headline.bold())
                    Image(systemName: "info.circle").font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white)
                .frame(minHeight: 32, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(workType + "，书籍信息")
            .accessibilityIdentifier("detail.bookInfo")
            let short = tags.filter { $0 != workType }.suffix(2).joined(separator: " · ")
            if !short.isEmpty {
                Text(short).appFont(.caption).foregroundStyle(heroColors.secondary).lineLimit(1)
            }
        }
    }

    private var typePill: some View {
        let label = HStack(spacing: 8) {
            Image(systemName: "doc.text").accessibilityHidden(true)
            Text(sourceType).appFont(.subheadline.weight(.semibold))
                .accessibilityIdentifier("detail.type.value")
            if onTypeChange != nil {
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                    .accessibilityHidden(true)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 13)
        .frame(minHeight: 44)
        .background(heroColors.control, in: Capsule())
        return Group {
            if let onTypeChange {
                Menu {
                    Button("文本") { onTypeChange(.text) }
                    Button("漫画") { onTypeChange(.image) }
                    Button("音频") { onTypeChange(.audio) }
                } label: { label }
                    .buttonStyle(.plain).accessibilityIdentifier("detail.changeType")
            } else { label }
        }
    }

    private func readingButton(_ title: String, symbol: String?, primary: Bool, id: String,
                               action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text(title).appFont(.headline.bold()).multilineTextAlignment(.center)
            }
            .foregroundStyle(primary ? heroColors.top : .white)
            .padding(.horizontal, 9).padding(.vertical, 8)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(primary ? heroColors.readButton : heroColors.control, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityIdentifier(id)
    }

    // MARK: - 正文、章节和相关作品

    private var paper: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
        return VStack(alignment: .leading, spacing: 0) {
            inset {
                BookDetailSynopsis(book: book, onEdit: book.origin == "local" ? onEditIntro : nil)
                    .id(book.id)
            }
            separator
            inset { chapterSection }
            if let onOpenWork {
                if !authorWorks.isEmpty {
                    separator
                    inset {
                        VStack(alignment: .leading, spacing: 14) {
                            sectionTitle("同作者作品")
                            ForEach(authorWorks) { work in
                                authorWork(work, action: { onOpenWork(work) })
                            }
                        }
                    }
                    .id(authorAnchor)
                }
                if !similarWorks.isEmpty {
                    separator
                    VStack(alignment: .leading, spacing: 15) {
                        sectionTitle("同类作品").padding(.horizontal, horizontal)
                        ScrollView(.horizontal) {
                            LazyHStack(alignment: .top, spacing: 14) {
                                ForEach(similarWorks) { work in similarWork(work, action: { onOpenWork(work) }) }
                            }
                            .padding(.horizontal, horizontal)
                            .padding(.bottom, 12)
                        }
                        .scrollIndicators(.hidden)
                        .accessibilityIdentifier("detail.similar.rail")
                    }
                    .padding(.vertical, 22)
                }
            }
        }
        .padding(.bottom, 12)
        .frame(maxWidth: 680)
        .frame(maxWidth: .infinity, alignment: .center)
        .background {
            LinearGradient(colors: [tone.background, tone.backgroundEnd], startPoint: .top, endPoint: .bottom)
                .clipShape(shape)
        }
        .background(alignment: .top) {
            Rectangle().fill(heroColors.bottom).frame(height: 28).allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    private func inset<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content().frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, horizontal).padding(.vertical, 24)
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).appFont(.title3.bold()).accessibilityAddTraits(.isHeader)
    }

    private var separator: some View {
        Rectangle().fill(tone.border).frame(height: 0.5)
            .padding(.horizontal, horizontal).accessibilityHidden(true)
    }

    private var chapterSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    sectionTitle("章节").fixedSize()
                    Spacer(minLength: 4)
                    sourceButton.fixedSize()
                }
                VStack(alignment: .leading, spacing: 6) {
                    sectionTitle("章节")
                    sourceButton
                }
            }
            if loading || BookDetailCopy.text(message) != nil {
                HStack(spacing: 8) {
                    if loading { ProgressView().controlSize(.small) }
                    Text(BookDetailCopy.text(message) ?? "正在加载章节…").appFont(.footnote)
                }
                .foregroundStyle(tone.secondary)
                .padding(.vertical, 4)
            }
            if readable.isEmpty && !loading && message == nil {
                Text("暂无章节").appFont(.subheadline).foregroundStyle(tone.secondary).padding(.vertical, 12)
            }
            ForEach(Array(readable.suffix(3).reversed())) { chapter in
                chapterRow(chapter, newest: chapter.id == readable.last?.id)
            }
            Button(action: onTOC) {
                HStack(spacing: 6) {
                    Text("查看全部目录").appFont(.subheadline.bold())
                    Image(systemName: "chevron.forward").font(.system(size: 11, weight: .semibold))
                        .accessibilityHidden(true)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(tone.accent)
            .accessibilityIdentifier("detail.toc")
        }
    }

    private var sourceButton: some View {
        Button(action: onSource) {
            HStack(spacing: 7) {
                Image(systemName: "globe").foregroundStyle(tone.secondary).accessibilityHidden(true)
                Text(sourceName).lineLimit(1).foregroundStyle(tone.primary)
                Rectangle().fill(tone.border).frame(width: 1, height: 13).accessibilityHidden(true)
                Text("换源").foregroundStyle(tone.accent).fixedSize()
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(tone.accent).accessibilityHidden(true)
            }
            .appFont(.subheadline.weight(.medium))
            .padding(.horizontal, 13)
            .frame(minHeight: 44)
            .background(tone.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(tone.border, lineWidth: 0.6).allowsHitTesting(false) }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(sourceName + "，换源")
        .accessibilityIdentifier("detail.changeSource")
    }

    private func chapterRow(_ chapter: BookChapter, newest: Bool) -> some View {
        let caption = BookDetailCopy.chapterCaption(chapter.title)
        return Button {
            if let onOpenChapter { onOpenChapter(chapter) } else { onTOC() }
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(caption.title).appFont(.body.weight(.semibold)).foregroundStyle(tone.primary)
                    if let subtitle = caption.subtitle {
                        Text(subtitle).appFont(.subheadline).foregroundStyle(tone.secondary)
                    } else if let time = BookDetailCopy.text(chapter.updateTime) {
                        Text(time).appFont(.caption).foregroundStyle(tone.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 2)
                if chapter.isVip {
                    Image(systemName: "lock.fill").foregroundStyle(tone.secondary).accessibilityHidden(true)
                }
                if newest {
                    Text("最新").appFont(.caption2.bold()).fixedSize()
                        .foregroundStyle(tone.primary).padding(.horizontal, 7).padding(.vertical, 4)
                        .background(tone.selection, in: Capsule())
                }
                Image(systemName: "chevron.forward").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tone.secondary).accessibilityHidden(true)
            }
            .frame(minHeight: 61)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                Rectangle().fill(tone.border).frame(height: 0.5).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(chapter.title + (newest ? "，最新" : "") + (chapter.isVip ? "，会员章节" : ""))
        .accessibilityIdentifier("detail.preview.chapter.\(chapter.index)")
    }

    private func authorWork(_ work: Book, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 13) {
                workCover(work, width: 56, height: 79)
                VStack(alignment: .leading, spacing: 4) {
                    Text(work.name).appFont(.body.bold()).foregroundStyle(tone.primary).lineLimit(2)
                    if let note = BookDetailCopy.text(BookDetailCopy.tags(work.kind).prefix(3).joined(separator: " · ")) {
                        Text(note).appFont(.caption).foregroundStyle(tone.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
                ViewThatFits(in: .horizontal) {
                    Label("前往查看", systemImage: "chevron.forward").labelStyle(DetailForwardLabel()).fixedSize()
                    Image(systemName: "chevron.forward").accessibilityHidden(true)
                }
                .appFont(.subheadline.weight(.semibold)).foregroundStyle(tone.accent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(work.name)
        .accessibilityHint("查看书籍详情")
        .accessibilityIdentifier("detail.author.work")
    }

    private func similarWork(_ work: Book, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                workCover(work, width: 127, height: 179).padding(.bottom, 5)
                if let note = BookDetailCopy.text(work.lastChapter) ?? BookDetailCopy.tags(work.kind).first {
                    Text(note).appFont(.caption).foregroundStyle(tone.secondary).lineLimit(1)
                }
                Text(work.name).appFont(.body.bold()).foregroundStyle(tone.primary).lineLimit(1)
                if let author = BookDetailCopy.text(work.author) {
                    Text(author).appFont(.caption).foregroundStyle(tone.secondary).lineLimit(1)
                }
            }
            .frame(width: 127, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(work.name)
        .accessibilityHint("查看书籍详情")
        .accessibilityIdentifier("detail.similar.work")
    }

    private func workCover(_ work: Book, width: CGFloat, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        return BookCoverImage(url: BookCoverLocation.url(for: work), pixelSize: 480, origin: work.origin)
            .frame(width: width, height: height)
            .clipShape(shape)
            .overlay { shape.strokeBorder(tone.border.opacity(0.65), lineWidth: 0.5).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.15), radius: 5, y: 4)
            .accessibilityHidden(true)
    }

    // MARK: - 旧版已有的书籍信息操作

    private func showCategoryIfNeeded() {
        guard changeGroupAfterDismissal else { return }
        changeGroupAfterDismissal = false
        onCategory()
    }

    private var infoSheet: some View {
        NavigationStack {
            List {
                infoRow("书名", book.name)
                infoRow("作者", BookDetailCopy.text(book.author) ?? "作者未知")
                infoRow("书源", sourceName)
                infoRow("阅读类型", sourceType)
                infoRow("阅读状态", hasStarted ? "在读" : "未读")
                if let words = BookDetailCopy.text(book.wordCount) { infoRow("字数", words, id: "detail.wordCount") }
                if let date = BookDetailCopy.text(readable.last?.updateTime) { infoRow("更新时间", date, id: "detail.update.value") }
                Button {
                    changeGroupAfterDismissal = true
                    showsInfo = false
                } label: {
                    infoRow("分组", BookDetailCopy.text(category) ?? "未分类")
                }
                .accessibilityIdentifier("detail.changeCategory")
            }
            .scrollContentBackground(.hidden)
            .background { AppThemeCanvas().ignoresSafeArea() }
            .navigationTitle("书籍信息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showsInfo = false }.accessibilityIdentifier("detail.info.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func infoRow(_ label: String, _ value: String, id: String? = nil) -> some View {
        HStack(spacing: 10) {
            Text(label).foregroundStyle(tone.secondary)
            Spacer(minLength: 5)
            Text(value).foregroundStyle(tone.primary).multilineTextAlignment(.trailing)
                .accessibilityIdentifier(id ?? "detail.info." + label)
        }
        .appFont(.body)
    }
}

private struct DetailForwardLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.title
            configuration.icon.font(.system(size: 10, weight: .semibold)).accessibilityHidden(true)
        }
    }
}

/// 封面只缩放真实原图；复用普通/本地/解密缓存，不把参考图当资源。
private struct BookDetailPortraitLayout: Layout {
    private func coverWidth(_ viewport: CGFloat) -> CGFloat { min(248, max(0, viewport) * 0.51) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 390
        return CGSize(width: width, height: coverWidth(width) * 1.4)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = coverWidth(bounds.width)
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top,
                             proposal: ProposedViewSize(width: width, height: width * 1.4))
    }
}
