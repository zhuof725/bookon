import SwiftUI
import UIKit

@MainActor
struct ReaderRegexHighlightSettings: View {
    @ObservedObject var preferences: ReaderRegexHighlightPreferences
    @Environment(\.dismiss) private var dismiss
    @State private var editMode: EditMode = .inactive
    @State private var editor: EditorRequest?

    init(preferences: ReaderRegexHighlightPreferences) {
        self.preferences = preferences
    }

    var body: some View {
        NavigationStack {
            List {
                globalSection
                summarySection
                builtinSection
                customSection
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(20)
            .environment(\.editMode, $editMode)
            .navigationTitle("正则高亮")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .accessibilityIdentifier("reader.regexHighlight.done")
                    Menu {
                        Button {
                            addRule()
                        } label: {
                            Label("添加自定义规则", systemImage: "plus")
                        }
                        .disabled(!preferences.canAddCustomRule)
                        Button {
                            withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                        } label: {
                            Label(editMode.isEditing ? "结束编辑" : "编辑", systemImage: "pencil")
                        }
                        .disabled(preferences.customRules.isEmpty)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("更多规则操作")
                    .accessibilityIdentifier("reader.regexHighlight.menu")
                }
            }
            .onChange(of: preferences.customRules.count) { _, count in
                if count == 0 { editMode = .inactive }
            }
        }
        .tint(Color.primary)
        .sheet(item: $editor) { request in
            RegexHighlightRuleEditor(preferences: preferences, request: request)
        }
    }

    private var globalSection: some View {
        Section {
            Toggle("启用正则高亮", isOn: Binding(get: { preferences.isEnabled }, set: { enabled in
                preferences.setEnabled(enabled)
            }))
            .appFont(.headline)
            .accessibilityIdentifier("reader.regexHighlight.enabled")
            Text(preferences.isEnabled
                 ? "当前已开启，启用的规则会为阅读页中的匹配文字着色。"
                 : "当前已关闭，下面的规则只做配置，不会参与阅读页匹配。")
                .font(.subheadline)
                .listRowSeparator(.hidden)
        }
    }

    private var summarySection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 12) {
                        summaryCount(preferences.enabledCount, "已启用")
                        Divider()
                        summaryCount(preferences.builtinRules.count, "内置")
                        Divider()
                        summaryCount(preferences.customRules.count, "自定义")
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 8) {
                        summaryCount(preferences.enabledCount, "已启用")
                        summaryCount(preferences.builtinRules.count, "内置")
                        summaryCount(preferences.customRules.count, "自定义")
                    }
                }
                Text("常用引号已经内置。平时只需要开关或改颜色；要做特殊高亮时，再新增自定义规则。")
                    .font(.subheadline)
                Text(preferences.isEnabled ? "全局开关已开启" : "全局开关关闭中")
                    .font(.subheadline)
                    .foregroundStyle(preferences.isEnabled ? Color.secondary : Color.orange)
            }
            .padding(.vertical, 10)
        }
    }

    private func summaryCount(_ count: Int, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(count, format: .number).font(.title3.weight(.semibold)).monospacedDigit()
            Text(label).font(.subheadline).fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private var builtinSection: some View {
        Section {
            ForEach(preferences.builtinRules) { rule in
                ruleRow(rule).listRowSeparator(.hidden)
            }
        } header: {
            sectionTitle("内置规则")
        } footer: {
            Text("内置规则不能删除。需要改匹配方式时，直接复制一条为自定义规则再改。")
                .appFont(.footnote)
        }
    }

    private var customSection: some View {
        Section {
            if preferences.customRules.isEmpty {
                VStack(spacing: 14) {
                    Image(systemName: "text.badge.plus")
                        .font(.system(size: 36))
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                    Text("还没有自定义规则").font(.headline)
                    Text("常用的引号规则已经内置。只有在你想做特殊匹配时，再新增自定义规则就行。")
                        .font(.body)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 260)
                }
                .frame(maxWidth: .infinity, minHeight: 218)
                .padding(.vertical, 12)
                .listRowSeparator(.hidden)
            } else {
                ForEach(preferences.customRules) { rule in
                    if editMode.isEditing {
                        ruleLabel(rule).listRowSeparator(.hidden)
                    } else {
                        ruleRow(rule).listRowSeparator(.hidden)
                    }
                }
                .onMove { indices, target in preferences.moveCustomRules(from: indices, to: target) }
                .onDelete { indices in preferences.deleteCustomRules(at: indices) }
            }
            Button { addRule() } label: {
                Label("添加自定义规则", systemImage: "plus.circle.fill")
                    .appFont(.body)
                    .frame(maxWidth: .infinity, minHeight: 35, alignment: .leading)
            }
            .disabled(!preferences.canAddCustomRule)
            .accessibilityIdentifier("reader.regexHighlight.add")
        } header: {
            sectionTitle("自定义规则")
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("自定义规则排在内置规则之后；重叠时，位置靠后的规则覆盖前面的颜色。左滑可删除，点右上角“编辑”可排序。")
                if !preferences.canAddCustomRule {
                    Text("已达到 \(ReaderRegexHighlightMatcher.maximumCustomRules) 条自定义规则的上限。")
                }
            }
            .appFont(.footnote)
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title).appFont(.headline).foregroundStyle(.primary).textCase(nil)
    }

    private func ruleLabel(_ rule: ReaderRegexHighlightRule) -> some View {
        HStack(spacing: 8) {
            Circle().fill(rule.color.swiftUIColor).frame(width: 10, height: 10).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(rule.name).font(.subheadline.weight(.medium)).lineLimit(1)
                    if rule.isBuiltin {
                        Text("内置").font(.caption2)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.primary.opacity(0.07), in: Capsule())
                            .fixedSize()
                    }
                }
                Text(verbatim: rule.pattern)
                    .font(.system(.caption, design: .monospaced))
                    .lineLimit(1)
            }
        }
    }

    private func ruleRow(_ rule: ReaderRegexHighlightRule) -> some View {
        HStack(spacing: 8) {
            Toggle(rule.name, isOn: Binding(get: { rule.isEnabled }, set: {
                preferences.setRuleEnabled($0, id: rule.id)
            }))
            .labelsHidden()
            .accessibilityIdentifier("reader.regexHighlight.rule.\(rule.id).toggle")

            Button {
                editor = EditorRequest(rule: rule, title: rule.isBuiltin ? "内置规则" : "编辑自定义规则")
            } label: {
                ruleLabel(rule).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHint(rule.isBuiltin ? "查看表达式，更改开关或颜色" : "编辑规则")
            .accessibilityIdentifier("reader.regexHighlight.rule.\(rule.id).edit")

            if rule.isBuiltin {
                Button {
                    editor = EditorRequest(rule: rule.customCopy(), title: "复制为自定义规则")
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(.subheadline)
                        .frame(minWidth: 34, minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .disabled(!preferences.canAddCustomRule)
                .accessibilityLabel("复制\(rule.name)为自定义规则")
                .accessibilityIdentifier("reader.regexHighlight.rule.\(rule.id).copy")
            }
            Button {
                editor = EditorRequest(rule: rule, title: rule.isBuiltin ? "内置规则" : "编辑自定义规则")
            } label: {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 20, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .accessibilityHidden(true) // The labelled edit button exposes the same action.
        }
        .padding(.vertical, 2)
    }

    private func addRule() {
        editor = EditorRequest(rule: .init(), title: "添加自定义规则")
    }
}

private struct EditorRequest: Identifiable {
    let rule: ReaderRegexHighlightRule
    let title: String
    var id: String { rule.id }
}

@MainActor
private struct RegexHighlightRuleEditor: View {
    let preferences: ReaderRegexHighlightPreferences
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ReaderRegexHighlightRule
    @State private var error: String?

    init(preferences: ReaderRegexHighlightPreferences, request: EditorRequest) {
        self.preferences = preferences
        self.title = request.title
        _draft = State(initialValue: request.rule)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("规则设置") {
                    Toggle("启用规则", isOn: $draft.isEnabled)
                    ColorPicker("高亮颜色", selection: color, supportsOpacity: false)
                        .accessibilityIdentifier("reader.regexHighlight.editor.color")
                    if draft.isBuiltin {
                        LabeledContent("名称", value: draft.name)
                    } else {
                        TextField("规则名称", text: $draft.name)
                            .accessibilityIdentifier("reader.regexHighlight.editor.name")
                    }
                }
                Section {
                    if draft.isBuiltin {
                        Text(verbatim: draft.pattern)
                            .font(.system(.body, design: .monospaced))
                            .textSelection(.enabled)
                    } else {
                        TextField("输入表达式，例如：第[0-9]+章", text: $draft.pattern, axis: .vertical)
                            .font(.system(.body, design: .monospaced))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .lineLimit(2...5)
                            .accessibilityIdentifier("reader.regexHighlight.editor.pattern")
                    }
                } header: {
                    Text("正则表达式")
                } footer: {
                    if draft.isBuiltin {
                        Text("内置表达式不能修改。可从规则列表复制为自定义规则后编辑。")
                    } else {
                        Text("使用 ICU 正则语法，每个段落独立匹配。只为非空匹配着色；表达式过长或匹配过于复杂时会受到限制。")
                    }
                }
                if let error {
                    Section {
                        Label(error, systemImage: "exclamationmark.circle")
                            .foregroundStyle(.red)
                            .accessibilityIdentifier("reader.regexHighlight.editor.error")
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: draft.name) { _, _ in error = nil }
            .onChange(of: draft.pattern) { _, _ in error = nil }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: save)
                        .accessibilityIdentifier("reader.regexHighlight.editor.save")
                }
            }
        }
        .tint(Color.primary)
    }

    private var color: Binding<Color> {
        Binding(get: { draft.color.swiftUIColor }, set: {
            var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
            if UIColor($0).getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
                draft.color = .init(red: Double(red), green: Double(green), blue: Double(blue))
            }
        })
    }

    private func save() {
        do {
            if draft.isBuiltin {
                preferences.setRuleAppearance(id: draft.id, isEnabled: draft.isEnabled, color: draft.color)
            } else {
                try preferences.saveCustomRule(draft)
            }
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

private extension ReaderRegexHighlightColor {
    var swiftUIColor: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
}
