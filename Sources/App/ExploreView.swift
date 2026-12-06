import SwiftUI

/// 探索页：用白鸟社风格模块展示用户已配置书源中的内容。
struct ExploreView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var appStore: AppStore
    @StateObject private var store = ExploreStore()
    @State private var sheet: ExploreSheet?
    @State private var showsSections = false

    private enum ExploreSheet: Identifiable {
        case add(String), manage, template(String), edit(ExploreBoard)
        var id: String {
            switch self {
            case .add(let id): return "add-" + id
            case .manage: return "manage"
            case .template(let id): return "template-" + id
            case .edit(let board): return "edit-" + board.id
            }
        }
    }

    private var look: ExploreLook { ExploreLook(isDark: scheme == .dark) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ExploreHomeHeader {
                        Button { setSections(!showsSections) } label: { ExploreHomePill(title: "分区") }
                            .buttonStyle(ExplorePress(scale: 0.92))
                            .opacity(store.boards.isEmpty ? 0.45 : 1)
                            .disabled(store.boards.isEmpty)
                            .accessibilityIdentifier("explore.sections.toggle")
                        menuButton
                    }
                    if store.boards.isEmpty {
                        emptyState
                    } else {
                        ForEach(store.boards) { board in
                            ExploreBoardCard(store: store, board: board,
                                             onEdit: { sheet = .edit(board) },
                                             onDelete: { remove(board) })
                                .id(board.id)
                        }
                    }
                }
                .padding(.bottom, 28) // 原生 TabView 已占底部安全区，不再重复预留网页浮栏。
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .refreshable { await store.refreshAll(onlyLoaded: true) }
            .accessibilityHidden(showsSections)
            .overlay(alignment: .topTrailing) {
                if showsSections {
                    ZStack(alignment: .topTrailing) {
                        Color.clear.contentShape(Rectangle())
                            .onTapGesture { setSections(false) }
                            .accessibilityHidden(true)
                        ExploreSectionPopover(boards: store.boards) { id in
                            setSections(false)
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                                proxy.scrollTo(id, anchor: .top)
                            }
                        } onDismiss: {
                            setSections(false)
                        }
                        .padding(.top, 54).padding(.trailing, 16)
                    }
                    .transition(.opacity)
                }
            }
        }
        .background { look.page.ignoresSafeArea() }
        .navigationTitle("探索")
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $sheet) { item in
            switch item {
            case .add(let id):
                ExploreBoardEditor(board: nil) { store.add($0) }
                    .id(id).environmentObject(appStore)
            case .manage:
                ExploreManageSheet(store: store).environmentObject(appStore)
            case .template(let id):
                ExploreWhitebirdPresetSheet { store.add($0) }
                    .id(id).environmentObject(appStore)
            case .edit(let board):
                ExploreBoardEditor(board: board) { store.update($0.first ?? board) }
                    .environmentObject(appStore)
            }
        }
        .accessibilityIdentifier("explore.page")
    }

    private func setSections(_ value: Bool) {
        withAnimation(reduceMotion ? nil : .easeOut(duration: 0.16)) { showsSections = value }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("还没有探索模块").font(.system(size: 19, weight: .semibold))
                .foregroundStyle(look.title)
            Text("选用首页模板，给栏目绑定你的书源分类。")
                .font(.system(size: 13)).foregroundStyle(look.secondary)
            Button { sheet = .template(UUID().uuidString) } label: {
                ExploreHomePill(title: "使用首页模板")
            }
            .buttonStyle(ExplorePress(scale: 0.92))
            .accessibilityIdentifier("explore.empty.primary")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, ExploreLook.leading)
        .padding(.vertical, 24)
    }

    private var menuButton: some View {
        Menu {
            Button { sheet = .template(UUID().uuidString) } label: {
                Label("白鸟社首页模板", systemImage: "square.stack.3d.up")
            }
            Button { sheet = .add(UUID().uuidString) } label: { Label("添加模块", systemImage: "plus") }
            Button { sheet = .manage } label: { Label("管理模块", systemImage: "slider.horizontal.3") }
            Divider()
            Button { Task { await store.refreshAll() } } label: {
                Label("刷新全部", systemImage: "arrow.clockwise")
            }
            .disabled(store.refreshing || store.boards.isEmpty)
        } label: {
            ExploreHomePill(title: "管理")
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
