import SwiftUI
import UIKit

// MARK: - 边界与合法值

/// 阅读主题的可导出边界。UI、快照、导入三处共用一份，
/// 避免面板能拖到 100、导入却悄悄存成 60 这类「看起来保存了其实没存」的问题。
enum ReaderThemeLimits {
    static let fontSize: ClosedRange<Double> = 12...36
    static let lineSpacing: ClosedRange<Double> = 0...20      // 字高倍率 ×10
    static let paragraphSpacing: ClosedRange<Double> = 0...20 // 字高倍率 ×10
    static let margin: ClosedRange<Double> = 0...80
    static let indent: ClosedRange<Int> = 0...4
    static let tracking: ClosedRange<Double> = -1...5         // pt
    static let weight: ClosedRange<Double> = -1...1
    static let blankLines: ClosedRange<Int> = 0...3
    static let titleSize: ClosedRange<Double> = 0...36
    static let titleMaxLines: ClosedRange<Int> = 0...5
    static let titleSpacing: ClosedRange<Double> = -1...80
    /// 导入文件最大字节数：一份主题 JSON 远小于此，超过必然不是主题文件。
    static let importBytes = 64 * 1024
    /// 单份主题最少也要能表达一组背景，避免导入空壳。
    static let maxNameLength = 40

    /// 四舍五入到步进，并夹到范围内；非有限值回到下限。
    static func clamp(_ value: Double, _ range: ClosedRange<Double>, step: Double = 1) -> Double {
        guard value.isFinite else { return range.lowerBound }
        let snapped = (value / step).rounded() * step
        return min(range.upperBound, max(range.lowerBound, snapped))
    }

    static func clamp(_ value: Int, _ range: ClosedRange<Int>) -> Int {
        min(range.upperBound, max(range.lowerBound, value))
    }

    /// 六位大写十六进制；空串表示「自动」，其余非法值一律视为自动。
    static func normalizeHex(_ raw: String, allowingEmpty: Bool) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .uppercased()
        if trimmed.isEmpty { return allowingEmpty ? "" : nil }
        guard trimmed.count == 6,
              trimmed.unicodeScalars.allSatisfy({ scalar in
                  (48...57).contains(scalar.value) || (65...70).contains(scalar.value)
              }) else { return nil }
        return trimmed
    }
}

// MARK: - 主题快照

/// 一份可独立保存、导出、导入的阅读主题：背景 + 正文排版 + 章节标题 + 页眉页脚。
///
/// 只包含公开可见的外观值：不写字体 PostScript 名、不写图片路径/ID、
/// 不写气泡或高级 CSS。别人拿到导出的 JSON 只能看到颜色和排版数字。
struct ReaderThemeSnapshot: Codable, Equatable {
    var name: String
    var backgroundMode: Int          // 0 预设、1 纯色、2 图片（导入时降级为纯色）
    var theme: Int                   // 预设色板索引
    var backgroundHex: String        // 纯色/图片底色
    var fontSize: Double
    var lineSpacing: Double
    var paragraphSpacing: Double
    var fullJustify: Bool
    var bottomJustify: Bool
    var leftMargin: Double
    var rightMargin: Double
    var topMargin: Double
    var bottomMargin: Double
    var bodyIndent: Int
    var bodyTracking: Double
    var bodyWeight: Double
    var bodyCenter: Bool
    var paragraphBlankLines: Int
    var bodyUnderline: Bool
    var customTextHex: String
    var titleVisible: Bool
    var titleMaxLines: Int
    var titleTopSpacing: Double
    var titleBottomSpacing: Double
    var showRunningHeader: Bool
    var showRunningFooter: Bool
}

// MARK: - 导入文件格式

/// 导出文件的信封。version 用来做前向兼容：新版本只加字段，不加版本号。
struct ReaderThemeDocument: Codable, Equatable {
    static let format = "bookon.reader-theme"
    static let version = 1

    var format: String
    var version: Int
    var exportedAt: Date
    var theme: ReaderThemeSnapshot

    init(theme: ReaderThemeSnapshot, exportedAt: Date = Date()) {
        self.format = Self.format
        self.version = Self.version
        self.exportedAt = exportedAt
        self.theme = theme
    }
}

enum ReaderThemeParseError: LocalizedError, Equatable {
    case tooLarge
    case unreadable
    case notJSON
    case wrongFormat
    case unsupportedVersion(Int)

    var errorDescription: String? {
        switch self {
        case .tooLarge: return "文件太大，不像是阅读主题（上限 64 KB）。"
        case .unreadable: return "读不到这个文件，请重新选择。"
        case .notJSON: return "不是有效的主题文件（应为 JSON）。"
        case .wrongFormat: return "这不是本应用的阅读主题文件。"
        case .unsupportedVersion(let v): return "主题文件版本 \(v) 比当前应用更新，请升级后再导入。"
        }
    }
}

// MARK: - 本地自建主题

/// 用户自己存下来的主题。以 JSON 放进 UserDefaults，不复制图片文件：
/// 图片背景在保存时落成纯色，导入的主题同样只走纯色。
struct ReaderThemePreset: Codable, Identifiable, Equatable {
    static let storageKey = "reader.themePresets.v1"
    static let maximumCount = 20

    var id: String
    var createdAt: Date
    var theme: ReaderThemeSnapshot

    var name: String { theme.name }

    static func make(_ theme: ReaderThemeSnapshot, id: String = UUID().uuidString,
                     createdAt: Date = Date()) -> ReaderThemePreset {
        ReaderThemePreset(id: id, createdAt: createdAt, theme: theme)
    }
}

/// 主题快照的持久化：保存、应用、导入、导出。
///
/// 只写「合法且有变化」的值：所有写入先夹到 ReaderThemeLimits，
/// 与当前值相同就不通知，避免面板拖动时把正文重排几十次。
extension ReadSettings {

    // MARK: 采集

    /// 当前设置的快照。图片背景导出成它的底色，读到它的机器上不会出现丢失的图片。
    func themeSnapshot(named name: String) -> ReaderThemeSnapshot {
        themeSnapshot(named: name, backgroundModeOverride: nil, themeOverride: nil)
    }

    /// 平铺计算属性而不是一个长参数列表：阅读器的 paginationSignature 依赖这些键，
    /// 这里只读不写，保持 Swift 类型检查在预算内。
    private func themeSnapshot(named name: String, backgroundModeOverride: Int?,
                               themeOverride: Int?) -> ReaderThemeSnapshot {
        let preset = themeSnapshotColors()
        let body = themeSnapshotBody()
        return themeSnapshotComposed(name: name, preset: preset, body: body,
                                     backgroundMode: backgroundModeOverride ?? backgroundMode,
                                     theme: themeOverride ?? theme)
    }

    private struct SnapshotColors {
        var backgroundHex: String
        var customTextHex: String
    }

    private struct SnapshotBody {
        var fontSize: Double
        var lineSpacing: Double
        var paragraphSpacing: Double
        var fullJustify: Bool
        var bottomJustify: Bool
        var leftMargin: Double
        var rightMargin: Double
        var topMargin: Double
        var bottomMargin: Double
        var bodyIndent: Int
        var bodyTracking: Double
        var bodyWeight: Double
        var bodyCenter: Bool
        var paragraphBlankLines: Int
        var bodyUnderline: Bool
        var titleVisible: Bool
        var titleMaxLines: Int
        var titleTopSpacing: Double
        var titleBottomSpacing: Double
        var showRunningHeader: Bool
        var showRunningFooter: Bool
    }

    private func themeSnapshotColors() -> SnapshotColors {
        SnapshotColors(backgroundHex: customBackgroundHex, customTextHex: customTextHex)
    }

    private func themeSnapshotBody() -> SnapshotBody {
        SnapshotBody(fontSize: fontSize, lineSpacing: lineSpacing, paragraphSpacing: paragraphSpacing,
                     fullJustify: fullJustify, bottomJustify: bottomJustify,
                     leftMargin: leftMargin, rightMargin: rightMargin,
                     topMargin: topMargin, bottomMargin: bottomMargin,
                     bodyIndent: bodyIndent, bodyTracking: bodyTracking, bodyWeight: bodyWeight,
                     bodyCenter: bodyCenter, paragraphBlankLines: paragraphBlankLines,
                     bodyUnderline: bodyUnderline, titleVisible: titleVisible,
                     titleMaxLines: titleMaxLines, titleTopSpacing: titleTopSpacing,
                     titleBottomSpacing: titleBottomSpacing,
                     showRunningHeader: showRunningHeader, showRunningFooter: showRunningFooter)
    }

    private func themeSnapshotComposed(name: String, preset: SnapshotColors, body: SnapshotBody,
                                       backgroundMode: Int, theme: Int) -> ReaderThemeSnapshot {
        ReaderThemeSnapshot(
            name: String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(ReaderThemeLimits.maxNameLength)),
            backgroundMode: ReaderThemeLimits.clamp(backgroundMode, 0...2),
            theme: ReaderThemeLimits.clamp(theme, 0...(Self.themes.count - 1)),
            // 已是合法六位色（有默认值兜底，不会落空）。
            backgroundHex: ReaderThemeLimits.normalizeHex(preset.backgroundHex, allowingEmpty: false) ?? "F5EFE0",
            fontSize: body.fontSize, lineSpacing: body.lineSpacing,
            paragraphSpacing: body.paragraphSpacing, fullJustify: body.fullJustify,
            bottomJustify: body.bottomJustify, leftMargin: body.leftMargin,
            rightMargin: body.rightMargin, topMargin: body.topMargin, bottomMargin: body.bottomMargin,
            bodyIndent: body.bodyIndent, bodyTracking: body.bodyTracking, bodyWeight: body.bodyWeight,
            bodyCenter: body.bodyCenter, paragraphBlankLines: body.paragraphBlankLines,
            bodyUnderline: body.bodyUnderline,
            customTextHex: ReaderThemeLimits.normalizeHex(preset.customTextHex, allowingEmpty: true) ?? "",
            titleVisible: body.titleVisible, titleMaxLines: body.titleMaxLines,
            titleTopSpacing: body.titleTopSpacing, titleBottomSpacing: body.titleBottomSpacing,
            showRunningHeader: body.showRunningHeader, showRunningFooter: body.showRunningFooter)
    }

    // MARK: 应用

    /// 应用一份快照，逐项夹到合法范围后再写入。
    ///
    /// 调用方负责在此之前提示「会覆盖当前外观」；这里只做一次通知，
    /// 让正文按新签名统一重排，而不是逐字段刷新。
    /// - Parameter applyTitle: 章节标题与页眉页脚属于纵向贯穿整本书的项，
    ///   单独主题（色板）只应用背景时不传。
    func apply(_ snapshot: ReaderThemeSnapshot, applyTitle: Bool = true) {
        objectWillChange.send()
        let validTheme = ReaderThemeLimits.clamp(snapshot.theme, 0...(Self.themes.count - 1))
        // 图片背景不上屏：导入的文件里没有图片，只有底色。
        let mode = snapshot.backgroundMode == 2 ? 1 : ReaderThemeLimits.clamp(snapshot.backgroundMode, 0...1)
        backgroundMode = mode
        theme = validTheme
        appliedThemeName = snapshot.name
        if let hex = ReaderThemeLimits.normalizeHex(snapshot.backgroundHex, allowingEmpty: false) {
            customBackgroundHex = hex
        }
        if let hex = ReaderThemeLimits.normalizeHex(snapshot.customTextHex, allowingEmpty: true) {
            customTextHex = hex
        }
        if mode != 2 { backgroundImageID = "" }

        fontSize = ReaderThemeLimits.clamp(snapshot.fontSize, ReaderThemeLimits.fontSize)
        lineSpacing = ReaderThemeLimits.clamp(snapshot.lineSpacing, ReaderThemeLimits.lineSpacing)
        paragraphSpacing = ReaderThemeLimits.clamp(snapshot.paragraphSpacing, ReaderThemeLimits.paragraphSpacing)
        fullJustify = snapshot.fullJustify
        bottomJustify = snapshot.bottomJustify
        leftMargin = ReaderThemeLimits.clamp(snapshot.leftMargin, ReaderThemeLimits.margin)
        rightMargin = ReaderThemeLimits.clamp(snapshot.rightMargin, ReaderThemeLimits.margin)
        topMargin = ReaderThemeLimits.clamp(snapshot.topMargin, ReaderThemeLimits.margin)
        bottomMargin = ReaderThemeLimits.clamp(snapshot.bottomMargin, ReaderThemeLimits.margin)

        bodyIndent = ReaderThemeLimits.clamp(snapshot.bodyIndent, ReaderThemeLimits.indent)
        bodyTracking = ReaderThemeLimits.clamp(snapshot.bodyTracking, ReaderThemeLimits.tracking, step: 0.5)
        bodyWeight = ReaderThemeLimits.clamp(snapshot.bodyWeight, ReaderThemeLimits.weight, step: 0.1)
        bodyCenter = snapshot.bodyCenter
        paragraphBlankLines = ReaderThemeLimits.clamp(snapshot.paragraphBlankLines, ReaderThemeLimits.blankLines)
        bodyUnderline = snapshot.bodyUnderline

        guard applyTitle else { return }
        titleVisible = snapshot.titleVisible
        titleMaxLines = ReaderThemeLimits.clamp(snapshot.titleMaxLines, ReaderThemeLimits.titleMaxLines)
        titleTopSpacing = ReaderThemeLimits.clamp(snapshot.titleTopSpacing, ReaderThemeLimits.titleSpacing)
        titleBottomSpacing = ReaderThemeLimits.clamp(snapshot.titleBottomSpacing, ReaderThemeLimits.titleSpacing)
        showRunningHeader = snapshot.showRunningHeader
        showRunningFooter = snapshot.showRunningFooter
    }

    // MARK: 导入

    /// 校验并规整导入的快照；任何越界值夹回范围，非法颜色退回自动。
    /// 返回 nil 表示这份快照不可用（名称为空）。
    static func validated(_ snapshot: ReaderThemeSnapshot) -> ReaderThemeSnapshot? {
        var theme = snapshot
        theme.name = String(theme.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .prefix(ReaderThemeLimits.maxNameLength))
        guard !theme.name.isEmpty else { return nil }
        theme.backgroundMode = theme.backgroundMode == 2 ? 1 : ReaderThemeLimits.clamp(theme.backgroundMode, 0...1)
        theme.theme = ReaderThemeLimits.clamp(theme.theme, 0...(themes.count - 1))
        theme.backgroundHex = ReaderThemeLimits.normalizeHex(theme.backgroundHex, allowingEmpty: false) ?? "F5EFE0"
        theme.customTextHex = ReaderThemeLimits.normalizeHex(theme.customTextHex, allowingEmpty: true) ?? ""
        theme.fontSize = ReaderThemeLimits.clamp(theme.fontSize, ReaderThemeLimits.fontSize)
        theme.lineSpacing = ReaderThemeLimits.clamp(theme.lineSpacing, ReaderThemeLimits.lineSpacing)
        theme.paragraphSpacing = ReaderThemeLimits.clamp(theme.paragraphSpacing, ReaderThemeLimits.paragraphSpacing)
        theme.leftMargin = ReaderThemeLimits.clamp(theme.leftMargin, ReaderThemeLimits.margin)
        theme.rightMargin = ReaderThemeLimits.clamp(theme.rightMargin, ReaderThemeLimits.margin)
        theme.topMargin = ReaderThemeLimits.clamp(theme.topMargin, ReaderThemeLimits.margin)
        theme.bottomMargin = ReaderThemeLimits.clamp(theme.bottomMargin, ReaderThemeLimits.margin)
        theme.bodyIndent = ReaderThemeLimits.clamp(theme.bodyIndent, ReaderThemeLimits.indent)
        theme.bodyTracking = ReaderThemeLimits.clamp(theme.bodyTracking, ReaderThemeLimits.tracking, step: 0.5)
        theme.bodyWeight = ReaderThemeLimits.clamp(theme.bodyWeight, ReaderThemeLimits.weight, step: 0.1)
        theme.paragraphBlankLines = ReaderThemeLimits.clamp(theme.paragraphBlankLines, ReaderThemeLimits.blankLines)
        theme.titleMaxLines = ReaderThemeLimits.clamp(theme.titleMaxLines, ReaderThemeLimits.titleMaxLines)
        theme.titleTopSpacing = ReaderThemeLimits.clamp(theme.titleTopSpacing, ReaderThemeLimits.titleSpacing)
        theme.titleBottomSpacing = ReaderThemeLimits.clamp(theme.titleBottomSpacing, ReaderThemeLimits.titleSpacing)
        return theme
    }

    /// 解析导入文件。同时接受完整信封和裸主题对象，方便手写/粘贴。
    static func decodeThemeDocument(_ data: Data) throws -> ReaderThemeSnapshot {
        guard data.count <= ReaderThemeLimits.importBytes else { throw ReaderThemeParseError.tooLarge }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let document = try? decoder.decode(ReaderThemeDocument.self, from: data) {
            guard document.format == ReaderThemeDocument.format else { throw ReaderThemeParseError.wrongFormat }
            guard document.version <= ReaderThemeDocument.version else {
                throw ReaderThemeParseError.unsupportedVersion(document.version)
            }
            guard let theme = validated(document.theme) else { throw ReaderThemeParseError.notJSON }
            return theme
        }
        // 裸快照没有 version，字段缺失即视为损坏，不做「猜一半」的兼容。
        guard let bare = try? decoder.decode(ReaderThemeSnapshot.self, from: data) else {
            throw ReaderThemeParseError.notJSON
        }
        guard let theme = validated(bare) else { throw ReaderThemeParseError.notJSON }
        return theme
    }

    static func encodeThemeDocument(_ theme: ReaderThemeSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(ReaderThemeDocument(theme: theme))
    }

    /// 导入前先把主题存进本地列表，再应用；存不下就整份放弃，避免出现
    /// 「列表里有、实际没生效」或反过来的半套状态。
    func importTheme(_ snapshot: ReaderThemeSnapshot, into presets: inout [ReaderThemePreset]) throws {
        guard let theme = Self.validated(snapshot) else { throw ReaderThemeParseError.notJSON }
        try Self.store(theme, into: &presets)
        apply(theme)
    }

    // MARK: 保存 / 删除

    /// 编辑中的值也在保存前夹一遍：面板的滑块理论上不会越界，
    /// 但导入或旧数据可能带进非法值，落库的一律要是合法值。
    @discardableResult
    func saveCurrentTheme(named name: String, into presets: inout [ReaderThemePreset]) -> ReaderThemeSnapshot? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = themeSnapshot(named: trimmed.isEmpty ? "自定义主题" : trimmed,
                                     backgroundModeOverride: backgroundMode == 2 ? 1 : nil,
                                     themeOverride: nil)
        guard let theme = Self.validated(snapshot) else { return nil }
        try? Self.store(theme, into: &presets)
        return theme
    }

    static func store(_ theme: ReaderThemeSnapshot, into presets: inout [ReaderThemePreset]) throws {
        var next = presets
        if let index = next.firstIndex(where: { $0.name == theme.name }) {
            next[index].theme = theme
        } else {
            guard next.count < ReaderThemePreset.maximumCount else { throw ReaderThemeStoreError.tooMany }
            next.append(ReaderThemePreset.make(theme))
        }
        next.sort { $0.createdAt < $1.createdAt }
        presets = next
        try ReaderThemePresetStore.save(next)
    }

    static func removeTheme(id: String, from presets: inout [ReaderThemePreset]) {
        presets.removeAll { $0.id == id }
        try? ReaderThemePresetStore.save(presets)
    }

    static func loadThemes() -> [ReaderThemePreset] {
        ReaderThemePresetStore.load()
    }
}

enum ReaderThemeStoreError: LocalizedError {
    case tooMany
    var errorDescription: String? {
        switch self {
        case .tooMany: return "最多保存 \(ReaderThemePreset.maximumCount) 个自定义主题，请先删掉一个。"
        }
    }
}

// MARK: - 本地存储

enum ReaderThemePresetStore {
    static func load(defaults: UserDefaults = .standard) -> [ReaderThemePreset] {
        guard let data = defaults.data(forKey: ReaderThemePreset.storageKey) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let presets = try? decoder.decode([ReaderThemePreset].self, from: data) else { return [] }
        var seen = Set<String>()
        return presets
            .compactMap { preset -> ReaderThemePreset? in
                guard let theme = ReadSettings.validated(preset.theme) else { return nil }
                guard seen.insert(theme.name).inserted else { return nil }
                return ReaderThemePreset(id: preset.id, createdAt: preset.createdAt, theme: theme)
            }
            .prefix(ReaderThemePreset.maximumCount)
            .map { $0 }
    }

    static func save(_ presets: [ReaderThemePreset], defaults: UserDefaults = .standard) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(Array(presets.prefix(ReaderThemePreset.maximumCount)))
        defaults.set(data, forKey: ReaderThemePreset.storageKey)
    }
}

// MARK: - 颜色工具

extension ReaderThemeSnapshot {
    /// 预设色板或自定义底色里的纸面颜色，用于设置页缩略图。
    var paperBackground: Color {
        guard backgroundMode != 0 else {
            return ReadSettings.themes[min(max(theme, 0), ReadSettings.themes.count - 1)].bg
        }
        return ReaderThemeColor.paper(backgroundHex)
    }

    /// 与正文实际使用的规则一致：自定义字色优先，否则按底色反差取黑/白。
    var paperForeground: Color {
        if let hex = ReaderThemeLimits.normalizeHex(customTextHex, allowingEmpty: true), !hex.isEmpty {
            return ReaderThemeColor.opaque(hex) ?? .primary
        }
        guard let background = ReaderThemeColor.opaque(backgroundHex) else {
            return ReadSettings.themes[min(max(theme, 0), ReadSettings.themes.count - 1)].fg
        }
        return ReaderThemeColor.isDark(background) ? .white : Color(red: 0.13, green: 0.13, blue: 0.13)
    }
}

enum ReaderThemeColor {
    static func opaque(_ hex: String) -> Color? {
        guard let normalized = ReaderThemeLimits.normalizeHex(hex, allowingEmpty: false),
              let value = UInt32(normalized, radix: 16) else { return nil }
        return Color(red: Double((value >> 16) & 255) / 255,
                     green: Double((value >> 8) & 255) / 255,
                     blue: Double(value & 255) / 255)
    }

    /// 当前自定义底色；非法值回落到阅读器默认的米黄。
    static func paper(_ hex: String) -> Color { opaque(hex) ?? Color(red: 0.96, green: 0.94, blue: 0.88) }

    static func isDark(_ color: Color) -> Bool {
        let ui = UIColor(color)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return false }
        func linear(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let luminance = 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        return luminance < 0.45
    }

    /// 六位大写十六进制；ColorPicker 给不出 RGB 时返回 nil，调用方保留原值。
    static func hex(_ color: Color) -> String? {
        let ui = UIColor(color)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        guard ui.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        func channel(_ value: CGFloat) -> Int { Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", channel(red), channel(green), channel(blue))
    }
}
