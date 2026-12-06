import Foundation
import SwiftUI

/// The scroll content starts at the parent's header origin (after the safe area).
/// The hero reserves 54 pt / 76 pt for an overlaid header and ends with 18 pt
/// before the next section. The parent owns the header and backdrop.
struct BookDetailHero<Cover: View>: View {
    let book: Book
    let isManga: Bool
    let colors: BookDetailHeroColors
    let sourceType: String
    let meta: String?
    let hasStarted: Bool
    let onShelf: Bool
    let onRead: () -> Void
    let onTOC: () -> Void
    let onShelfAction: () -> Void
    let onBookInfo: () -> Void
    @ViewBuilder let cover: () -> Cover

    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .headline) private var actionIconSize: CGFloat = 15

    var body: some View {
        VStack(spacing: 0) {
            portrait

            if !isManga, let latest = nonblank(book.lastChapter) {
                latestButton(latest)
                    .padding(.top, 12)
                identity
            } else {
                identity.padding(.top, isManga ? 16 : 23)
            }

            if isManga {
                mangaActions.padding(.top, 6)
            } else {
                novelPanel.padding(.top, 24)
            }
        }
        .padding(.top, isManga ? 76 : 54)
        .padding(.bottom, 18)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var portrait: some View {
        let shape = RoundedRectangle(cornerRadius: isManga ? 8 : 6, style: .continuous)
        let layout = BookDetailPortraitLayout(fraction: isManga ? 0.51 : 174.0 / 390,
                                              maximumWidth: isManga ? 258 : 224)
        return layout {
            cover()
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .background(colors.control)
                .overlay(alignment: .leading) {
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.24), location: 0),
                        .init(color: .white.opacity(0.18), location: 0.28),
                        .init(color: .black.opacity(0.12), location: 0.72),
                        .init(color: .clear, location: 1)
                    ], startPoint: .leading, endPoint: .trailing)
                    .frame(width: isManga ? 4 : 6)
                    .allowsHitTesting(false)
                }
                .clipShape(shape)
                .overlay {
                    shape.strokeBorder(colors.outline, lineWidth: 0.5)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(isManga ? 0.15 : 0.33),
                        radius: isManga ? 9 : 13, y: isManga ? 5 : 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("封面：\(book.name)")
                .accessibilityAddTraits(.isImage)
                .accessibilityIdentifier("detail.cover")
        }
    }

    private var identity: some View {
        VStack(spacing: isManga ? 1 : 7) {
            Text(book.name)
                .appFont(isManga ? .title.bold() : .title2.bold())
                .foregroundStyle(colors.foreground)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("detail.title")

            HStack(spacing: isManga ? 1 : 0) {
                Text(nonblank(book.author) ?? "作者未知")
                    .appFont(isManga ? .subheadline : .body)
                    .foregroundStyle(colors.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("detail.author")
                if isManga {
                    infoButton
                }
            }

            if let meta = nonblank(meta) {
                Text(meta)
                    .appFont(.subheadline)
                    .foregroundStyle(colors.secondary)
            }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 24)
    }

    private func latestButton(_ latest: String) -> some View {
        Button(action: onTOC) {
            HStack(spacing: 7) {
                Text(latest)
                    .appFont(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 10, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .foregroundStyle(colors.foreground)
            .padding(.bottom, 4)
            .overlay(alignment: .bottom) {
                Rectangle().fill(colors.outline).frame(height: 1)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(BookDetailHeroPressStyle())
        .accessibilityIdentifier("detail.latest")
        .accessibilityHint("打开目录")
        .padding(.horizontal, 24)
    }

    private var infoButton: some View {
        Button(action: onBookInfo) {
            Image(systemName: "info.circle")
                .font(.system(size: min(actionIconSize, 24), weight: .medium))
                .foregroundStyle(colors.secondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(BookDetailHeroPressStyle())
        .accessibilityLabel("书籍信息")
        .accessibilityIdentifier("detail.bookInfo")
    }

    private var novelPanel: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 0) {
                if let type = nonblank(sourceType) {
                    Text(type)
                        .appFont(.headline.bold())
                        .foregroundStyle(colors.foreground)
                        .fixedSize(horizontal: false, vertical: true)
                }
                infoButton
            }
            actionLayout {
                Button(action: onTOC) {
                    pill("目录", icon: "list.bullet", primary: false)
                }
                .buttonStyle(BookDetailHeroPressStyle())
                .accessibilityIdentifier("detail.hero.toc")

                readButton
            }
        }
        .padding(.horizontal, 15)
        .padding(.top, 7)
        .padding(.bottom, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(colors.panel, in: shape)
        .overlay {
            shape.strokeBorder(colors.outline.opacity(0.6), lineWidth: 0.5)
                .allowsHitTesting(false)
        }
        .padding(.horizontal, 20)
    }

    private var mangaActions: some View {
        actionLayout {
            readButton

            Button(action: onShelfAction) {
                Image(systemName: onShelf ? "checkmark" : "plus")
                    .font(.system(size: min(actionIconSize + 4, 28), weight: .medium))
                    .foregroundStyle(colors.foreground)
                    .frame(width: 46, height: 46)
                    .background(colors.control, in: Circle())
                    .overlay {
                        Circle().strokeBorder(colors.outline, lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                    .contentShape(Circle())
            }
            .buttonStyle(BookDetailHeroPressStyle())
            .accessibilityLabel(onShelf ? "移除书架" : "加入书架")
            .accessibilityIdentifier("detail.shelfAction")
        }
        .frame(maxWidth: typeSize.isAccessibilitySize ? 350 : 230)
        .padding(.horizontal, 20)
    }

    private var actionLayout: AnyLayout {
        if typeSize.isAccessibilitySize {
            AnyLayout(VStackLayout(spacing: 10))
        } else {
            AnyLayout(HStackLayout(spacing: 10))
        }
    }

    private var readButton: some View {
        Button(action: onRead) {
            pill(hasStarted ? "继续阅读" : "开始阅读",
                 icon: isManga ? "play.fill" : nil, primary: true)
        }
        .buttonStyle(BookDetailHeroPressStyle())
        .accessibilityIdentifier("detail.read")
    }

    private func pill(_ title: LocalizedStringKey, icon: String?, primary: Bool) -> some View {
        HStack(spacing: 8) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: actionIconSize, weight: .semibold))
                    .accessibilityHidden(true)
            }
            Text(title)
                .appFont(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(primary ? colors.onAccent : colors.foreground)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, minHeight: isManga ? 46 : 48)
        .background(primary ? colors.accent : colors.control, in: Capsule())
        .overlay {
            Capsule().strokeBorder(primary ? colors.onAccent.opacity(0.16) : colors.outline,
                                   lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .contentShape(Capsule())
    }

    private func nonblank(_ text: String?) -> String? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return text
    }
}

/// A vertical scroll view proposes a width but no height. Size the artwork from
/// that width and give the parent the exact 2:3 height in the same layout pass.
private struct BookDetailPortraitLayout: Layout {
    let fraction: CGFloat
    let maximumWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let proposedWidth = proposal.width ?? 390
        let width = proposedWidth.isFinite ? max(0, proposedWidth) : maximumWidth / fraction
        let coverWidth = min(width * fraction, maximumWidth)
        return CGSize(width: width, height: coverWidth * 1.5)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = min(bounds.width * fraction, maximumWidth)
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
                              proposal: ProposedViewSize(width: width, height: width * 1.5))
    }
}

private struct BookDetailHeroPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.78 : 1)
    }
}
