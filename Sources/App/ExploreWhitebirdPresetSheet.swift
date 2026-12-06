import SwiftUI

/// 逐节绑定真实的书源分类，确认后只追加已配置的板块。
struct ExploreWhitebirdPresetSheet: View {
    private typealias Role = ExploreWhitebirdPreset.Role

    @EnvironmentObject private var appStore: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var bindings: [Role: [ExploreCategory]] = [:]
    @State private var pickingRole: Role?

    private let onAdd: ([ExploreBoard]) -> Void

    init(onAdd: @escaping ([ExploreBoard]) -> Void) {
        self.onAdd = onAdd
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("为想添加的板块选择书源里的发现分类。未绑定的板块会跳过，不会替换当前模块。")
                        .appFont(.footnote)
                }
                ForEach(Role.allCases) { role in
                    roleSection(role)
                }
            }
            .scrollContentBackground(.hidden)
            .background { AppThemeCanvas().ignoresSafeArea() }
            .navigationTitle("白鸟社首页模板")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("追加 \(bindings.count) 个") { addBoards() }
                        .disabled(bindings.isEmpty)
                        .accessibilityIdentifier("explore.whitebird.add")
                }
            }
            .sheet(item: $pickingRole) { role in
                ExploreSourcePicker(allowsMultiple: role.layout.usesAllCategories) { picked in
                    bind(picked, to: role)
                }
                .environmentObject(appStore)
            }
        }
        .accessibilityIdentifier("explore.whitebird.page")
    }

    private func roleSection(_ role: Role) -> some View {
        let categories = bindings[role] ?? []
        return Section {
            ForEach(categories) { category in
                VStack(alignment: .leading, spacing: 2) {
                    Text(category.title).appFont(.body)
                    Text(appStore.source(for: category.sourceURL)?.bookSourceName ?? "书源已删除")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in
                var remaining = categories
                remaining.remove(atOffsets: offsets)
                bindings[role] = remaining.isEmpty ? nil : remaining
            }
            Button {
                pickingRole = role
            } label: {
                Label(pickTitle(for: role, bound: !categories.isEmpty), systemImage: "plus.circle")
                    .appFont(.body)
            }
            .accessibilityIdentifier("explore.whitebird.bind.\(role.rawValue)")
        } header: {
            Text(role.title)
        } footer: {
            Text(role.layout.detail)
                .appFont(.caption)
        }
    }

    private func pickTitle(for role: Role, bound: Bool) -> String {
        if !bound { return "选择分类" }
        return role.layout.usesAllCategories ? "添加分类" : "更换分类"
    }

    private func bind(_ picked: [ExploreCategory], to role: Role) {
        if role.layout.usesAllCategories {
            var categories = bindings[role] ?? []
            for category in picked where !categories.contains(where: { $0.id == category.id }) {
                categories.append(category)
            }
            if !categories.isEmpty { bindings[role] = categories }
        } else if let first = picked.first {
            bindings[role] = [first]
        }
    }

    private func addBoards() {
        let boards = ExploreWhitebirdPreset.boards(bindings: bindings)
        guard !boards.isEmpty else { return }
        onAdd(boards)
        dismiss()
    }
}
