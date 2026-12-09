import SwiftUI

/// 可选页眉/页脚只呈现真实书名、章名和页码/进度。
enum ReaderRunningFurniture {
    static let height: CGFloat = 16
    static let outerSpace: CGFloat = 8
}

struct ReaderRunningHeader: View {
    let title: String
    let chapter: String
    let foreground: Color

    var body: some View {
        HStack(spacing: 10) {
            Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("reader.header.title")
            Text(chapter).lineLimit(1).frame(maxWidth: 110, alignment: .trailing)
                .accessibilityIdentifier("reader.header.chapter")
        }
        .appFont(.caption2)
        .foregroundStyle(foreground.opacity(0.58))
        .frame(height: ReaderRunningFurniture.height)
        .overlay(alignment: .bottom) {
            Rectangle().fill(foreground.opacity(0.15)).frame(height: 0.5).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("reader.header")
    }
}

struct ReaderRunningFooter: View {
    let title: String
    let chapter: String
    let position: String
    let foreground: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(title).lineLimit(1).accessibilityIdentifier("reader.footer.title")
            Spacer(minLength: 2)
            Text(chapter).lineLimit(1).frame(maxWidth: 120)
                .accessibilityIdentifier("reader.footer.chapter")
            Spacer(minLength: 2)
            Text(position).monospacedDigit().lineLimit(1)
                .accessibilityIdentifier("reader.footer.position")
        }
        .appFont(.caption2).foregroundStyle(foreground.opacity(0.58))
        .frame(height: ReaderRunningFurniture.height)
        .overlay(alignment: .top) {
            Rectangle().fill(foreground.opacity(0.15)).frame(height: 0.5).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("reader.footer")
    }
}
