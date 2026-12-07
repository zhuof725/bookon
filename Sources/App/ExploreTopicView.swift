import SwiftUI

/// 首页专题卡纵向打开独立详情，而不是跳转到通用发现书单。
struct ExploreTopicView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var store: ExploreStore
    let category: ExploreCategory
    let sourceName: String
    let subtitle: String?
    let tags: [String]
    let style: ExploreEditorialStyle
    let palette: ExploreTopicPalette

    private var metadata: String? {
        var seen = Set<String>()
        let values = (tags + [sourceName]).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
        return values.isEmpty ? nil : values.joined(separator: " · ")
    }

    var body: some View {
        ExploreTopicContent(style: style, palette: palette, title: category.title, subtitle: subtitle,
                            metadata: metadata, books: store.books(for: category) ?? []) {
            topicTail
        }
        .modifier(ExploreTopicChrome(style: style, palette: palette, back: { backButton }, options: { menuButton }))
        .task(id: category.key) { await store.load(category) }
    }

    private var controlTint: Color? { style == .stack ? palette.control : nil }

    private var backButton: some View {
        Button { dismiss() } label: {
            ExploreCircleControl(symbol: "chevron.backward", tint: controlTint)
        }
        .buttonStyle(ExplorePress(scale: 0.95))
        .accessibilityLabel("返回探索")
        .accessibilityIdentifier("explore.topic.detail.back")
    }

    private var menuButton: some View {
        Menu {
            Button {
                Task { await store.load(category, force: true) }
            } label: {
                Label("刷新专题", systemImage: "arrow.clockwise")
            }
            .disabled(store.isLoading(category))
        } label: {
            ExploreCircleControl(symbol: "ellipsis", tint: controlTint)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("专题选项")
        .accessibilityIdentifier("explore.topic.detail.menu")
    }

    @ViewBuilder private var topicTail: some View {
        if store.books(for: category)?.isEmpty == false {
            ExplorePaginationTail(store: store, category: category, axis: .vertical)
        } else {
            let look = ExploreLook(isDark: scheme == .dark)
            VStack(spacing: 8) {
                if store.isLoading(category) || store.isIdle(category) {
                    ProgressView().controlSize(.small)
                    Text("正在加载书单…")
                } else if store.hasFailed(category) {
                    Text("书单加载失败")
                    Button("重试") { Task { await store.load(category, force: true) } }
                } else {
                    Text("暂无书目")
                }
            }
            .font(.footnote)
            .foregroundStyle(look.secondary)
            .padding(.vertical, 26)
            .frame(maxWidth: .infinity)
        }
    }
}
