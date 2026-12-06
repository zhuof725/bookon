import SwiftUI

/// 简介保持原有的 HTML 渲染和本地编辑，仅改变版式。
struct BookDetailIntro: View {
    let book: Book
    let title: String?
    let foreground: Color
    let secondary: Color
    let backdrop: Color
    let onEdit: (() -> Void)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @State private var collapsedHeight: CGFloat = 0
    @State private var naturalHeight: CGFloat = 0
    @State private var richHeight: CGFloat = 0

    private var intro: BookIntro? { BookIntro.parse(book.intro) }
    private var lineLimit: Int { title == nil ? 4 : 6 }
    private var clipped: Bool { naturalHeight > collapsedHeight + 1 && collapsedHeight > 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                Text(title).appFont(.title2.weight(.bold)).foregroundStyle(foreground)
                    .accessibilityAddTraits(.isHeader)
            }
            if let intro, intro.kind.isRich {
                RichIntroWebView(html: intro.renderBody, textColor: foreground, secondaryColor: secondary,
                                 source: AppStore.shared.source(for: book.origin), height: $richHeight)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: max(richHeight, 1))
                    .accessibilityIdentifier("detail.intro")
            } else {
                plainIntro(intro?.plainText ?? "")
            }
            if let onEdit {
                Button(action: onEdit) {
                    Label("编辑简介", systemImage: "square.and.pencil").appFont(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain).foregroundStyle(foreground)
                .accessibilityIdentifier("detail.editIntro")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: book.intro) { _, _ in expanded = false }
    }

    private func plainIntro(_ text: String) -> some View {
        let display = text.isEmpty ? "暂无简介" : text
        let style = text.isEmpty || title == nil ? secondary : foreground
        return VStack(alignment: .leading, spacing: 4) {
            paragraph(display, limit: expanded ? nil : lineLimit)
                .foregroundStyle(style)
                .accessibilityIdentifier("detail.intro")
                .background {
                    // Use two invisible copies at the exact same width and in the same font.
                    // String length does not tell us whether the intro was truncated.
                    if !text.isEmpty {
                        ZStack(alignment: .topLeading) {
                            paragraph(display, limit: lineLimit)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { collapsedHeight = $0 }
                            paragraph(display, limit: nil)
                                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { naturalHeight = $0 }
                        }
                        .hidden().accessibilityHidden(true).allowsHitTesting(false)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if clipped && !expanded {
                        toggle("更多")
                            .padding(.leading, 14)
                            .background {
                                LinearGradient(stops: [.init(color: backdrop.opacity(0), location: 0),
                                                       .init(color: backdrop, location: 0.32)],
                                               startPoint: .leading, endPoint: .trailing)
                            }
                    }
                }
            if clipped && expanded {
                toggle("收起")
            }
        }
    }

    private func paragraph(_ text: String, limit: Int?) -> some View {
        Text(text).appFont(.body).lineSpacing(5)
            .lineLimit(limit).fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func toggle(_ text: String) -> some View {
        Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { expanded.toggle() }
        } label: {
            Text(text).appFont(.body.weight(.bold)).foregroundStyle(foreground)
                .frame(minWidth: 44, minHeight: 29, alignment: .trailing)
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("detail.introExpand")
    }
}

/// 同 IP 必须明确由书源提供；同类书单使用当前分类和书架的真实书目。
struct BookDetailRelatedSections: View {
    @ThemePalette private var palette
    let book: Book
    let similar: [Book]
    let inset: CGFloat
    let onOpen: (Book) -> Void

    var body: some View {
        if let works = book.relatedWorks, !works.isEmpty {
            VStack(alignment: .leading, spacing: 13) {
                heading("同 IP 衍生作品")
                ForEach(works) { work in
                    relatedRow(work.asBook(origin: book.origin, originName: book.originName), note: work.note)
                }
            }
            .padding(.horizontal, inset).padding(.vertical, 20)
            .frame(maxWidth: 680).frame(maxWidth: .infinity, alignment: .center)
            divider
        }
        if !similar.isEmpty {
            VStack(alignment: .leading, spacing: 15) {
                heading("更多同类作品")
                    .padding(.horizontal, inset).frame(maxWidth: 680, alignment: .leading)
                    .frame(maxWidth: .infinity)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 14) {
                        ForEach(similar) { candidate in similarCard(candidate) }
                    }
                    .padding(.horizontal, inset)
                    .padding(.bottom, 14)
                }
                .scrollIndicators(.hidden)
                .accessibilityIdentifier("detail.similar.rail")
            }
            .padding(.vertical, 22)
            divider
        }
    }

    private var divider: some View {
        Rectangle().fill(palette.border).frame(height: 0.5).padding(.horizontal, inset)
            .frame(maxWidth: 680).frame(maxWidth: .infinity).accessibilityHidden(true)
    }

    private func heading(_ text: String) -> some View {
        Text(text).appFont(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
    }

    private func relatedRow(_ candidate: Book, note: String?) -> some View {
        Button { onOpen(candidate) } label: {
            HStack(spacing: 14) {
                thumbnail(candidate, width: 47, height: 68)
                VStack(alignment: .leading, spacing: 5) {
                    Text(candidate.name).appFont(.body.weight(.semibold)).foregroundStyle(palette.primary)
                    if let note = note ?? candidate.kind, !note.isEmpty {
                        Text(note).appFont(.subheadline).foregroundStyle(palette.secondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                ViewThatFits {
                    Text("前往查看 ›").appFont(.subheadline.weight(.semibold)).fixedSize()
                    Image(systemName: "chevron.forward").accessibilityHidden(true)
                }
                .foregroundStyle(palette.accent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("detail.related.work")
    }

    private func similarCard(_ candidate: Book) -> some View {
        Button { onOpen(candidate) } label: {
            VStack(alignment: .leading, spacing: 4) {
                thumbnail(candidate, width: 126, height: 189).padding(.bottom, 6)
                if let latest = candidate.lastChapter, !latest.isEmpty {
                    Text(latest).appFont(.caption).foregroundStyle(palette.secondary).lineLimit(1)
                }
                Text(candidate.name).appFont(.body.weight(.semibold)).foregroundStyle(palette.primary).lineLimit(1)
                if !candidate.author.isEmpty {
                    Text(candidate.author).appFont(.caption).foregroundStyle(palette.secondary).lineLimit(1)
                }
            }
            .frame(width: 126, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("detail.similar.work")
    }

    private func thumbnail(_ candidate: Book, width: CGFloat, height: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 5)
        return ShelfCoverImage(url: BookCoverLocation.url(for: candidate), origin: candidate.origin)
            .frame(width: width, height: height)
            .overlay(alignment: .leading) {
                LinearGradient(colors: [.black.opacity(0.25), .white.opacity(0.24), .clear],
                               startPoint: .leading, endPoint: .trailing).frame(width: 5)
            }
            .clipShape(shape)
            .overlay { shape.strokeBorder(palette.border, lineWidth: 0.5) }
            .shadow(color: .black.opacity(0.15), radius: 7, y: 5)
            .accessibilityHidden(true)
    }
}
