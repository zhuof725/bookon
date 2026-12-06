import SwiftUI

/// 探索页：用白鸟社风格模块展示用户已配置书源中的内容。
struct ExploreView: View {
    @ThemePalette private var palette
    @EnvironmentObject private var appStore: AppStore
    @StateObject private var store: ExploreStore
    @State private var sheet: ExploreSheet?

    private enum ExploreSheet: Identifiable {
        case add(String)
        case manage
        case edit(ExploreBoard)
        var id: String {
            switch self {
            case .add(let id): return "add-" + id
            case .manage: return "manage"
            case .edit(let board): return "edit-" + board.id
            }
        }
    }

    init() { _store = StateObject(wrappedValue: ExploreStore()) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                if store.boards.isEmpty {
                    emptyState
                } else {
                    ForEach(store.boards) { board in
                        ExploreBoardCard(store: store, board: board,
                                         onEdit: { sheet = .edit(board) },
                                         onDelete: { remove(board) })
                    }
                    addCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 28)
        }
        .refreshable { await store.refreshAll(onlyLoaded: true) }
        .foregroundStyle(palette.primary)
        .background { AppThemeCanvas().ignoresSafeArea() }
        .navigationTitle("探索")
        .toolbar(.visible, for: .navigationBar)
        .toolbar { ToolbarItem(placement: .navigationBarTrailing) { menuButton } }
        .sheet(item: $sheet) { item in
            switch item {
            case .add(let id):
                ExploreBoardEditor(board: nil) { store.add($0) }
                    .id(id).environmentObject(appStore)
            case .manage:
                ExploreManageSheet(store: store).environmentObject(appStore)
            case .edit(let board):
                ExploreBoardEditor(board: board) { store.update($0.first ?? board) }
                    .environmentObject(appStore)
            }
        }
        .accessibilityIdentifier("explore.page")
    }

    private var emptyState: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.stack.3d.up")
                .font(.system(size: 40, weight: .light)).foregroundStyle(palette.secondary)
            Text("还没有探索模块").appFont(.system(size: 19, weight: .semibold))
            Text("添加模块并选择现有书源中的发现分类。")
                .appFont(.system(size: 13)).foregroundStyle(palette.secondary)
                .multilineTextAlignment(.center).lineSpacing(3)
            Button { sheet = .add(UUID().uuidString) } label: {
                Text("添加模块").appFont(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.onAccent).padding(.horizontal, 24).frame(height: 42)
                    .background { Capsule().fill(palette.accent) }
            }
            .buttonStyle(.plain).accessibilityIdentifier("explore.empty.primary")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, AppLayout.gapXL).padding(.vertical, AppLayout.gapXL)
    }

    private var addCard: some View {
        Button { sheet = .add(UUID().uuidString) } label: {
            HStack(spacing: 6) {
                Image(systemName: "plus").font(.system(size: 12, weight: .semibold))
                Text("添加模块").appFont(.system(size: 14, weight: .medium))
            }
            .foregroundStyle(palette.secondary).frame(maxWidth: .infinity).frame(height: 48)
            .background {
                RoundedRectangle(cornerRadius: AppLayout.radiusCard, style: .continuous)
                    .strokeBorder(palette.border.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityIdentifier("explore.addCard")
    }

    private var menuButton: some View {
        Menu {
            Button { sheet = .add(UUID().uuidString) } label: { Label("添加模块", systemImage: "plus") }
            Button { sheet = .manage } label: { Label("管理模块", systemImage: "slider.horizontal.3") }
            Divider()
            Button { Task { await store.refreshAll() } } label: {
                Label("刷新全部", systemImage: "arrow.clockwise")
            }
        } label: {
            HStack(spacing: 4) {
                Text("管理").appFont(.system(size: 14, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.primary).padding(.horizontal, 12).frame(height: 34)
            .background { Capsule().stroke(palette.border.opacity(0.6), lineWidth: 1) }
            .contentShape(Capsule())
        }
        .accessibilityIdentifier("explore.menu")
    }

    private func remove(_ board: ExploreBoard) {
        withAnimation(.easeInOut(duration: 0.2)) { store.remove(id: board.id) }
    }
}

/// 探索模块仅配置书源分类、白鸟社布局、显示数量和顺序。
struct ExploreManageSheet: View {
    @ThemePalette private var palette
    @EnvironmentObject private var appStore: AppStore
    @ObservedObject var store: ExploreStore
    @Environment(\.dismiss) private var dismiss
    @State private var sheet: ManageSheet?

    private enum ManageSheet: Identifiable {
        case add(String)
        case edit(ExploreBoard)
        var id: String {
            switch self {
            case .add(let id): return "add-" + id
            case .edit(let board): return "edit-" + board.id
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if store.boards.isEmpty {
                    Text("还没有模块。点右上角 + 添加一个。")
                        .appFont(.footnote).foregroundStyle(palette.secondary).independentGlassRow()
                } else {
                    Section {
                        ForEach(store.boards) { board in
                            Button { sheet = .edit(board) } label: { row(board) }
                                .buttonStyle(.plain).independentGlassRow()
                        }
                        .onMove { store.move(from: $0, to: $1) }
                        .onDelete { store.remove(at: $0) }
                    } footer: {
                        Text("点一行修改模块；点「编辑」可拖动排序或删除。")
                            .appFont(.caption).foregroundStyle(palette.secondary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background { AppThemeCanvas().ignoresSafeArea() }
            .navigationTitle("探索模块").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { sheet = .add(UUID().uuidString) } label: { Image(systemName: "plus") }
                        .accessibilityIdentifier("explore.manage.add")
                }
                ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() } }
            }
            .sheet(item: $sheet) { item in
                switch item {
                case .add(let id):
                    ExploreBoardEditor(board: nil) { store.add($0) }
                        .id(id).environmentObject(appStore)
                case .edit(let board):
                    ExploreBoardEditor(board: board) { store.update($0.first ?? board) }
                        .environmentObject(appStore)
                }
            }
        }
        .accessibilityIdentifier("explore.manage.page")
    }

    private func row(_ board: ExploreBoard) -> some View {
        HStack(spacing: 12) {
            Image(systemName: board.layout.symbol).font(.system(size: 16, weight: .medium))
                .foregroundStyle(palette.secondary).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(board.displayTitle).appFont(.system(size: 16, weight: .medium))
                    .foregroundStyle(palette.primary).lineLimit(1)
                Text(detail(board)).appFont(.system(size: 11.5))
                    .foregroundStyle(palette.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.secondary)
        }
        .contentShape(Rectangle()).padding(.vertical, 2)
    }

    private func detail(_ board: ExploreBoard) -> String {
        let names = board.visibleCategories.compactMap { appStore.source(for: $0.sourceURL)?.bookSourceName }
        let sources = Array(Set(names)).sorted().joined(separator: "、")
        return [board.layout.title, sources, "\(board.visibleCategories.count) 个分类"]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
