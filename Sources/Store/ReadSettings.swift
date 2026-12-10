import SwiftUI
import UIKit

/// 阅读外观的两种模式：日间、夜间。各自保存一整套排版与背景。
enum ReaderDayNightMode: Int, CaseIterable, Identifiable {
    case day = 0
    case night = 1

    var id: Int { rawValue }
    var title: String { self == .day ? "日间" : "夜间" }
    var symbol: String { self == .day ? "sun.max.fill" : "moon.fill" }
    /// 该模式可选的背景主题（索引对应 ReadSettings.themes）。
    var quickThemeIndices: [Int] { self == .day ? [5, 1, 0, 6, 7, 11] : [3, 8, 9, 4, 10] }
    // 旧版「护眼」仍保留在显示设置，且不改它在旧安装中的索引。
    var themeIndices: [Int] { self == .day ? [0, 1, 2, 5, 6, 7, 11] : quickThemeIndices }
    var defaultTheme: Int { self == .day ? 0 : 3 }
}

/// 一套可独立保存的阅读排版。日间与夜间各存一份，切换时整体生效。
struct ReaderModeLayout: Codable, Equatable {
    var theme: Int
    var fontSize: Double
    var lineSpacing: Double
    var paragraphSpacing: Double
    var fullJustify: Bool
    var bottomJustify: Bool
    var leftMargin: Double
    var rightMargin: Double
    var topMargin: Double
    var bottomMargin: Double
    // Optional for layouts persisted by older builds.
    var backgroundMode: Int? = nil
    var backgroundHex: String? = nil
    var imageID: String? = nil
    var imageFallbackMode: Int? = nil
    var appliedThemeName: String? = nil
    var textHex: String? = nil
    var indent: Int? = nil
    var tracking: Double? = nil
    var weight: Double? = nil
    var center: Bool? = nil
    var blankLines: Int? = nil
    var underline: Bool? = nil
}

final class ReadSettings: ObservableObject {
    // Android ReadBookConfig defaults: 20sp, lineSpacingExtra=12 (1.2H),
    // paragraphSpacing=2 (0.2H), with two full-width indent cells.
    @AppStorage("fontSize") var fontSize: Double = 20
    @AppStorage("readerLineHeightTenths") var lineSpacing: Double = 12
    @AppStorage("readerParagraphHeightTenths") var paragraphSpacing: Double = 2
    @AppStorage("readerFullJustify") var fullJustify: Bool = true
    @AppStorage("readerBottomJustify") var bottomJustify: Bool = true
    @AppStorage("leftMargin") var leftMargin: Double = 20
    @AppStorage("rightMargin") var rightMargin: Double = 20
    @AppStorage("topMargin") var topMargin: Double = 16
    @AppStorage("bottomMargin") var bottomMargin: Double = 10
    @AppStorage("theme") var theme: Int = 0
    /// 当前阅读模式：0 日间，1 夜间。两套排版各自保存。
    @AppStorage("reader.mode.v1") var mode: Int = 0
    static let modeStorageKey = "reader.mode.v1"
    static let dayLayoutKey = "reader.mode.day.layout.v1"
    static let nightLayoutKey = "reader.mode.night.layout.v1"
    private static let modeMigrationKey = "reader.mode.migrated.v1"
    @AppStorage("pageMode") var pageMode: Int = 0
    @AppStorage("pageTurnStyle") var pageTurnStyle: Int = 0
    @AppStorage("reader.followSystemAppearance.v1") private(set) var followsSystemAppearance = true
    @AppStorage("reader.runningHeader.v1") var showRunningHeader = false
    @AppStorage("reader.runningFooter.v1") var showRunningFooter = true
    @AppStorage("reader.aloud.highlight.v1") var highlightStyle = "automatic"
    @AppStorage("reader.screen.keepAwake") var keepScreenAwake = false
    @AppStorage("reader.screen.showStatusBar") var showSystemStatusBar = false
    @AppStorage("reader.interface.followThemeFont") var interfaceUsesThemeFont = true
    @AppStorage("reader.text.simplified") var prefersSimplifiedChinese = false
    @AppStorage("reader.gestures.fullScreenPageTurn") var fullScreenPageTurn = false
    @AppStorage("reader.gestures.swipeUpExit") var swipeUpToExit = false
    @AppStorage("reader.text.indent") var bodyIndent = 2
    @AppStorage("reader.text.tracking") var bodyTracking: Double = 0
    @AppStorage("reader.text.weight") var bodyWeight: Double = 0
    @AppStorage("reader.text.center") var bodyCenter = false
    @AppStorage("reader.text.blankLines") var paragraphBlankLines = 0
    @AppStorage("reader.text.underline") var bodyUnderline = false
    @AppStorage("reader.text.inkHex") var customTextHex = ""
    @AppStorage("reader.title.visible") var titleVisible = true
    @AppStorage("reader.title.maxLines") var titleMaxLines = 0
    @AppStorage("reader.title.topSpacing") var titleTopSpacing: Double = -1
    @AppStorage("reader.title.bottomSpacing") var titleBottomSpacing: Double = -1
    @AppStorage("reader.furniture.layout") var furnitureLayoutData: Data = Data()
    @AppStorage("reader.furniture.useCustomFont") var furnitureUsesCustomFont = false
    /// 章节标题的 CSS 样式（空串 = 默认外观）。
    @AppStorage("readerChapterTitleCSS") var chapterTitleCSS: String = ""
    /// 章节标题简单设置：字号（0 = 跟随正文）、字重、位置，以及是否叠加高级 CSS。
    @AppStorage("readerChapterTitleSize") var chapterTitleSize: Double = 0
    @AppStorage("readerChapterTitleWeight") var chapterTitleWeight: Int = 600
    @AppStorage("readerChapterTitleAlign") var chapterTitleAlign: String = "center"
    @AppStorage("readerChapterTitleAdvanced") var chapterTitleAdvanced: Bool = false
    /// 正文里「本章说」原生卡片的大小：0 小、1 标准、2 大。默认偏小，避免挡住正文。
    @AppStorage("readerCommentCardSize") var commentCardSize: Int = 0
    /// 书源只给「查看评论」入口、没有评论内容时是否显示。默认显示，避免章评入口凭空消失。
    @AppStorage("readerShowCommentEntries") var showCommentEntries: Bool = true
    /// 阅读背景：0 预设、1 纯色、2 图片。纯色/图片模式下 hex 是底色（图片时兼作遮罩）。
    @AppStorage("readerBackgroundMode") var backgroundMode: Int = 0
    @AppStorage("readerCustomBackgroundHex") var customBackgroundHex: String = "F5EFE0"
    @AppStorage("readerBackgroundImageID") var backgroundImageID: String = ""
    @AppStorage("reader.background.imageFallbackMode.v1") private var imageFallbackMode = 1
    @AppStorage("reader.appliedThemeName.v1") var appliedThemeName = ""
    /// 只迁移一次：图片背景第一次启用时默认卷页，之后尊重用户手动选择。
    @AppStorage("reader.imageCurlDefault.v1") private var imageCurlDefaultApplied: Bool = false

    init() {
        // Old keys store extra spacing in points; new keys store tenths of
        // the actual font height. Migrate each value only once, using the
        // saved font size without changing it or rounding custom spacing.
        // Missing old keys retain the Android defaults (12 / 2).
        let defaults = UserDefaults.standard
        let fontHeight = Double(ReaderTextLayout.androidParagraphSpacingPoints(
            fontSize: CGFloat(fontSize), setting: 10))
        if fontHeight.isFinite, fontHeight > 0 {
            if defaults.object(forKey: "readerLineHeightTenths") == nil,
               let oldPoints = defaults.object(forKey: "lineSpacing") as? NSNumber,
               oldPoints.doubleValue.isFinite {
                lineSpacing = 10 * (1 + max(oldPoints.doubleValue, 0) / fontHeight)
            }
            if defaults.object(forKey: "readerParagraphHeightTenths") == nil,
               let oldPoints = defaults.object(forKey: "paragraphSpacing") as? NSNumber,
               oldPoints.doubleValue.isFinite {
                paragraphSpacing = 10 * max(oldPoints.doubleValue, 0) / fontHeight
            }
        }
        // 旧版淡入淡出值 2 回退到原生滑动，保留字号、主题与阅读进度。
        if PageTurnStyle(rawValue: pageTurnStyle) == nil { pageTurnStyle = PageTurnStyle.slide.rawValue }
        // 图片背景默认卷页（只迁移一次，之后用户改回滑动不会被覆盖）。
        if backgroundMode == 2, !imageCurlDefaultApplied {
            pageTurnStyle = 1
            imageCurlDefaultApplied = true
        }
        // 已有手动阅读外观的安装不自动切换；全新安装跟随系统。
        if defaults.object(forKey: "reader.followSystemAppearance.v1") == nil {
            followsSystemAppearance = defaults.object(forKey: Self.modeMigrationKey) == nil
                && defaults.object(forKey: "theme") == nil
        }
        migrateReadingModeIfNeeded()
    }

    // MARK: 日间 / 夜间

    var dayNightMode: ReaderDayNightMode { ReaderDayNightMode(rawValue: mode) ?? .day }

    /// 切换日间/夜间：先保存当前模式的一整套设置，再恢复目标模式的设置。
    /// 主动通知观察者：@AppStorage 写在 ObservableObject 里不会自动发 objectWillChange。
    func setMode(_ newValue: Int) {
        guard let target = ReaderDayNightMode(rawValue: newValue) else { return }
        guard target.rawValue != mode else { return }
        if followsSystemAppearance {
            objectWillChange.send()
            followsSystemAppearance = false
        }
        objectWillChange.send()
        saveCurrentLayout(for: dayNightMode)
        mode = target.rawValue
        apply(storedLayout(for: target) ?? defaultLayout(for: target), for: target)
    }

    /// 面板里的普通设置立即通知正文渲染；不创建第二套临时配置。
    func liveBinding<Value: Equatable>(_ key: ReferenceWritableKeyPath<ReadSettings, Value>) -> Binding<Value> {
        Binding(get: { self[keyPath: key] }, set: { value in
            guard self[keyPath: key] != value else { return }
            self.objectWillChange.send()
            self[keyPath: key] = value
        })
    }

    func syncSystemAppearance(_ system: ReaderDayNightMode) {
        guard followsSystemAppearance else { return }
        applyMode(system.rawValue)
    }

    func setFollowsSystemAppearance(_ value: Bool, system: ReaderDayNightMode) {
        guard followsSystemAppearance != value else { return }
        objectWillChange.send()
        followsSystemAppearance = value
        if value { applyMode(system.rawValue) }
    }

    private func applyMode(_ newValue: Int) {
        guard let target = ReaderDayNightMode(rawValue: newValue), target.rawValue != mode else { return }
        objectWillChange.send()
        saveCurrentLayout(for: dayNightMode)
        mode = target.rawValue
        apply(storedLayout(for: target) ?? defaultLayout(for: target), for: target)
    }

    private func layout(for target: ReaderDayNightMode) -> ReaderModeLayout {
        target == dayNightMode ? currentLayout() : (storedLayout(for: target) ?? defaultLayout(for: target))
    }

    func selectedTheme(for target: ReaderDayNightMode) -> Int? {
        let stored = layout(for: target)
        return (stored.backgroundMode ?? 0) == 0 && (stored.appliedThemeName ?? "").isEmpty ? stored.theme : nil
    }

    func pairedThemeName(for target: ReaderDayNightMode) -> String {
        let stored = layout(for: target)
        if let name = stored.appliedThemeName, !name.isEmpty { return name }
        if stored.backgroundMode == 2, !(stored.imageID ?? "").isEmpty { return "图片背景" }
        if (stored.backgroundMode ?? 0) != 0 { return "自定义" }
        let index = Self.themes.indices.contains(stored.theme) ? stored.theme : target.defaultTheme
        return Self.themes[index].name
    }

    /// 跟随系统时仍可预设另一套色板，但不强行切换当前系统模式。
    func selectQuickTheme(_ index: Int, for target: ReaderDayNightMode) {
        guard target.themeIndices.contains(index) else { return }
        if !followsSystemAppearance && target != dayNightMode {
            setMode(target.rawValue)
        }
        if target == dayNightMode || !followsSystemAppearance {
            selectTheme(index)
            return
        }
        var layout = storedLayout(for: target) ?? defaultLayout(for: target)
        guard layout.theme != index || (layout.backgroundMode ?? 0) != 0 || !(layout.appliedThemeName ?? "").isEmpty else { return }
        objectWillChange.send()
        layout.theme = index
        layout.backgroundMode = 0
        layout.appliedThemeName = nil
        saveLayout(layout, for: target)
    }

    /// nil 代表上下滚动，不丢掉此前使用的横向翻页方式。
    func setTurnStyle(_ style: PageTurnStyle?) {
        let newMode = style == nil ? 0 : 1
        let newStyle = style?.rawValue ?? pageTurnStyle
        guard pageMode != newMode || pageTurnStyle != newStyle else { return }
        objectWillChange.send()
        pageTurnStyle = newStyle
        pageMode = newMode
    }

    func adjustFont(_ points: Double) {
        liveBinding(\.fontSize).wrappedValue = min(36, max(12, fontSize + points))
    }

    var pageFurniture: ReaderPageFurniture {
        ReaderPageFurniture(showHeader: showRunningHeader, showFooter: showRunningFooter,
                            layout: .read(furnitureLayoutData), customFont: furnitureUsesCustomFont)
    }

    var furnitureSignature: String {
        "\(showRunningHeader)|\(showRunningFooter)|\(furnitureUsesCustomFont)|\(furnitureLayoutData.base64EncodedString())"
    }

    var bodyStyle: ReaderBodyStyle {
        ReaderBodyStyle(indent: min(4, max(0, bodyIndent)), tracking: min(6, max(-3, bodyTracking)),
                        weight: min(1, max(-1, bodyWeight)), center: bodyCenter,
                        underline: bodyUnderline, simplified: prefersSimplifiedChinese)
    }

    var runningHighlightColor: UIColor? {
        (ReaderHighlightPreset(rawValue: highlightStyle) ?? .automatic).color
    }

    /// 首次开启图片时沿用当前纸色作为底色，关闭时恢复图片之前的纸色模式。
    func setBackgroundMode(_ value: Int) {
        guard (0...2).contains(value), backgroundMode != value else { return }
        let previousMode = backgroundMode
        objectWillChange.send()
        if value == 2 {
            if previousMode == 0, let hex = ReaderThemeColor.hex(currentPaper.bg) {
                customBackgroundHex = hex
            }
            imageFallbackMode = previousMode == 0 ? 0 : 1
            if !imageCurlDefaultApplied {
                pageTurnStyle = PageTurnStyle.curl.rawValue
                imageCurlDefaultApplied = true
            }
        }
        backgroundMode = value
    }

    func setBackgroundImage(_ id: String) {
        guard ThemeAssetStore.isValidID(id) else { return }
        liveBinding(\.backgroundImageID).wrappedValue = id
        setBackgroundMode(2)
    }

    func disableBackgroundImage() {
        guard backgroundMode == 2 else { return }
        setBackgroundMode(imageFallbackMode == 0 ? 0 : 1)
    }

    func removeBackgroundImage() {
        disableBackgroundImage()
        liveBinding(\.backgroundImageID).wrappedValue = ""
    }

    func setCustomPaperColor(_ hex: String) {
        guard let value = ReaderThemeLimits.normalizeHex(hex, allowingEmpty: false),
              value != ReaderThemeColor.hex(currentPaper.bg) else { return }
        objectWillChange.send()
        if backgroundMode == 0 { backgroundMode = 1 }
        customBackgroundHex = value
        appliedThemeName = ""
        if backgroundMode == 2 { imageFallbackMode = 1 }
    }

    /// 背景主题只在当前模式允许的色板里选；选预设会退出自定义背景。
    func selectTheme(_ index: Int) {
        guard dayNightMode.themeIndices.contains(index),
              theme != index || backgroundMode != 0 || !appliedThemeName.isEmpty else { return }
        objectWillChange.send()
        backgroundMode = 0
        appliedThemeName = ""
        theme = index
    }

    /// 当前实际使用的纸面：自定义背景优先，否则按当前模式的预设。
    var usesImageBackground: Bool {
        backgroundMode == 2 && !backgroundImageID.isEmpty
    }

    var currentPaper: (bg: Color, fg: Color, name: String) {
        var paper = Self.themes[min(max(theme, 0), Self.themes.count - 1)]
        if backgroundMode != 0 {
            paper = (customBackgroundColor, customForegroundColor, backgroundMode == 2 ? "图片" : "自定义")
        }
        if customTextHex.count == 6, UInt32(customTextHex, radix: 16) != nil {
            paper.fg = AppThemeColor.color(customTextHex)
        }
        return paper
    }

    /// 图片模式页面本体透明，图片原样铺满；纯色/预设仍是实色。
    var pageBackground: Color {
        usesImageBackground ? Color.clear : currentPaper.bg
    }

    var paperSignature: String {
        "mode-\(backgroundMode)-\(customBackgroundHex)-\(backgroundImageID)-theme-\(theme)-ink-\(customTextHex)"
    }

    /// 影响分页结果的排版参数汇总。
    ///
    /// 阅读器原先给每个参数各挂一个 onChange 触发重新分页（14 个），
    /// 加上其它观察点，ReaderView.body 的修饰链长到 Swift 类型推断超时。
    /// 合并成一个签名后，body 里只需要观察这一个字符串。
    var paginationSignature: String {
        [
            "\(fontSize)",
            "\(lineSpacing)",
            "\(paragraphSpacing)",
            "\(fullJustify)",
            "\(bottomJustify)",
            "\(bodyStyle)",
            "\(paragraphBlankLines)",
            "\(leftMargin)",
            "\(rightMargin)",
            "\(topMargin)",
            "\(bottomMargin)",
            chapterTitleSignature,
            "\(commentCardSize)",
            "\(showCommentEntries)",
            furnitureSignature,
            paperSignature
        ].joined(separator: "|")
    }

    var customBackgroundColor: Color { customBackgroundComponents.color }
    var customForegroundColor: Color {
        customBackgroundComponents.luminance < 0.45
            ? Color.white : Color(red: 0.13, green: 0.13, blue: 0.13)
    }

    private var customBackgroundComponents: (color: Color, luminance: Double) {
        let hex = customBackgroundHex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard hex.count == 6, let value = UInt32(hex, radix: 16) else {
            return (Color(red: 0.96, green: 0.94, blue: 0.88), 0.92)
        }
        let red = Double((value >> 16) & 255) / 255
        let green = Double((value >> 8) & 255) / 255
        let blue = Double(value & 255) / 255
        func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return (Color(red: red, green: green, blue: blue), luminance)
    }

    private func currentLayout() -> ReaderModeLayout {
        ReaderModeLayout(theme: theme, fontSize: fontSize, lineSpacing: lineSpacing,
                         paragraphSpacing: paragraphSpacing, fullJustify: fullJustify,
                         bottomJustify: bottomJustify, leftMargin: leftMargin, rightMargin: rightMargin,
                         topMargin: topMargin, bottomMargin: bottomMargin,
                         backgroundMode: backgroundMode, backgroundHex: customBackgroundHex, imageID: backgroundImageID,
                         imageFallbackMode: imageFallbackMode, appliedThemeName: appliedThemeName,
                         textHex: customTextHex, indent: bodyIndent, tracking: bodyTracking, weight: bodyWeight,
                         center: bodyCenter, blankLines: paragraphBlankLines, underline: bodyUnderline)
    }

    private func saveCurrentLayout(for mode: ReaderDayNightMode) { saveLayout(currentLayout(), for: mode) }

    private func saveLayout(_ layout: ReaderModeLayout, for mode: ReaderDayNightMode) {
        guard let data = try? JSONEncoder().encode(layout) else { return }
        UserDefaults.standard.set(data, forKey: mode == .day ? Self.dayLayoutKey : Self.nightLayoutKey)
    }

    private func storedLayout(for mode: ReaderDayNightMode) -> ReaderModeLayout? {
        let key = mode == .day ? Self.dayLayoutKey : Self.nightLayoutKey
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ReaderModeLayout.self, from: data)
    }

    private func defaultLayout(for mode: ReaderDayNightMode) -> ReaderModeLayout {
        var layout = currentLayout()
        layout.theme = mode.defaultTheme
        layout.backgroundMode = 0
        layout.backgroundHex = nil
        layout.imageID = nil
        layout.imageFallbackMode = nil
        layout.appliedThemeName = nil
        layout.textHex = nil
        return layout
    }

    private func apply(_ layout: ReaderModeLayout, for mode: ReaderDayNightMode) {
        let name = layout.appliedThemeName ?? ""
        let allowed = name.isEmpty ? mode.themeIndices.contains(layout.theme) : Self.themes.indices.contains(layout.theme)
        theme = allowed ? layout.theme : mode.defaultTheme
        backgroundMode = layout.backgroundMode ?? 0
        customBackgroundHex = layout.backgroundHex ?? (mode == .day ? "F5EFE0" : "202022")
        backgroundImageID = layout.imageID ?? ""
        imageFallbackMode = layout.imageFallbackMode == 0 ? 0 : 1
        appliedThemeName = name
        customTextHex = layout.textHex ?? ""
        bodyIndent = min(4, max(0, layout.indent ?? 2))
        bodyTracking = min(6, max(-3, layout.tracking ?? 0))
        bodyWeight = min(1, max(-1, layout.weight ?? 0))
        bodyCenter = layout.center ?? false
        paragraphBlankLines = min(3, max(0, layout.blankLines ?? 0))
        bodyUnderline = layout.underline ?? false
        fontSize = min(36, max(12, layout.fontSize))
        lineSpacing = min(20, max(0, layout.lineSpacing))
        paragraphSpacing = min(20, max(0, layout.paragraphSpacing))
        fullJustify = layout.fullJustify
        bottomJustify = layout.bottomJustify
        leftMargin = min(60, max(0, layout.leftMargin))
        rightMargin = min(60, max(0, layout.rightMargin))
        topMargin = min(80, max(0, layout.topMargin))
        bottomMargin = min(80, max(0, layout.bottomMargin))
    }

    /// 老用户第一次升级：按当前主题落到日间或夜间，两套初始设置都保留现有排版。
    private func migrateReadingModeIfNeeded() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: Self.modeMigrationKey) == nil else { return }
        let active: ReaderDayNightMode = ReaderDayNightMode.night.themeIndices.contains(theme) ? .night : .day
        let inactive: ReaderDayNightMode = active == .day ? .night : .day
        var activeLayout = currentLayout()
        activeLayout.theme = active.themeIndices.contains(theme) ? theme : active.defaultTheme
        saveLayout(activeLayout, for: active)
        saveLayout(defaultLayout(for: inactive), for: inactive)
        mode = active.rawValue
        theme = activeLayout.theme
        defaults.set(true, forKey: Self.modeMigrationKey)
    }

    /// Android stores line/paragraph spacing as tenths of the actual font
    /// height. Keep those values in settings, and expose point values only at
    /// the UIKit layout boundary.
    var lineSpacingPoints: Double {
        Double(ReaderTextLayout.androidLineSpacingPoints(fontSize: CGFloat(fontSize),
                                                          setting: CGFloat(lineSpacing), weight: bodyStyle.weight))
    }

    var paragraphSpacingPoints: Double {
        let blanks = Double(min(3, max(0, paragraphBlankLines)))
        let base = Double(ReaderTextLayout.androidParagraphSpacingPoints(fontSize: CGFloat(fontSize),
                                                                         setting: CGFloat(paragraphSpacing),
                                                                         weight: bodyStyle.weight))
        return base + blanks * max(1, Double(ReaderTextLayout.metrics(fontSize: CGFloat(fontSize), weight: bodyStyle.weight).lineHeight) + lineSpacingPoints)
    }

    /// 最终生效的章节标题样式：简单设置打底，开启高级 CSS 时由 CSS 覆盖。
    var chapterTitleStyle: ChapterTitleStyle {
        var style = ChapterTitleStyle.simple(size: chapterTitleSize, weight: chapterTitleWeight,
                                             alignment: chapterTitleAlign)
        if titleTopSpacing >= 0 { style.readerTopSpace = min(titleTopSpacing, 120) }
        if titleBottomSpacing >= 0 { style.readerBottomSpace = min(titleBottomSpacing, 120) }
        style.readerMaxLines = min(8, max(0, titleMaxLines))
        if chapterTitleAdvanced { style.merge(ChapterTitleStyle.parse(chapterTitleCSS)) }
        return style
    }

    /// 标题样式的版本串：阅读器据此重排版（简单设置 + 高级 CSS 都算）。
    var chapterTitleSignature: String {
        "\(chapterTitleSize)|\(chapterTitleWeight)|\(chapterTitleAlign)|\(chapterTitleAdvanced)|\(chapterTitleCSS)|\(titleVisible)|\(titleMaxLines)|\(titleTopSpacing)|\(titleBottomSpacing)"
    }

    /// 有没有改过标题样式（设置页显示「默认 / 自定义」）。
    var chapterTitleIsDefault: Bool {
        if chapterTitleAdvanced, !ChapterTitleStyle.parse(chapterTitleCSS).isEmpty { return false }
        return titleVisible && titleMaxLines == 0 && titleTopSpacing < 0 && titleBottomSpacing < 0
            && chapterTitleSize <= 0 && chapterTitleWeight == 600 && chapterTitleAlign == "center"
    }

    var typographyValues: [Double] {
        [fontSize, lineSpacing, paragraphSpacing, leftMargin, rightMargin, topMargin, bottomMargin,
         fullJustify ? 1 : 0, bottomJustify ? 1 : 0, Double(commentCardSize),
         showCommentEntries ? 1 : 0, Double(bodyIndent), bodyTracking, bodyWeight,
         bodyCenter ? 1 : 0, Double(paragraphBlankLines), bodyUnderline ? 1 : 0,
         prefersSimplifiedChinese ? 1 : 0]
    }

    /// 本章说卡片的字号倍率；跟随正文字号，再乘这个系数。
    var commentCardScaleFactor: CGFloat {
        switch commentCardSize {
        case 1: return 1
        case 2: return 1.15
        default: return 0.85
        }
    }

    static let themes: [(bg: Color, fg: Color, name: String)] = [
        (Color(red: 0.98, green: 0.96, blue: 0.90), Color(red: 0.2, green: 0.2, blue: 0.2), "米黄"),
        (Color.white, Color.black, "白色"),
        (Color(red: 0.80, green: 0.91, blue: 0.81), Color(red: 0.15, green: 0.25, blue: 0.15), "护眼"),
        (Color(red: 0.11, green: 0.11, blue: 0.12), Color(red: 0.65, green: 0.65, blue: 0.65), "夜间"),
        (Color.black, Color(red: 0.74, green: 0.74, blue: 0.78), "纯黑"),
        (Color(red: 0.10, green: 0.10, blue: 0.11), Color(red: 0.88, green: 0.88, blue: 0.88), "玄墨"),
        (Color(red: 0.97, green: 0.96, blue: 0.92), Color(red: 0.22, green: 0.21, blue: 0.17), "象牙"),
        (Color(red: 0.92, green: 0.91, blue: 0.89), Color(red: 0.22, green: 0.15, blue: 0.08), "雾灰"),
        (Color(red: 0.08, green: 0.09, blue: 0.17), Color(red: 0.73, green: 0.79, blue: 0.91), "深蓝"),
        (Color(red: 0.08, green: 0.15, blue: 0.09), Color(red: 0.73, green: 0.85, blue: 0.72), "夜绿"),
        (Color(red: 0.14, green: 0.13, blue: 0.14), Color(red: 0.81, green: 0.79, blue: 0.81), "暗灰"),
        (Color(red: 0.985, green: 0.981, blue: 0.97), Color(red: 0.12, green: 0.12, blue: 0.13), "纸白")
    ]
}

/// nil 保留按纸色计算的原有高亮，clear 则仅关闭绘制、不停止朗读。
enum ReaderHighlightPreset: String, CaseIterable, Identifiable {
    case automatic, blue, green, yellow, off

    var id: String { rawValue }
    var title: String {
        switch self {
        case .automatic: return "自动（根据纸色）"
        case .blue: return "浅蓝"
        case .green: return "浅绿"
        case .yellow: return "金黄"
        case .off: return "关闭高亮"
        }
    }
    var color: UIColor? {
        switch self {
        case .automatic: return nil
        case .blue: return UIColor(red: 0.30, green: 0.62, blue: 1, alpha: 0.34)
        case .green: return UIColor(red: 0.30, green: 0.75, blue: 0.48, alpha: 0.32)
        case .yellow: return UIColor(red: 0.97, green: 0.73, blue: 0.25, alpha: 0.34)
        case .off: return .clear
        }
    }
}
