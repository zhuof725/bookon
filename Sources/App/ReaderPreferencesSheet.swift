import SwiftUI
import UIKit

/// 完整设置是原生大面板；读页保留原有浮动快设，入口可直接选中对应栏。
enum ReaderPreferencesTab: String, CaseIterable, Identifiable {
    case theme, display, speech
    var id: String { rawValue }
    var title: String {
        switch self { case .theme: "主题"; case .display: "显示"; case .speech: "朗读" }
    }
}

struct ReaderPreferencesSheet<Speech: View>: View {
    @ObservedObject var settings: ReadSettings
    let onEditFurniture: (() -> Void)?
    @ViewBuilder let speech: () -> Speech
    @State private var tab: ReaderPreferencesTab
    @State private var route: ReaderSettingsDestination?
    @State private var presentsRegexRules = false
    @Environment(\.dismiss) private var dismiss
    @ThemePalette private var palette

    init(settings: ReadSettings, initialTab: ReaderPreferencesTab, onEditFurniture: (() -> Void)? = nil,
         @ViewBuilder speech: @escaping () -> Speech) {
        self.settings = settings
        self.onEditFurniture = onEditFurniture
        self.speech = speech
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        NavigationStack {
            Form {
                switch tab {
                case .theme: ReaderThemeSettings(settings: settings, onOpen: { route = $0 })
                case .display: ReaderDisplaySettings(settings: settings, onOpenRegexRules: { presentsRegexRules = true })
                case .speech: speech()
                }
            }
            .id(tab)
            .scrollContentBackground(.hidden)
            .background { AppThemeCanvas().ignoresSafeArea() }
            .foregroundStyle(palette.primary)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { tabs }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("reader.settings.done")
                }
            }
            .navigationDestination(item: $route) { target in
                ReaderSettingsForm(settings: settings, destination: target, onEditFurniture: onEditFurniture)
            }
        }
        .readerInterfaceFont(settings.interfaceUsesThemeFont)
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
        .sheet(isPresented: $presentsRegexRules) {
            ReaderRegexHighlightSettings(preferences: .shared)
                .readerInterfaceFont(settings.interfaceUsesThemeFont)
                .presentationDetents([.large])
                .presentationDragIndicator(.hidden)
        }
        .accessibilityIdentifier("reader.preferences")
    }

    private var tabs: some View {
        Picker("阅读设置分类", selection: $tab) {
            ForEach(ReaderPreferencesTab.allCases) { item in Text(item.title).tag(item) }
        }
        .pickerStyle(.segmented)
        .frame(minWidth: 156, idealWidth: 207, maxWidth: 252)
        .accessibilityIdentifier("reader.settings.tabs")
    }
}

struct ReaderDisplaySettings: View {
    @ObservedObject var settings: ReadSettings
    let onOpenRegexRules: () -> Void

    var body: some View {
        Section("屏幕设置") {
            ReaderBrightnessRow()
            Picker("屏幕常亮", selection: settings.liveBinding(\.keepScreenAwake)) {
                Text("跟随系统").tag(false)
                Text("阅读时常亮").tag(true)
            }
            .accessibilityIdentifier("reader.display.keepAwake")
            Toggle("显示系统状态栏", isOn: settings.liveBinding(\.showSystemStatusBar))
                .accessibilityIdentifier("reader.display.statusBar")
        }
        Section {
            Toggle("简体中文", isOn: settings.liveBinding(\.prefersSimplifiedChinese))
                .accessibilityIdentifier("reader.display.simplified")
        } header: {
            Text("文字处理")
        } footer: {
            Text("只转换正文显示，不改原书和书源。")
        }
        Section {
            Toggle("界面跟随外观主题字体", isOn: settings.liveBinding(\.interfaceUsesThemeFont))
                .accessibilityIdentifier("reader.display.interfaceFont")
        } header: {
            Text("阅读界面")
        } footer: {
            Text("影响阅读菜单、目录、设置和搜索，不改变正文字体。")
        }
        ReaderRegexHighlightEntry(onOpen: onOpenRegexRules)
    }
}

private struct ReaderRegexHighlightEntry: View {
    @ObservedObject private var rules = ReaderRegexHighlightPreferences.shared
    let onOpen: () -> Void

    var body: some View {
        Section("正则高亮") {
            Button(action: onOpen) {
                LabeledContent {
                    HStack(spacing: 8) {
                        Text(rules.isEnabled ? "\(rules.enabledCount) 条启用" : "已关闭")
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                    .foregroundStyle(.secondary)
                } label: { Text("高亮规则") }
            }
            .foregroundStyle(.primary)
            .accessibilityIdentifier("reader.display.regex")
        }
    }
}

private struct ReaderBrightnessRow: View {
    @State private var brightness: Double = 0.5

    private var screen: UIScreen? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first(where: { $0.activationState == .foregroundActive })?.screen
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("亮度")
            Slider(value: Binding(get: { brightness }, set: { value in
                brightness = value
                screen?.brightness = CGFloat(value)
            }), in: 0...1)
            .accessibilityLabel("屏幕亮度")
            .accessibilityIdentifier("reader.display.brightness")
        }
        .onAppear { update() }
        .onReceive(NotificationCenter.default.publisher(for: UIScreen.brightnessDidChangeNotification)) { _ in update() }
    }

    private func update() {
        if let screen { brightness = Double(screen.brightness) }
    }
}

/// Lease the idle timer only while the active reader explicitly needs it.
struct ReaderScreenActivity: ViewModifier {
    let keepsAwake: Bool
    @Environment(\.scenePhase) private var phase
    @State private var prior: Bool?

    func body(content: Content) -> some View {
        content.onChange(of: keepsAwake && phase == .active, initial: true) { _, keep in
            if keep {
                guard prior == nil else { return }
                prior = UIApplication.shared.isIdleTimerDisabled
                UIApplication.shared.isIdleTimerDisabled = true
            } else { restore() }
        }
        .onDisappear { restore() }
    }

    private func restore() {
        guard let prior else { return }
        UIApplication.shared.isIdleTimerDisabled = prior
        self.prior = nil
    }
}

private struct ReaderInterfaceFontFlag: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    var readerUsesThemeUIFont: Bool {
        get { self[ReaderInterfaceFontFlag.self] }
        set { self[ReaderInterfaceFontFlag.self] = newValue }
    }
}

extension View {
    func readerInterfaceFont(_ enabled: Bool) -> some View {
        self.modifier(AppTypographyRoot())
            .environment(\.readerUsesThemeUIFont, enabled)
    }
}
