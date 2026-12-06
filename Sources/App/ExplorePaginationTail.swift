import SwiftUI

struct ExplorePaginationTail: View {
    @Environment(\.colorScheme) private var scheme
    @ObservedObject var store: ExploreStore
    let category: ExploreCategory
    let axis: Axis

    var body: some View {
        if let page = store.nextPage(for: category) {
            let failed = store.hasFailedMore(category)
            let loading = store.isLoadingMore(category) || store.isLoading(category)
            let look = ExploreLook(isDark: scheme == .dark)
            Group {
                if loading {
                    ProgressView().controlSize(.small)
                        .accessibilityLabel("正在加载更多")
                } else {
                    Button(failed ? "重试" : "加载更多") {
                        Task { await store.loadMore(category, page: page, retry: failed) }
                    }
                    .buttonStyle(.plain)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 4)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                    .accessibilityIdentifier("explore.pagination.more")
                    .accessibilityHint(failed ? "上一页之后的书目未能加载" : "")
                }
            }
            .foregroundStyle(look.secondary)
            .frame(width: axis == .horizontal ? 62 : nil, height: axis == .horizontal ? 236 : 48)
            .modifier(ExploreEndVisibility(axis: axis) {
                Task { await store.loadMore(category, page: page) }
            })
            .id(page)
        }
    }
}
