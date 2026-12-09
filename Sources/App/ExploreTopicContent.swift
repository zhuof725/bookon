import SwiftUI

/// 只滚动专题正文；上方固定导航占用系统安全区，不覆盖书目或标题。
struct ExploreTopicContent<Tail: View>: View {
    let style: ExploreEditorialStyle
    let palette: ExploreTopicPalette
    let title: String
    let subtitle: String?
    let metadata: String?
    let books: [Book]
    @ViewBuilder let tail: () -> Tail

    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale

    private var look: ExploreLook { ExploreLook(isDark: scheme == .dark) }
    private var secondary: Color { look.isDark ? look.secondary : ExploreLook.rgb(0x68686d) }

    var body: some View {
        GeometryReader { viewport in
            let inset = min(ExploreLook.leading, viewport.size.width * 0.08)
            let width = min(640, max(0, viewport.size.width - 2 * inset))
            ScrollView(.vertical) {
                // Lay out the top eagerly; only the potentially long book list needs lazy layout.
                VStack(spacing: 0) {
                    if style == .stack {
                        stackHero(width: width)
                    } else {
                        bentoHeading(width: width)
                            .background { look.page }
                        if !books.isEmpty {
                            bentoFeatured(width: width)
                        }
                    }
                    bookList(width: width)
                }
            }
            .contentMargins(.top, 0, for: .scrollContent)
            // Put the scroll surface inside the native safe-area edge, rather than letting
            // it extend to that edge and resolve the moving toolbar inset a second time.
            .padding(.top, 1 / displayScale)
            .frame(width: viewport.size.width, height: viewport.size.height)
            .clipped()
            .accessibilityIdentifier(style == .stack ? "explore.topic.detail.stack" : "explore.topic.detail.bento")
        }
        // Use the same opaque top backing as the toolbar while this destination
        // is entering or leaving the navigation stack.
        .background(style == .stack ? palette.top : look.page, ignoresSafeAreaEdges: [.top, .horizontal])
        .background(look.page, ignoresSafeAreaEdges: .all)
    }

    private func bookList(width: CGFloat) -> some View {
        LazyVStack(spacing: 0) {
            if style == .stack {
                ForEach(books) { book in
                    stackRow(book, width: width)
                }
            } else if books.count > 2 {
                bentoGrid(books.dropFirst(2), width: width, featured: false)
                    .padding(.top, 22)
            }
            tail()
                .frame(width: width)
        }
        .frame(maxWidth: .infinity)
        .padding(.bottom, 24)
        .background { look.page }
    }

    // MARK: - Stack

    private func stackHero(width: CGFloat) -> some View {
        VStack(spacing: 16) {
            if !books.isEmpty {
                coverFan(width: min(440, width))
                    .padding(.bottom, 4)
            }
            VStack(spacing: 6) {
                Text(title)
                    .font(.title2.bold())
                    .accessibilityAddTraits(.isHeader)
                if let subtitle = nonblank(subtitle) {
                    Text(subtitle)
                        .font(.body)
                }
                if let metadata = nonblank(metadata) {
                    Text(metadata)
                        .font(.subheadline)
                        .foregroundStyle(palette.caption)
                }
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)

            if let first = books.first {
                stackCTA(first)
            }
        }
        .foregroundStyle(.white)
        .frame(width: width)
        .padding(.top, 11)
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity)
        .background { palette.gradient }
    }

    private func coverFan(width: CGFloat) -> some View {
        let covers = Array(books.prefix(5).enumerated())
        let centers: [CGFloat] = [0, -0.21, 0.21, -0.38, 0.38]
        let fractions: [CGFloat] = [0.34, 0.29, 0.29, 0.24, 0.24]
        let left = covers.map { centers[$0.offset] - fractions[$0.offset] / 2 }.min() ?? 0
        let right = covers.map { centers[$0.offset] + fractions[$0.offset] / 2 }.max() ?? 0
        let center = (left + right) / 2

        // Upright covers share a bottom edge. The first title sits in front;
        // center the actual silhouette when fewer than five books are available.
        return ZStack(alignment: .bottom) {
            ForEach(covers, id: \.offset) { index, book in
                let coverWidth = width * fractions[index]
                ExploreReferenceCover(book: book, size: .init(
                    width: coverWidth, height: coverWidth * 1.52, radius: 4,
                    shadow: index == 0 ? 0.40 : 0.28, blur: index == 0 ? 12 : 8, y: 7
                ))
                .offset(x: (centers[index] - center) * width)
                .zIndex(Double(5 - index))
            }
        }
        .frame(width: width, height: width * fractions[0] * 1.52, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private func stackCTA(_ book: Book) -> some View {
        NavigationLink {
            BookDetailView(book: book, categoryBooks: books)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "book.fill")
                    .accessibilityHidden(true)
                Text("立即查看 · 《\(book.name)》")
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(Color.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(ExplorePress(scale: 0.97))
        .accessibilityIdentifier("explore.topic.detail.cta")
    }

    private func stackRow(_ book: Book, width: CGFloat) -> some View {
        let cover = ExploreReferenceCover.Size(width: 58, height: 89, radius: 4, shadow: 0.19, blur: 7, y: 5)
        return NavigationLink {
            BookDetailView(book: book, categoryBooks: books)
        } label: {
            HStack(spacing: 14) {
                ExploreReferenceCover(book: book, size: cover)
                VStack(alignment: .leading, spacing: 4) {
                    if let chapter = nonblank(book.lastChapter) {
                        Text(chapter)
                            .font(.footnote)
                            .foregroundStyle(secondary)
                            .lineLimit(1)
                    }
                    bookCaption(book)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(look.chevron)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 16)
            .frame(width: width)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(ExplorePress(scale: 0.98))
        .overlay(alignment: .bottom) {
            Rectangle().fill(look.hairline)
                .frame(height: 0.5)
                .padding(.leading, cover.width + 14)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    // MARK: - Bento

    private func bentoHeading(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.largeTitle.bold())
                .foregroundStyle(look.title)
                .accessibilityAddTraits(.isHeader)
            if let subtitle = nonblank(subtitle) {
                Text(subtitle)
                    .font(.body)
                    .foregroundStyle(secondary)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(width: width, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 18)
        .frame(maxWidth: .infinity)
    }

    private func bentoFeatured(width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("焦点必看")
                    .font(.title2.bold())
                    .foregroundStyle(look.title)
                    .accessibilityAddTraits(.isHeader)
                Text("本专题精选代表作")
                    .font(.subheadline)
                    .foregroundStyle(secondary)
            }
            bentoGrid(books.prefix(2), width: width, featured: true)
        }
        .frame(width: width, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity)
        .background {
            // Both edges meet the surrounding page color. The artwork, not a
            // full-width solid block, should carry the section's accent colors.
            LinearGradient(stops: [
                .init(color: look.page, location: 0),
                .init(color: ExploreLook.rgb(look.isDark ? 0x17171a : 0xf2f2f6), location: 0.55),
                .init(color: look.page, location: 1)
            ], startPoint: .top, endPoint: .bottom)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("explore.topic.detail.featured")
    }

    private func bentoGrid(_ items: ArraySlice<Book>, width: CGFloat, featured: Bool) -> some View {
        let gap: CGFloat = min(14, width * 0.04)
        let columnWidth = (width - gap) / 2
        let columns = Array(repeating: GridItem(.fixed(columnWidth), spacing: gap, alignment: .topLeading), count: 2)
        return LazyVGrid(columns: columns, alignment: .leading, spacing: 22) {
            ForEach(items) { book in
                NavigationLink {
                    BookDetailView(book: book, categoryBooks: books)
                } label: {
                    VStack(alignment: .leading, spacing: 10) {
                        ExploreReferenceCover(book: book, size: .init(
                            width: columnWidth, height: columnWidth * 1.52, radius: 4,
                            shadow: featured ? 0.30 : 0.17, blur: 8, y: 6
                        ))
                        bookCaption(book)
                    }
                    .frame(width: columnWidth, alignment: .leading)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(ExplorePress(scale: 0.97))
            }
        }
        .frame(width: width)
    }

    private func bookCaption(_ book: Book) -> some View {
        let fallback = nonblank(book.kind) ?? nonblank(book.originName)
        let detail = style == .bento ? nonblank(book.lastChapter) ?? fallback : fallback
        let meta = [nonblank(book.author), detail].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 4) {
            Text(book.name)
                .font(.headline)
                .foregroundStyle(look.title)
                .lineLimit(2)
            if !meta.isEmpty {
                Text(meta)
                    .font(.subheadline)
                    .foregroundStyle(secondary)
                    .lineLimit(2)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func nonblank(_ string: String?) -> String? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }
}
