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

/// The live reader and the interaction harness present the same destination.
struct ReaderSettingsSheet<Speech: View>: View {
    @ObservedObject var settings: ReadSettings
    let destination: ReaderSettingsDestination
    let onEditFurniture: (() -> Void)?
    let speech: () -> Speech

    init(settings: ReadSettings, destination: ReaderSettingsDestination, onEditFurniture: (() -> Void)? = nil,
         @ViewBuilder speech: @escaping () -> Speech) {
        self.settings = settings
        self.destination = destination
        self.onEditFurniture = onEditFurniture
        self.speech = speech
    }

    var body: some View {
        switch destination {
        case .highlight:
            ReaderRegexHighlightSheet(settings: settings)
        case .more, .preferences, .display, .speech:
            ReaderPreferencesSheet(settings: settings, initialTab: initialTab, onEditFurniture: onEditFurniture) {
                speech()
            }
        case .spacing, .bubbles, .title, .furniture, .fonts:
            ReaderSettingsSubpage(settings: settings, destination: destination, onEditFurniture: onEditFurniture)
        }
    }

    private var initialTab: ReaderPreferencesTab {
        switch destination {
        case .display: .display
        case .speech: .speech
        default: .theme
        }
    }
}

private struct ReaderSettingsSubpage: View {
    @ObservedObject var settings: ReadSettings
    let destination: ReaderSettingsDestination
    let onEditFurniture: (() -> Void)?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            page.toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                        .accessibilityIdentifier("reader.settings.done")
                }
            }
        }
        .readerInterfaceFont(settings.interfaceUsesThemeFont)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private var page: some View {
        switch destination {
        case .bubbles: BubbleStyleSettingsView(showsOwnDone: false)
        case .title: ChapterTitleStyleEditor(settings: settings, showsOwnDone: false)
        case .fonts: FontManagerView()
        default: ReaderSettingsForm(settings: settings, destination: destination, onEditFurniture: onEditFurniture)
        }
    }
}

private struct ReaderRegexHighlightSheet: View {
    @ObservedObject var settings: ReadSettings

    var body: some View {
        ReaderRegexHighlightSettings(preferences: .shared)
            .readerInterfaceFont(settings.interfaceUsesThemeFont)
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
    }
}

/// Settings are shown inside the profile tab rather than pushed above the tab bar.
struct LibraryReaderSettingsHost<Profile: View, Speech: View>: View {
    @ObservedObject var settings: ReadSettings
    @Environment(\.colorScheme) private var scheme
    @State private var showsSettings = false
    private let profile: (@escaping () -> Void) -> Profile
    private let speech: () -> Speech

    init(settings: ReadSettings,
         @ViewBuilder profile: @escaping (@escaping () -> Void) -> Profile,
         @ViewBuilder speech: @escaping () -> Speech) {
        self.settings = settings
        self.profile = profile
        self.speech = speech
    }

    var body: some View {
        if showsSettings {
            ReaderPreferencesPage(settings: settings, initialTab: .theme, onBack: close, onDone: close) {
                speech()
            }
            .onChange(of: scheme, initial: true) { _, scheme in
                settings.syncSystemAppearance(scheme == .dark ? .night : .day)
            }
        } else {
            profile { showsSettings = true }
        }
    }

    private func close() { showsSettings = false }
}

struct LibraryReaderSettingsLink: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SettingsGlassLabel(title: "阅读设置", symbol: "slider.horizontal.3")
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("library.readerSettings")
    }
}

private struct ReaderPreferencesSheet<Speech: View>: View {
    @ObservedObject var settings: ReadSettings
    let initialTab: ReaderPreferencesTab
    let onEditFurniture: (() -> Void)?
    @ViewBuilder let speech: () -> Speech
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ReaderPreferencesPage(settings: settings, initialTab: initialTab, onEditFurniture: onEditFurniture,
                                  onDone: { dismiss() }) {
                speech()
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.hidden)
    }
}

private struct ReaderPreferencesPage<Speech: View>: View {
    @ObservedObject var settings: ReadSettings
    let onEditFurniture: (() -> Void)?
    let onBack: (() -> Void)?
    let onDone: () -> Void
    let speech: () -> Speech
    @State private var tab: ReaderPreferencesTab
    @State private var route: ReaderSettingsDestination?
    @Environment(\.dynamicTypeSize) private var typeSize
    @ThemePalette private var palette

    init(settings: ReadSettings, initialTab: ReaderPreferencesTab, onEditFurniture: (() -> Void)? = nil,
         onBack: (() -> Void)? = nil, onDone: @escaping () -> Void, @ViewBuilder speech: @escaping () -> Speech) {
        self.settings = settings
        self.onEditFurniture = onEditFurniture
        self.onBack = onBack
        self.onDone = onDone
        self.speech = speech
        _tab = State(initialValue: initialTab)
    }

    var body: some View {
        Group {
            if let onBack {
                // A tab's descendants cannot reliably configure the toolbar of the
                // navigation stack outside TabView. Keep this header inside the tab.
                VStack(spacing: 0) {
                    profileHeader(onBack: onBack)
                    form
                }
                .toolbar(.hidden, for: .navigationBar)
                .sheet(item: $route) { target in
                    ReaderSettingsSubpage(settings: settings, destination: target, onEditFurniture: nil)
                }
            } else {
                form
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .principal) { tabs }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成", action: onDone)
                                .fontWeight(.semibold)
                                .accessibilityIdentifier("reader.settings.done")
                        }
                    }
                    .navigationDestination(item: $route) { target in
                        ReaderSettingsForm(settings: settings, destination: target, onEditFurniture: onEditFurniture)
                    }
            }
        }
        .background { AppThemeCanvas().ignoresSafeArea() }
        .foregroundStyle(palette.primary)
        .tint(palette.accent)
        .readerInterfaceFont(settings.interfaceUsesThemeFont)
    }

    private var form: some View {
        Form {
            switch tab {
            case .theme: ReaderThemeSettings(settings: settings, onOpen: { route = $0 })
            case .display: ReaderDisplaySettings(settings: settings)
            case .speech: speech()
            }
        }
        .id(tab)
        .scrollContentBackground(.hidden)
    }

    private func profileHeader(onBack: @escaping () -> Void) -> some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(spacing: AppLayout.gapS) {
                    HStack { backButton(action: onBack); Spacer(); doneButton }
                    categoryPicker.pickerStyle(.menu)
                }
            } else {
                HStack(spacing: AppLayout.gapS) {
                    backButton(action: onBack)
                    profileTabs.frame(maxWidth: .infinity)
                    doneButton
                }
            }
        }
        .padding(.horizontal, AppLayout.pageInset)
        .padding(.vertical, AppLayout.headerTopInset)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private func backButton(action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "chevron.backward")
                .font(.body.weight(.semibold))
                .frame(width: AppLayout.controlHeight, height: AppLayout.controlHeight)
                .contentShape(Capsule())
                .appGlass(in: Capsule(), tint: palette.surface)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("返回我的")
        .accessibilityIdentifier("reader.settings.back")
    }

    private var doneButton: some View {
        Button(action: onDone) {
            Text("完成").appFont(.body.weight(.semibold))
                .fixedSize()
                .padding(.horizontal, AppLayout.gapL)
                .frame(minHeight: AppLayout.controlHeight)
                .contentShape(Capsule())
                .appGlass(in: Capsule(), tint: palette.surface)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("reader.settings.done")
    }

    private var profileTabs: some View {
        tabs
            .padding(AppLayout.gapXS)
            .frame(minHeight: AppLayout.controlHeight)
            .appGlass(in: Capsule(), tint: palette.surface)
    }

    private var tabs: some View {
        categoryPicker.pickerStyle(.segmented)
            .frame(minWidth: 156, idealWidth: 207, maxWidth: 252)
    }

    private var categoryPicker: some View {
        Picker("阅读设置分类", selection: $tab) {
            ForEach(ReaderPreferencesTab.allCases) { item in Text(item.title).tag(item) }
        }
        .accessibilityIdentifier("reader.settings.tabs")
    }
}

struct ReaderDisplaySettings: View {
    @ObservedObject var settings: ReadSettings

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
        ReaderTypographyControls(settings: settings, scope: .comments)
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
