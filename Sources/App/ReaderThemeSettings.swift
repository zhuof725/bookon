import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

/// 阅读设置根视图。
///
/// 只渲染 `Section`：由外层决定是 Form、List 还是别的原因嵌进设置页，
/// 这里不建 Form、不建 NavigationStack，也就不和调用方的导航栈打架。
///
/// ```swift
/// ReaderThemeSettings(settings: settings) { destination in
///     settingsDestination = destination
/// }
/// ```
///
/// 需要跳转的项（章节标题、气泡、更多设置）通过 `onOpen` 交给调用方路由；
/// 页内能就地完成的不跳转，避免为了一个开关再开一层。
struct ReaderThemeSettings: View {
    @ObservedObject var settings: ReadSettings
    let onOpen: (ReaderSettingsDestination) -> Void

    @ThemePalette private var palette
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title3) private var swatchMinimum: CGFloat = 48

    @State private var presets: [ReaderThemePreset] = []
    @State private var photoItem: PhotosPickerItem?
    @State private var savePrompt = false
    @State private var draftName = ""
    @State private var pendingDelete: ReaderThemePreset?
    @State private var pendingApply: ReaderThemePreset?
    @State private var resetScope: ReaderResetScope?
    @State private var exportDocument: ReaderThemeFile?
    @State private var importing = false
    @State private var message: ReaderThemeMessage?

    private var accent: Color { Color.accentColor }
    private var systemMode: ReaderDayNightMode { scheme == .dark ? .night : .day }

    /// 只有 Section：外层（Form）负责分组外观，这里不包 Form / NavigationStack。
    var body: some View {
        turnStyleSection
        turnGestureSection
        themeSection(for: .day, title: "浅色主题")
        themeSection(for: .night, title: "深色主题")
        paperSection
        textColorSection
        fontSection
        decorationSection
        Section("间距设置") { spacingSectionView }
        titleSection
        typographySection
        bubbleSection
        customThemeSection
        modifiers
    }

    /// 提示、导入导出都挂在「恢复默认」这一节上，避免为了挂 alert 再造一个容器视图。
    private var modifiers: some View {
        resetSection
        .tint(accent)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            loadPhoto(item)
        }
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [.json, .plainText, .text],
                      allowsMultipleSelection: false) { result in
            handleImport(result)
        }
        .alert("保存为自定义主题", isPresented: $savePrompt) {
            TextField("主题名称", text: $draftName)
                .accessibilityIdentifier("reader.theme.name")
            Button("取消", role: .cancel) {}
            Button("保存") { saveCurrentTheme() }
        } message: {
            Text("只保存颜色和排版数字，字体、背景图片和气泡样式不会写进主题文件。")
        }
        .alert("应用这个主题？", isPresented: Binding(get: { pendingApply != nil },
                                                 set: { if !$0 { pendingApply = nil } })) {
            Button("取消", role: .cancel) { pendingApply = nil }
            Button("应用") { applyPending() }
        } message: {
            Text("会覆盖当前的背景、正文排版、章节标题与页眉页脚设置。字体不变。")
        }
        .alert("删除这个主题？", isPresented: Binding(get: { pendingDelete != nil },
                                                 set: { if !$0 { pendingDelete = nil } })) {
            Button("取消", role: .cancel) { pendingDelete = nil }
            Button("删除", role: .destructive) { deletePending() }
        } message: {
            Text(pendingDelete?.name ?? "")
        }
        .onAppear { presets = ReadSettings.loadThemes() }
        .readerThemeAlerts(resetScope: $resetScope, message: $message, onReset: readerReset)
        .fileExporter(isPresented: Binding(get: { exportDocument != nil },
                                           set: { if !$0 { exportDocument = nil } }),
                      document: exportDocument,
                      contentType: .json,
                      defaultFilename: exportDocument?.filename ?? "reader-theme") { result in
            if case .failure(let error) = result {
                message = ReaderThemeMessage(title: "导出失败", detail: error.localizedDescription)
            }
            exportDocument = nil
        }
    }

    // MARK: 翻页模式与手势

    private var turnStyleSection: some View {
        Section {
            Group {
                if typeSize.isAccessibilitySize {
                    turnPicker.pickerStyle(.menu)
                } else {
                    turnPicker.pickerStyle(.segmented)
                }
            }
            .accessibilityIdentifier("reader.settings.turn")

            Text(turnStyleHint)
                .appFont(.footnote)
                .foregroundStyle(palette.secondary)
                .accessibilityIdentifier("reader.settings.turn.hint")

            Toggle("全屏翻页", isOn: settings.liveBinding(\.fullScreenPageTurn))
                .accessibilityIdentifier("reader.settings.fullScreen")

            Text(fullScreenTurnHint)
                .appFont(.footnote)
                .foregroundStyle(palette.secondary)
                .accessibilityIdentifier("reader.settings.fullScreen.hint")
        } header: {
            sectionHeading("翻页模式")
        }
    }

    private var turnPicker: some View {
        Picker("翻页模式", selection: turnSelection) {
            ForEach(PageTurnStyle.allCases, id: \.rawValue) { style in
                Text(style.title).tag(style.rawValue)
            }
            Text("上下滚动").tag(Self.verticalTag)
        }
    }

    private var horizontalTurnStyle: PageTurnStyle {
        PageTurnStyle(rawValue: settings.pageTurnStyle) ?? .slide
    }

    /// 横向翻页统一走 PageTurnStyle，上下滚动是 pageMode == 0。
    private var turnSelection: Binding<Int> {
        Binding(get: {
            settings.pageMode == 0 ? Self.verticalTag : horizontalTurnStyle.rawValue
        }, set: { tag in
            settings.setTurnStyle(tag == Self.verticalTag ? nil : PageTurnStyle(rawValue: tag))
        })
    }

    static let verticalTag = 99

    private var turnStyleHint: String {
        guard settings.pageMode != 0 else { return "上下滑动连续阅读，不按页切换。" }
        switch horizontalTurnStyle {
        case .curl: return "模拟真实翻书效果，页面卷曲翻转。"
        case .slide: return "以滑动覆盖效果切换相邻页。"
        case .translation: return "当前页和相邻页一起横向移动。"
        case .instant: return "直接切换页面，不播放动画。"
        }
    }

    private var fullScreenTurnHint: String {
        guard settings.pageMode != 0 else { return "只在横向翻页模式下生效。" }
        return settings.fullScreenPageTurn
            ? "点击左右两侧均翻到下一页，中间仍打开菜单。"
            : "点击左侧上一页、右侧下一页，中间打开菜单。"
    }

    private var turnGestureSection: some View {
        Section {
            Toggle("上滑退出阅读", isOn: settings.liveBinding(\.swipeUpToExit))
                .accessibilityIdentifier("reader.settings.swipeUpToExit")
        } header: {
            sectionHeading("手势")
        } footer: {
            Text("横向翻页时可从正文上滑退出；上下滚动时保留正文滚动手势。")
        }
    }

    private func sectionHeading(_ title: String) -> some View {
        Text(title)
            .appFont(.headline)
            .foregroundStyle(palette.primary)
            .textCase(nil)
    }

    // MARK: 背景与主题

    private var paperSection: some View {
        Section {
            Picker("背景", selection: backgroundModeBinding) {
                Text("预设").tag(0)
                Text("纯色").tag(1)
                Text("图片").tag(2)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("reader.background.mode")

            backgroundPreview

            if settings.backgroundMode != 0 {
                ColorPicker("背景颜色", selection: paperColorBinding, supportsOpacity: false)
                    .accessibilityIdentifier("reader.background.color")
                if settings.backgroundMode == 2 {
                    let photoTitle = settings.backgroundImageID.isEmpty ? "选择背景图片" : "更换背景图片"
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(photoTitle,
                              systemImage: "photo")
                            .foregroundStyle(accent)
                    }
                    .accessibilityIdentifier("reader.background.image")
                    if !settings.backgroundImageID.isEmpty {
                        Button("移除背景图片", role: .destructive) {
                            settings.objectWillChange.send()
                            settings.backgroundImageID = ""
                            settings.backgroundMode = 1
                        }
                        .accessibilityIdentifier("reader.background.image.remove")
                    }
                }
            }

            Toggle(isOn: followsSystemBinding) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("跟随系统深浅色")
                    Text("日间与夜间各存一套背景和排版")
                        .appFont(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityIdentifier("reader.settings.followSystem")
        } header: {
            HStack(spacing: 6) {
                Image(systemName: settings.dayNightMode.symbol)
                Text("背景与主题")
            }
        } footer: {
            Text("图片背景会原样铺满，底色只用来决定文字黑/白。图片不会进入导出的主题文件。")
        }
    }

    private var backgroundModeBinding: Binding<Int> {
        Binding(get: { settings.backgroundMode }, set: { settings.setBackgroundMode($0) })
    }

    private var paperColorBinding: Binding<Color> {
        Binding(get: { settings.customBackgroundColor }, set: { color in
            guard let hex = ReaderThemeColor.hex(color) else { return }
            settings.objectWillChange.send()
            settings.customBackgroundHex = hex
        })
    }

    private var followsSystemBinding: Binding<Bool> {
        Binding(get: { settings.followsSystemAppearance },
                set: { settings.setFollowsSystemAppearance($0, system: systemMode) })
    }

    /// 小块正文预览：改动立刻可见，但不嵌入真正的分页视图。
    private var backgroundPreview: some View {
        let paper = settings.currentPaper
        return VStack(alignment: .leading, spacing: 4) {
            Text("尚书 · 第一章")
                .appFont(.subheadline.weight(.semibold))
                .opacity(settings.titleVisible ? 1 : 0.35)
            Text("　　夜色刚落下来，檐下的灯笼才点起，风把半卷的书页翻了过去。")
                .appFont(.footnote)
                .lineSpacing(CGFloat(settings.lineSpacing))
                .frame(maxWidth: .infinity, alignment: settings.bodyCenter ? .center : .leading)
        }
        .padding(12)
        .foregroundStyle(paper.fg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(paper.bg, in: RoundedRectangle(cornerRadius: AppLayout.radiusControl, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: AppLayout.radiusControl, style: .continuous)
                .strokeBorder(palette.border.opacity(0.5), lineWidth: AppLayout.hairline)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("背景预览，当前为\(paper.name)")
        .accessibilityIdentifier("reader.background.preview")
    }

    private func themeSection(for mode: ReaderDayNightMode, title: String) -> some View {
        let selectedIndex = settings.selectedTheme(for: mode)
        let columns = [GridItem(.adaptive(minimum: swatchMinimum, maximum: swatchMinimum + AppLayout.gapS),
                                spacing: AppLayout.gapL, alignment: .top)]
        return Section {
            LazyVGrid(columns: columns, alignment: .leading, spacing: AppLayout.gapM) {
                ForEach(mode.themeIndices, id: \.self) { index in
                    themeSwatch(index, mode: mode, selected: selectedIndex == index)
                }
            }
            .padding(.vertical, AppLayout.gapM)
        } header: {
            sectionHeading(title)
        }
    }

    private func themeSwatch(_ index: Int, mode: ReaderDayNightMode, selected: Bool) -> some View {
        let paper = ReadSettings.themes[index]
        let shape = RoundedRectangle(cornerRadius: AppLayout.radiusControl, style: .continuous)
        return Button {
            settings.selectQuickTheme(index, for: mode)
        } label: {
            VStack(spacing: AppLayout.gapXS) {
                shape.fill(paper.bg)
                    .aspectRatio(1, contentMode: .fit)
                    .overlay {
                        Text("文").appFont(.title3).foregroundStyle(paper.fg)
                    }
                    .overlay {
                        shape.strokeBorder(selected ? paper.fg : palette.border,
                                           lineWidth: selected ? 2 : AppLayout.hairline)
                    }
                    .accessibilityHidden(true)
                Text(paper.name)
                    .appFont(.caption)
                    .foregroundStyle(selected ? palette.primary : palette.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(mode.title)背景\(paper.name)")
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("reader.theme.\(mode.rawValue).\(index)")
    }

    // MARK: 字色与纸色

    private var textColorSection: some View {
        Section {
            ColorPicker("文字颜色", selection: textColorBinding, supportsOpacity: false)
                .accessibilityIdentifier("reader.text.color")
            if hasCustomTextColor {
                Button("恢复自动配色") {
                    settings.objectWillChange.send()
                    settings.customTextHex = ""
                }
                .accessibilityIdentifier("reader.text.color.reset")
            }
        } header: {
            Text("文字颜色")
        } footer: {
            Text("自动配色按纸色取黑或白，保证对比度。导出的主题只带颜色值。")
        }
    }

    private var hasCustomTextColor: Bool {
        (ReaderThemeLimits.normalizeHex(settings.customTextHex, allowingEmpty: true) ?? "").isEmpty == false
    }

    private var textColorBinding: Binding<Color> {
        Binding(get: {
            if let color = ReaderThemeColor.opaque(settings.customTextHex) { return color }
            return settings.currentPaper.fg
        }, set: { color in
            guard let hex = ReaderThemeColor.hex(color) else { return }
            settings.objectWillChange.send()
            settings.customTextHex = hex
        })
    }

    // MARK: 字体

    private var fontSection: some View {
        Section {
            ReaderLayoutControl(title: "字号", identifier: "theme.font",
                                value: settings.liveBinding(\.fontSize),
                                range: ReaderThemeLimits.fontSize)
            VStack(spacing: 4) {
                HStack {
                    Text("字重")
                    Spacer()
                    Text(weightLabel)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("layout-value-theme.weight")
                }
                HStack(spacing: AppLayout.gapS) {
                    Button { stepWeight(-0.1) } label: {
                        Image(systemName: "minus.circle").frame(width: 44, height: 36)
                    }
                    .buttonStyle(.borderless)
                    .disabled(settings.bodyWeight <= ReaderThemeLimits.weight.lowerBound)
                    .accessibilityLabel("减小字重")
                    Slider(value: settings.liveBinding(\.bodyWeight),
                           in: ReaderThemeLimits.weight, step: 0.1)
                        .accessibilityLabel("正文字重")
                        .accessibilityIdentifier("layout-slider-theme.weight")
                    Button { stepWeight(0.1) } label: {
                        Image(systemName: "plus.circle").frame(width: 44, height: 36)
                    }
                    .buttonStyle(.borderless)
                    .disabled(settings.bodyWeight >= ReaderThemeLimits.weight.upperBound)
                    .accessibilityLabel("增大字重")
                }
            }
            Toggle("正文下划线", isOn: settings.liveBinding(\.bodyUnderline))
                .accessibilityIdentifier("reader.text.underline")
            ReaderSettingsLinkRow(symbol: "textformat", title: "字体管理", identifier: "reader.fontManager") {
                FontManagerView()
            }
        } header: {
            Text("字体")
        } footer: {
            Text("字重从细到粗，0 为常规。字体文件属于个人内容，不会写进导出的主题。")
        }
    }

    private func stepWeight(_ delta: Double) {
        settings.liveBinding(\.bodyWeight).wrappedValue =
            ReaderThemeLimits.clamp(settings.bodyWeight + delta, ReaderThemeLimits.weight, step: 0.1)
    }

    private var weightLabel: String {
        let value = settings.bodyWeight
        if abs(value) < 0.05 { return "常规" }
        return String(format: "%+.1f", value)
    }

    // MARK: 页面装饰与间距（入口）

    private var decorationSection: some View {
        Section {
            Button { onOpen(.furniture) } label: {
                LabeledContent {
                    HStack(spacing: 8) {
                        Text(decorationDetail)
                        Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                    }
                    .foregroundStyle(palette.secondary)
                } label: { Label("页眉页脚", systemImage: "doc.text") }
            }
            .foregroundStyle(palette.primary)
            .accessibilityIdentifier("reader.settings.decorations")
        } header: {
            Text("页面装饰")
        } footer: {
            Text("页眉显示书名；页脚在翻页模式显示章节和页码。")
        }
    }

    private var decorationDetail: String {
        switch (settings.showRunningHeader, settings.showRunningFooter) {
        case (true, true): return "页眉页脚"
        case (true, false): return "仅页眉"
        case (false, true): return "仅页脚"
        case (false, false): return "已关闭"
        }
    }

    // MARK: 章节标题

    private var titleSection: some View {
        Section {
            ReaderSettingsLinkRow(symbol: "textformat.size", title: "章节标题样式", detail: titleStyleDetail,
                                  identifier: "reader.title.style") {
                ChapterTitleStyleEditor(settings: settings)
            }
        } header: {
            Text("章节标题")
        } footer: {
            Text("可控制是否显示、字重、对齐、间距和自定义 CSS。")
        }
    }

    private var titleStyleDetail: String {
        settings.titleVisible ? "已启用" : "已关闭"
    }

    // MARK: 排版

    private var typographySection: some View {
        Section {
            Picker("首行缩进", selection: settings.liveBinding(\.bodyIndent)) {
                ForEach(Array(ReaderThemeLimits.indent), id: \.self) { count in
                    Text(count == 0 ? "无" : "\(count) 字").tag(count)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("reader.typography.indent")

            ReaderLayoutControl(title: "字间距", identifier: "theme.tracking",
                                value: settings.liveBinding(\.bodyTracking),
                                range: ReaderThemeLimits.tracking, step: 0.5)

            Picker("横向对齐", selection: alignmentBinding) {
                Text("左对齐").tag(0)
                Text("两端对齐").tag(1)
                Text("居中").tag(2)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("reader.typography.alignment")
            VStack(alignment: .leading, spacing: 8) {
                Text("段落间空行：\(settings.paragraphBlankLines) 行")
                Picker("段落间空行", selection: settings.liveBinding(\.paragraphBlankLines)) {
                    ForEach(Array(ReaderThemeLimits.blankLines), id: \.self) { count in
                        Text(count == 0 ? "无" : "\(count) 行").tag(count)
                    }
                }.pickerStyle(.segmented)
            }
            .accessibilityIdentifier("reader.typography.blankLines")
            Toggle("垂直两端对齐", isOn: settings.liveBinding(\.bottomJustify))
                .accessibilityIdentifier("layout-bottom-justify")
        } header: {
            Text("正文排版")
        } footer: {
            Text("垂直两端对齐在接近满页时分配剩余行距，不拉伸章末短页。")
        }
    }

    private var alignmentBinding: Binding<Int> {
        Binding(get: { settings.bodyCenter ? 2 : settings.fullJustify ? 1 : 0 }, set: { value in
            settings.objectWillChange.send()
            settings.bodyCenter = value == 2
            settings.fullJustify = value == 1
        })
    }

    // MARK: 间距

    private var spacingSectionView: some View {
        ReaderSettingsLinkRow(symbol: "text.alignleft", title: "间距与边距",
                              detail: "行高 \(String(format: "%.1f", settings.lineSpacing / 10)) 倍",
                              identifier: "reader.settings.spacing") {
            ReaderSettingsForm(settings: settings, destination: .spacing)
        }
    }

    // MARK: 气泡

    private var bubbleSection: some View {
        Section {
            ReaderSettingsLinkRow(symbol: "bubble.left.and.bubble.right", title: "段评气泡",
                                  detail: settings.showCommentEntries ? "" : "入口已关闭",
                                  identifier: "reader.settings.bubbles") {
                BubbleStyleSettingsView()
            }
        } header: {
            Text("段评")
        } footer: {
            Text("选中的气泡样式应用到所有书源；气泡样式不随主题导出。")
        }
    }

    // MARK: 自定义主题

    private var customThemeSection: some View {
        Section {
            Button {
                draftName = suggestedName
                savePrompt = true
            } label: {
                Label("保存为自定义主题", systemImage: "plus.circle")
            }
            .accessibilityIdentifier("reader.theme.save")

            if presets.isEmpty {
                Text("还没有自定义主题。保存后可一键切换，也能导出给别的设备。")
                    .appFont(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(presets) { preset in
                    presetRow(preset)
                }
            }

            Button {
                prepareExport()
            } label: {
                Label("导出当前主题", systemImage: "square.and.arrow.up")
            }
            .accessibilityIdentifier("reader.theme.export")

            Button {
                importing = true
            } label: {
                Label("导入主题文件", systemImage: "square.and.arrow.down")
            }
            .accessibilityIdentifier("reader.theme.import")
        } header: {
            Text("自定义主题")
        } footer: {
            Text("主题文件是 JSON，只含颜色与排版数值：不含字体、背景图片和气泡。导入后先应用最新一份，可随时回退。最多保存 \(ReaderThemePreset.maximumCount) 个。")
        }
    }

    private var suggestedName: String {
        let base = "\(settings.dayNightMode.title)主题"
        guard presets.contains(where: { $0.name == base }) else { return base }
        var index = 2
        while presets.contains(where: { $0.name == "\(base) \(index)" }) { index += 1 }
        return "\(base) \(index)"
    }

    private func presetRow(_ preset: ReaderThemePreset) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return HStack(spacing: AppLayout.gapM) {
            Text("文")
                .appFont(.subheadline)
                .foregroundStyle(preset.theme.paperForeground)
                .frame(width: 34, height: 34)
                .background(preset.theme.paperBackground, in: shape)
                .overlay { shape.strokeBorder(Color.secondary.opacity(0.25), lineWidth: AppLayout.hairline) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.name).lineLimit(1)
                Text("\(Int(preset.theme.fontSize)) pt · \(preset.theme.backgroundMode == 0 ? "预设" : "纯色")")
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: AppLayout.gapS)
            Button("应用") { pendingApply = preset }
                .buttonStyle(.borderless)
                .accessibilityIdentifier("reader.theme.apply.\(preset.id)")
            Button(role: .destructive) { pendingDelete = preset } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("删除\(preset.name)")
            .accessibilityIdentifier("reader.theme.delete.\(preset.id)")
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .contain)
    }

    // MARK: 恢复默认

    private var resetSection: some View {
        Section {
            ForEach(ReaderResetScope.allCases) { scope in
                Button(scope.title, role: .destructive) { resetScope = scope }
                    .accessibilityIdentifier("reader.theme.reset.\(scope.rawValue)")
            }
        } header: {
            Text("恢复默认")
        } footer: {
            Text("只恢复选中的那一组，其它设置、字体和自定义主题都保留。")
        }
    }

    // MARK: 动作

    private func loadPhoto(_ item: PhotosPickerItem) {
        Task { @MainActor in
            defer { photoItem = nil }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    message = ReaderThemeMessage(title: "没有读到图片", detail: "请换一张本地图片再试。")
                    return
                }
                let id = try ThemeAssetStore.shared.importData(data)
                settings.objectWillChange.send()
                settings.backgroundImageID = id
                settings.backgroundMode = 2
            } catch {
                message = ReaderThemeMessage(title: "图片保存失败", detail: error.localizedDescription)
            }
        }
    }

    private func saveCurrentTheme() {
        let name = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else {
            message = ReaderThemeMessage(title: "需要一个名称", detail: "名称留着方便以后回退和导出。")
            return
        }
        var next = presets
        guard let saved = settings.saveCurrentTheme(named: name, into: &next) else {
            message = ReaderThemeMessage(title: "保存失败", detail: "当前设置里有无法保存的值，请检查背景颜色。")
            return
        }
        presets = next
        message = ReaderThemeMessage(title: "已保存", detail: "「\(saved.name)」已加入自定义主题。")
    }

    private func applyPending() {
        guard let preset = pendingApply else { return }
        pendingApply = nil
        settings.apply(preset.theme)
    }

    private func deletePending() {
        guard let preset = pendingDelete else { return }
        pendingDelete = nil
        var next = presets
        ReadSettings.removeTheme(id: preset.id, from: &next)
        presets = next
    }

    private func prepareExport() {
        let name = "\(settings.dayNightMode.title)主题"
        let snapshot = settings.themeSnapshot(named: name)
        do {
            let data = try ReadSettings.encodeThemeDocument(snapshot)
            exportDocument = ReaderThemeFile(data: data, filename: "reader-theme-\(snapshot.name)")
        } catch {
            message = ReaderThemeMessage(title: "导出失败", detail: error.localizedDescription)
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            message = ReaderThemeMessage(title: "导入失败", detail: error.localizedDescription)
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                let data = try handle.read(upToCount: ReaderThemeLimits.importBytes + 1) ?? Data()
                let snapshot = try ReadSettings.decodeThemeDocument(data)
                var next = presets
                try settings.importTheme(snapshot, into: &next)
                presets = next
                message = ReaderThemeMessage(title: "已导入并应用",
                                             detail: "「\(snapshot.name)」已保存到自定义主题。")
            } catch {
                message = ReaderThemeMessage(title: "导入失败", detail: error.localizedDescription)
            }
        }
    }

    private func readerReset(_ scope: ReaderResetScope) {
        settings.objectWillChange.send()
        switch scope {
        case .background:
            settings.backgroundMode = 0
            settings.backgroundImageID = ""
            settings.customBackgroundHex = "F5EFE0"
            settings.theme = settings.dayNightMode.defaultTheme
        case .text:
            settings.customTextHex = ""
            settings.fontSize = 20
            settings.bodyWeight = 0
            settings.bodyUnderline = false
        case .typography:
            settings.bodyIndent = 2
            settings.bodyTracking = 0
            settings.bodyCenter = false
            settings.paragraphBlankLines = 0
            settings.fullJustify = true
            settings.bottomJustify = true
        case .title:
            settings.titleVisible = true
            settings.titleMaxLines = 0
            settings.titleTopSpacing = -1
            settings.titleBottomSpacing = -1
            settings.showRunningHeader = false
            settings.showRunningFooter = true
        }
    }
}

// MARK: - 局部恢复范围

enum ReaderResetScope: String, CaseIterable, Identifiable {
    case background, text, typography, title

    var id: String { rawValue }

    var title: String {
        switch self {
        case .background: return "恢复背景默认"
        case .text: return "恢复字体默认"
        case .typography: return "恢复排版默认"
        case .title: return "恢复标题默认"
        }
    }

    var detail: String {
        switch self {
        case .background: return "回到当前模式的默认预设背景，并移除背景图片。"
        case .text: return "字号回到 20 pt，字重常规，关闭下划线，文字颜色恢复自动。"
        case .typography: return "首行缩进 2 字、字间距 0、不居中、无空行，两端与底部对齐。"
        case .title: return "显示章节标题并完整展示，间距跟随正文，恢复默认页眉页脚。"
        }
    }
}

// MARK: - 提示

struct ReaderThemeMessage: Identifiable {
    let id = UUID()
    let title: String
    let detail: String
}

// MARK: - 导出文件

/// fileExporter 需要的文档包装。主题文件很小，直接放在内存里。
struct ReaderThemeFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data
    var filename: String

    init(data: Data, filename: String) {
        self.data = data
        self.filename = filename
    }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
        filename = "reader-theme"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - 两个全局提示框

/// 恢复确认和结果提示各自挂一个 alert；放在同一个修饰器里，
/// 避免主视图再叠两层闭包（Swift 类型检查会明显变慢）。
private struct ReaderThemeAlertModifier: ViewModifier {
    @Binding var resetScope: ReaderResetScope?
    @Binding var message: ReaderThemeMessage?
    let onReset: (ReaderResetScope) -> Void

    func body(content: Content) -> some View {
        content
            .alert(item: $resetScope) { scope in
                Alert(title: Text("恢复\(scope.title)默认？"),
                      message: Text(scope.detail),
                      primaryButton: .destructive(Text("恢复")) { onReset(scope) },
                      secondaryButton: .cancel(Text("取消")))
            }
            .alert(item: $message) { item in
                Alert(title: Text(item.title), message: Text(item.detail),
                      dismissButton: .default(Text("好")))
            }
    }
}

extension View {
    func readerThemeAlerts(resetScope: Binding<ReaderResetScope?>,
                           message: Binding<ReaderThemeMessage?>,
                           onReset: @escaping (ReaderResetScope) -> Void) -> some View {
        modifier(ReaderThemeAlertModifier(resetScope: resetScope, message: message, onReset: onReset))
    }
}
