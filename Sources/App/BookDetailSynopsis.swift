import SwiftUI

struct BookDetailSynopsis: View {
    @ThemePalette private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let book: Book
    let onEdit: (() -> Void)?
    @State private var expanded = false
    @State private var measured: CGFloat = 0
    @State private var clamped: CGFloat = 0
    @State private var richHeight: CGFloat = 0

    private let collapsedLimit = 6
    private var overflows: Bool { clamped > 0 && measured > clamped + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("剧情简介").appFont(.title3.bold()).accessibilityAddTraits(.isHeader)
            if let intro = BookIntro.parse(book.intro) {
                if intro.kind.isRich {
                    RichIntroWebView(html: intro.renderBody, textColor: palette.primary,
                                     secondaryColor: palette.secondary, source: AppStore.shared.source(for: book.origin),
                                     height: $richHeight)
                        .frame(height: max(richHeight, 1))
                        .accessibilityIdentifier("detail.intro")
                } else {
                    plain(intro.plainText)
                }
            } else {
                Text("暂无简介").appFont(.body).foregroundStyle(palette.secondary)
                    .accessibilityIdentifier("detail.intro")
            }
            if let onEdit {
                Button(action: onEdit) {
                    Label("编辑简介", systemImage: "square.and.pencil").appFont(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain).foregroundStyle(palette.accent)
                .accessibilityIdentifier("detail.editIntro")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: book.intro) { _, _ in expanded = false }
    }

    private func plain(_ text: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            paragraph(text, limit: expanded ? nil : collapsedLimit)
                .accessibilityIdentifier("detail.intro")
                .background {
                    ZStack(alignment: .topLeading) {
                        paragraph(text, limit: nil)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured = $0 }
                        paragraph(text, limit: collapsedLimit)
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { clamped = $0 }
                    }
                    .hidden().accessibilityHidden(true).allowsHitTesting(false)
                }
            if overflows {
                Button {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { expanded.toggle() }
                } label: {
                    Text(expanded ? "收起" : "更多").appFont(.subheadline.bold())
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(palette.accent)
                .accessibilityIdentifier("detail.introExpand")
            }
        }
    }

    private func paragraph(_ text: String, limit: Int?) -> some View {
        Text(text).appFont(.body).lineSpacing(5).lineLimit(limit)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
