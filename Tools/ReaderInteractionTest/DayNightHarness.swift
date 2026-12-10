import SwiftUI
import UIKit

/// 阅读设置里的日间/夜间：验证两套排版各自保存、切换整套生效。
/// 启动参数 `--reset-day-night` 把相关 UserDefaults 清回默认，供 UI 测试重复运行。
struct DayNightHarnessView: View {
    @StateObject private var settings: ReadSettings

    init() {
        let defaults = UserDefaults.standard
        if ProcessInfo.processInfo.arguments.contains("--reset-day-night") {
            for key in ["reader.mode.v1", "reader.mode.day.layout.v1", "reader.mode.night.layout.v1",
                        "reader.mode.migrated.v1", "reader.followSystemAppearance.v1", "fontSize", "readerLineHeightTenths",
                        "readerParagraphHeightTenths", "readerFullJustify", "readerBottomJustify",
                        "leftMargin", "rightMargin", "topMargin", "bottomMargin", "theme"] {
                defaults.removeObject(forKey: key)
            }
        }
        _settings = StateObject(wrappedValue: ReadSettings())
    }

    private func bumpFont(_ delta: Double) {
        settings.objectWillChange.send()
        settings.fontSize = min(36, max(12, settings.fontSize + delta))
    }

    private func bumpLeft(_ delta: Double) {
        settings.objectWillChange.send()
        settings.leftMargin = min(60, max(0, settings.leftMargin + delta))
    }

    private var stateText: String {
        "mode=\(settings.mode) theme=\(settings.theme) font=\(Int(settings.fontSize)) left=\(Int(settings.leftMargin))"
    }

    var body: some View {
        NavigationStack {
            Form {
                ReaderAppearanceControls(settings: settings)
                Section("测试排版") {
                    HStack {
                        Text("字号")
                        Spacer()
                        Button("－") { bumpFont(-1) }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("day-night-font-minus")
                        Text("\(Int(settings.fontSize)) pt")
                            .accessibilityIdentifier("day-night-font")
                        Button("＋") { bumpFont(1) }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("day-night-font-plus")
                    }
                    HStack {
                        Text("左边距")
                        Spacer()
                        Button("－") { bumpLeft(-1) }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("day-night-left-minus")
                        Text("\(Int(settings.leftMargin)) pt")
                            .accessibilityIdentifier("day-night-left")
                        Button("＋") { bumpLeft(1) }
                            .buttonStyle(.borderless)
                            .accessibilityIdentifier("day-night-left-plus")
                    }
                }
                Section {
                    Text(stateText)
                        .appFont(.footnote)
                        .accessibilityIdentifier("day-night-state")
                }
            }
            .navigationTitle("阅读设置")
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.light)
    }
}

/// Hosts the production panel and forms without loading a book or any services.
struct ReaderSettingsHarnessView: View {
    private static let arguments = ProcessInfo.processInfo.arguments
    private static let cleanOnly = arguments.contains("--cleanup-reader-settings")
    private static let resetDefaults: Void = {
        guard cleanOnly || arguments.contains("--reset-reader-settings") else { return }
        // These belong to the ReaderHarness app only. Include migration inputs
        // so a previous fixture cannot seed the panel with stale layout values.
        let keys = [
            ReadSettings.modeStorageKey, ReadSettings.dayLayoutKey, ReadSettings.nightLayoutKey,
            "reader.mode.migrated.v1", "reader.followSystemAppearance.v1", "fontSize", "theme",
            "lineSpacing", "paragraphSpacing", "readerLineHeightTenths", "readerParagraphHeightTenths",
            "readerFullJustify", "readerBottomJustify", "leftMargin", "rightMargin", "topMargin", "bottomMargin",
            "readerBackgroundMode", "readerCustomBackgroundHex", "readerBackgroundImageID", "reader.imageCurlDefault.v1",
            "reader.appliedThemeName.v1", "reader.background.imageFallbackMode.v1",
            "pageMode", "pageTurnStyle", "reader.runningHeader.v1", "reader.runningFooter.v1", "reader.aloud.highlight.v1",
            "reader.screen.keepAwake", "reader.screen.showStatusBar", "reader.interface.followThemeFont",
            "reader.gestures.fullScreenPageTurn", "reader.gestures.swipeUpExit",
            "reader.text.simplified", "reader.furniture.layout", "reader.furniture.useCustomFont",
            "reader.text.indent", "reader.text.tracking", "reader.text.weight", "reader.text.center",
            "reader.text.blankLines", "reader.text.underline", "reader.text.inkHex", "reader.regexHighlight.v1"
        ]
        let defaults = UserDefaults.standard
        let fixtureImageKey = "reader-settings-fixture.wallpaperID"
        if let previous = defaults.string(forKey: fixtureImageKey) {
            ThemeAssetStore.shared.remove(previous)
            defaults.removeObject(forKey: fixtureImageKey)
        }
        for key in keys { defaults.removeObject(forKey: key) }
        if !cleanOnly { defaults.set(false, forKey: "reader.followSystemAppearance.v1") }
        if !cleanOnly, arguments.contains("--reader-settings-sample-wallpaper") {
            let size = CGSize(width: 40, height: 40)
            let image = UIGraphicsImageRenderer(size: size).image { context in
                UIColor(red: 0.82, green: 0.89, blue: 0.92, alpha: 1).setFill()
                context.fill(CGRect(origin: .zero, size: size))
            }
            if let data = image.pngData(), let id = try? ThemeAssetStore.shared.importData(data) {
                defaults.set(id, forKey: fixtureImageKey)
                defaults.set(id, forKey: "readerBackgroundImageID")
            }
        }
    }()

    init() { _ = Self.resetDefaults }

    var body: some View {
        if Self.cleanOnly {
            // Don't construct ReadSettings here: its init can recreate migrated defaults.
            Text("测试设置已清理").accessibilityIdentifier("reader-settings-fixture.cleaned")
        } else if Self.arguments.contains("--profile-reader-settings") {
            ProfileHost()
        } else {
            PanelHost(narrow: Self.arguments.contains("--reader-settings-narrow"),
                      startsDark: Self.arguments.contains("--reader-settings-system-dark"))
        }
    }

    private struct ProfileHost: View {
        @StateObject private var settings = ReadSettings()
        @State private var selection = LibraryTab.shelf

        var body: some View {
            NavigationStack {
                LibraryTabContainer(selection: $selection) {
                    Text("书架测试页")
                        .accessibilityLabel("page=\(settings.pageMode) turn=\(settings.pageTurnStyle) status=\(settings.showSystemStatusBar)")
                        .accessibilityIdentifier("reader-settings-fixture.state")
                        .navigationTitle("书架")
                } discover: {
                    Text("发现")
                } explore: {
                    Text("探索")
                } profile: {
                    LibraryReaderSettingsHost(settings: settings) { open in
                        ScrollView {
                            LibraryReaderSettingsLink(action: open)
                                .padding(AppLayout.pageInset)
                        }
                        .navigationTitle("我的")
                        .toolbar(.visible, for: .navigationBar)
                    } speech: {
                        Section("测试朗读") {
                            Text("朗读使用 App 播放控制器")
                                .accessibilityIdentifier("reader-settings-fixture.speech")
                        }
                    }
                } search: {
                    Text("搜索")
                }
            }
            .preferredColorScheme(.light)
        }
    }

    private struct PanelHost: View {
        private struct FormRoute: Identifiable {
            let destination: ReaderSettingsDestination
            var id: String { destination.rawValue }
        }

        let narrow: Bool
        @StateObject private var settings = ReadSettings()
        @State private var systemMode: ReaderDayNightMode
        @State private var form: FormRoute?

        init(narrow: Bool, startsDark: Bool) {
            self.narrow = narrow
            _systemMode = State(initialValue: startsDark ? .night : .day)
        }

        var body: some View {
            VStack(spacing: 8) {
                Button("切换模拟系统外观") { systemMode = systemMode == .day ? .night : .day }
                    .accessibilityIdentifier("reader-settings-fixture.system")
                Text("阅读预览")
                    .font(.system(size: CGFloat(settings.fontSize)))
                    .foregroundStyle(settings.currentPaper.fg)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(settings.pageBackground)
                    .accessibilityLabel(Text(verbatim: stateText))
                    .accessibilityIdentifier("reader-settings-fixture.state")
                GeometryReader { proxy in
                    ReaderSettingsPanel(settings: settings, onOpen: open)
                        .frame(width: narrow ? min(320, proxy.size.width) : proxy.size.width)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            .sheet(item: $form) { route in
                ReaderSettingsSheet(settings: settings, destination: route.destination) {
                    Section("测试朗读") {
                        Text("朗读使用 App 播放控制器")
                            .accessibilityIdentifier("reader-settings-fixture.speech")
                    }
                }
            }
            .environment(\.colorScheme, systemMode == .day ? .light : .dark)
            .onChange(of: systemMode, initial: true) { _, mode in settings.syncSystemAppearance(mode) }
        }

        private func open(_ destination: ReaderSettingsDestination) {
            form = FormRoute(destination: destination)
        }

        private var stateText: String {
            ["mode=\(settings.mode)", "theme=\(settings.theme)", "font=\(settings.fontSize)",
             "follow=\(settings.followsSystemAppearance)", "page=\(settings.pageMode)", "turn=\(settings.pageTurnStyle)",
             "header=\(settings.showRunningHeader)", "footer=\(settings.showRunningFooter)",
             "status=\(settings.showSystemStatusBar)", "simplified=\(settings.prefersSimplifiedChinese)"].joined(separator: " ")
        }
    }
}
