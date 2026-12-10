import Foundation
#if canImport(Combine)
import Combine
#endif

/// Opaque sRGB, independent of UIKit and the current reader theme.
struct ReaderRegexHighlightColor: Codable, Equatable, Sendable {
    private var r: UInt8
    private var g: UInt8
    private var b: UInt8

    var red: Double { Double(r) / 255 }
    var green: Double { Double(g) / 255 }
    var blue: Double { Double(b) / 255 }

    init(hex: UInt32) {
        r = UInt8(truncatingIfNeeded: hex >> 16)
        g = UInt8(truncatingIfNeeded: hex >> 8)
        b = UInt8(truncatingIfNeeded: hex)
    }

    init(red: Double, green: Double, blue: Double) {
        func byte(_ value: Double) -> UInt8 {
            value.isFinite ? UInt8((min(max(value, 0), 1) * 255).rounded()) : 0
        }
        r = byte(red)
        g = byte(green)
        b = byte(blue)
    }
}

struct ReaderRegexHighlightRule: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let isBuiltin: Bool
    var name: String
    var pattern: String
    var isEnabled: Bool
    var color: ReaderRegexHighlightColor

    init(name: String = "", pattern: String = "", isEnabled: Bool = true,
         color: ReaderRegexHighlightColor = .init(hex: 0x328DCE)) {
        self.init(id: UUID().uuidString, isBuiltin: false, name: name,
                  pattern: pattern, isEnabled: isEnabled, color: color)
    }

    private init(id: String, isBuiltin: Bool, name: String, pattern: String,
                 isEnabled: Bool, color: ReaderRegexHighlightColor) {
        self.id = id
        self.isBuiltin = isBuiltin
        self.name = name
        self.pattern = pattern
        self.isEnabled = isEnabled
        self.color = color
    }

    func customCopy() -> Self {
        Self(name: "\(name) 的副本", pattern: pattern, isEnabled: isEnabled, color: color)
    }

    // ICU \v excludes LF, CR, VT, FF, NEL, LS and PS. Excluding both delimiters
    // from the body also lets a new opener be matched after an unmatched opener.
    static let builtins: [Self] = [
        builtin("doubleCurly", "“对话”", #"“[^“”\v]*”"#, 0x858585),
        builtin("singleCurly", "‘对话’", #"‘[^‘’\v]*’"#, 0x328DCE),
        builtin("corner", "「对话」", #"「[^「」\v]*」"#, 0x46A865),
        builtin("doubleCorner", "『对话』", #"『[^『』\v]*』"#, 0xA960C3),
        builtin("lenticular", "【提示】", #"【[^【】\v]*】"#, 0xD64F54)
    ]

    private static func builtin(_ id: String, _ name: String, _ pattern: String, _ hex: UInt32) -> Self {
        Self(id: "builtin.\(id)", isBuiltin: true, name: name, pattern: pattern,
             isEnabled: true, color: .init(hex: hex))
    }
}

struct ReaderRegexHighlightRun: Equatable, Sendable {
    let range: NSRange
    let color: ReaderRegexHighlightColor

    /// Intersect paragraph-relative runs with a UTF-16 page fragment and rebase to zero.
    /// `runs` is the sorted, disjoint output from `ReaderRegexHighlightMatcher`.
    static func clipped(_ runs: [Self], to fragment: NSRange) -> [Self] {
        guard fragment.location >= 0, fragment.location != NSNotFound,
              fragment.length > 0, fragment.length <= Int.max - fragment.location else { return [] }
        let end = NSMaxRange(fragment)
        var low = 0
        var high = runs.count
        while low < high {
            let mid = low + (high - low) / 2
            if NSMaxRange(runs[mid].range) <= fragment.location { low = mid + 1 }
            else { high = mid }
        }
        var result: [Self] = []
        for run in runs[low...] {
            if run.range.location >= end { break }
            let start = max(run.range.location, fragment.location)
            let length = min(NSMaxRange(run.range), end) - start
            result.append(Self(range: NSRange(location: start - fragment.location, length: length), color: run.color))
        }
        return result
    }
}

/// Compiled, value-semantic snapshot. Matching is against the full normalized
/// display paragraph, not its page fragments (anchors and cross-page matches).
struct ReaderRegexHighlightMatcher: Equatable, Sendable {
    static let maximumCustomRules = 24
    static let maximumPatternLength = 256 // UTF-16
    static let maximumNameLength = 48 // UTF-16
    static let maximumParagraphLength = 16_384 // UTF-16
    static let disabled = Self(isEnabled: false)

    enum ValidationError: LocalizedError, Equatable {
        case missingName, longName, emptyPattern, longPattern, multilinePattern, invalidPattern, tooManyGroups
        case customLimit, readOnly

        var errorDescription: String? {
            switch self {
            case .missingName: "请输入规则名称。"
            case .longName: "规则名称过长（最多 \(ReaderRegexHighlightMatcher.maximumNameLength) 个 UTF-16 单元）。"
            case .emptyPattern: "请输入正则表达式。"
            case .longPattern: "表达式过长（最多 \(ReaderRegexHighlightMatcher.maximumPatternLength) 个 UTF-16 单元）。"
            case .multilinePattern: "表达式必须写在一行内；请使用转义符表示换行。"
            case .invalidPattern: "正则表达式语法有误。"
            case .tooManyGroups: "最多允许 32 个捕获组；可改用非捕获组 (?:…)。"
            case .customLimit: "最多可保存 \(ReaderRegexHighlightMatcher.maximumCustomRules) 条自定义规则。"
            case .readOnly: "内置规则只允许更改开关和颜色。"
            }
        }
    }

    private struct Entry: Equatable, Sendable {
        let rule: ReaderRegexHighlightRule
        let expression: NSRegularExpression

        static func == (lhs: Self, rhs: Self) -> Bool { lhs.rule == rhs.rule }
    }

    private static let builtinExpressions = Dictionary(uniqueKeysWithValues: ReaderRegexHighlightRule.builtins.compactMap { rule in
        (try? NSRegularExpression(pattern: rule.pattern)).map { (rule.id, $0) }
    })
    private let entries: [Entry]
    var isEmpty: Bool { entries.isEmpty }

    init(isEnabled: Bool, builtinRules: [ReaderRegexHighlightRule] = ReaderRegexHighlightRule.builtins,
         customRules: [ReaderRegexHighlightRule] = []) {
        guard isEnabled else { entries = []; return }
        let builtinEntries = ReaderRegexHighlightRule.builtins.compactMap { original -> Entry? in
            var rule = original
            if let settings = builtinRules.prefix(ReaderRegexHighlightRule.builtins.count).first(where: { $0.id == rule.id }) {
                rule.isEnabled = settings.isEnabled
                rule.color = settings.color
            }
            guard rule.isEnabled, let compiled = Self.builtinExpressions[rule.id] else { return nil }
            return Entry(rule: rule, expression: compiled)
        }
        entries = builtinEntries + customRules.prefix(Self.maximumCustomRules).compactMap { rule in
            guard !rule.isBuiltin, rule.isEnabled, let compiled = try? Self.compile(rule.pattern) else { return nil }
            return Entry(rule: rule, expression: compiled)
        }
    }

    static func validate(pattern: String) throws {
        _ = try compile(pattern)
    }

    private static func compile(_ pattern: String) throws -> NSRegularExpression {
        guard !pattern.isEmpty else { throw ValidationError.emptyPattern }
        guard pattern.utf16.prefix(maximumPatternLength + 1).count <= maximumPatternLength else {
            throw ValidationError.longPattern
        }
        guard !pattern.unicodeScalars.contains(where: CharacterSet.newlines.contains) else {
            throw ValidationError.multilinePattern
        }
        guard let expression = try? NSRegularExpression(pattern: pattern) else { throw ValidationError.invalidPattern }
        guard expression.numberOfCaptureGroups <= 32 else { throw ValidationError.tooManyGroups }
        return expression
    }

    /// The result is sorted and non-overlapping. Later rules win at each UTF-16
    /// position; zero-length matches do not color text. No strings or layout
    /// attributes are changed. Bounds are work counts, not wall-clock cutoffs,
    /// so the same text and snapshot give the same runs in both readers.
    func runs(in paragraph: String) -> [ReaderRegexHighlightRun] {
        guard !entries.isEmpty else { return [] }
        let length = paragraph.utf16.prefix(Self.maximumParagraphLength + 1).count
        guard length > 0, length <= Self.maximumParagraphLength else { return [] }
        let full = NSRange(location: 0, length: length)
        // Allocate one byte per UTF-16 code unit only if a rule matches.
        var winners: [UInt8] = []
        // ICU also reports progress for skipped start positions, even for a
        // simple pattern. Allow a normal scan of ordinary paragraphs, with
        // fixed ceilings for unusually long or expensive searches.
        let scanAllowance = min(length, 2_048)
        var remainingCustomProgress = min(scanAllowance * Self.maximumCustomRules + 256, 8_192)
        for (index, entry) in entries.enumerated() {
            let isCustom = !entry.rule.isBuiltin
            if isCustom && remainingCustomProgress <= 0 { break }
            let rank = UInt8(index + 1)
            var remainingRuleProgress = scanAllowance + 128
            var visitedMatches = 0
            entry.expression.enumerateMatches(in: paragraph, options: isCustom ? [.reportProgress] : [], range: full) { result, flags, stop in
                if flags.contains(.progress) {
                    // Foundation reports progress during both backtracking and
                    // the scan between matches; stop the engine cooperatively.
                    remainingRuleProgress -= 1
                    remainingCustomProgress -= 1
                    if remainingRuleProgress <= 0 || remainingCustomProgress <= 0 { stop.pointee = true }
                    return
                }
                guard let range = result?.range else { return }
                visitedMatches += 1
                if range.length > 0, range.location >= 0, range.location <= length,
                   range.length <= length - range.location {
                    if winners.isEmpty { winners = Array(repeating: 0, count: length) }
                    for offset in range.location..<NSMaxRange(range) { winners[offset] = rank }
                }
                if isCustom && visitedMatches >= 512 { stop.pointee = true }
            }
        }
        guard !winners.isEmpty else { return [] }
        var result: [ReaderRegexHighlightRun] = []
        var start = 0
        var rank = winners[0]
        for end in 1...length where end == length || winners[end] != rank {
            if rank > 0 {
                let color = entries[Int(rank) - 1].rule.color
                if let previous = result.last, previous.color == color, NSMaxRange(previous.range) == start {
                    result[result.count - 1] = .init(range: NSRange(location: previous.range.location,
                                                                  length: end - previous.range.location), color: color)
                } else {
                    result.append(.init(range: NSRange(location: start, length: end - start), color: color))
                }
            }
            if end < length { rank = winners[end] }
            start = end
        }
        return result
    }
}

@MainActor
final class ReaderRegexHighlightPreferences {
    static let shared = ReaderRegexHighlightPreferences()
    nonisolated static let defaultsKey = "reader.regexHighlight.v1"

    private struct BuiltinOverride: Codable, Equatable {
        var isEnabled: Bool
        var color: ReaderRegexHighlightColor
    }

    private struct Settings: Codable, Equatable {
        var isEnabled = false
        var builtinOverrides: [String: BuiltinOverride] = [:]
        var customRules: [ReaderRegexHighlightRule] = []

        var builtinRules: [ReaderRegexHighlightRule] {
            ReaderRegexHighlightRule.builtins.map { original in
                guard let value = builtinOverrides[original.id] else { return original }
                var rule = original
                rule.isEnabled = value.isEnabled
                rule.color = value.color
                return rule
            }
        }

        func compile() -> ReaderRegexHighlightMatcher {
            ReaderRegexHighlightMatcher(isEnabled: isEnabled, builtinRules: builtinRules, customRules: customRules)
        }
    }

    private struct State {
        let settings: Settings
        let matcher: ReaderRegexHighlightMatcher
        let revision: UInt64
    }

    private let defaults: UserDefaults
    private let key: String
    #if canImport(Combine)
    @Published private var state: State
    #else
    private var state: State
    #endif

    init(defaults: UserDefaults = .standard, key: String = ReaderRegexHighlightPreferences.defaultsKey) {
        self.defaults = defaults
        self.key = key
        var settings = Settings()
        if let data = defaults.data(forKey: key), data.count <= 96_000,
           let decoded = try? JSONDecoder().decode(Settings.self, from: data) {
            settings = decoded
            var ids = Set<String>()
            settings.customRules = decoded.customRules.prefix(ReaderRegexHighlightMatcher.maximumCustomRules)
                .compactMap { rule in
                    guard let valid = try? Self.checkedCustomRule(rule), ids.insert(rule.id).inserted else { return nil }
                    return valid
                }
        }
        state = State(settings: settings, matcher: settings.compile(), revision: 0)
    }

    var isEnabled: Bool { state.settings.isEnabled }
    var builtinRules: [ReaderRegexHighlightRule] { state.settings.builtinRules }
    var customRules: [ReaderRegexHighlightRule] { state.settings.customRules }
    var enabledCount: Int { (builtinRules + customRules).filter(\.isEnabled).count }
    var canAddCustomRule: Bool { customRules.count < ReaderRegexHighlightMatcher.maximumCustomRules }
    var matcher: ReaderRegexHighlightMatcher { state.matcher }
    /// Changes only when the rendering snapshot changes; sheet-only edits still publish.
    var revision: UInt64 { state.revision }

    func setEnabled(_ value: Bool) {
        var settings = state.settings
        settings.isEnabled = value
        update(settings)
    }

    func setRuleEnabled(_ value: Bool, id: String) { editRule(id) { $0.isEnabled = value } }
    func setRuleColor(_ value: ReaderRegexHighlightColor, id: String) { editRule(id) { $0.color = value } }

    func setRuleAppearance(id: String, isEnabled: Bool, color: ReaderRegexHighlightColor) {
        editRule(id) {
            $0.isEnabled = isEnabled
            $0.color = color
        }
    }

    func saveCustomRule(_ rule: ReaderRegexHighlightRule) throws {
        let checked = try Self.checkedCustomRule(rule)
        var settings = state.settings
        if let index = settings.customRules.firstIndex(where: { $0.id == checked.id }) {
            settings.customRules[index] = checked
        } else {
            guard canAddCustomRule else { throw ReaderRegexHighlightMatcher.ValidationError.customLimit }
            settings.customRules.append(checked)
        }
        update(settings)
    }

    func deleteCustomRules(at offsets: IndexSet) {
        var settings = state.settings
        settings.customRules = settings.customRules.enumerated().compactMap { offsets.contains($0.offset) ? nil : $0.element }
        update(settings)
    }

    func moveCustomRules(from offsets: IndexSet, to destination: Int) {
        var settings = state.settings
        let rules = settings.customRules
        guard let last = offsets.last, rules.indices.contains(last), (0...rules.count).contains(destination) else { return }
        let moved = offsets.map { rules[$0] }
        var remaining = rules.enumerated().compactMap { offsets.contains($0.offset) ? nil : $0.element }
        let insertion = destination - offsets.prefix(while: { $0 < destination }).count
        remaining.insert(contentsOf: moved, at: insertion)
        settings.customRules = remaining
        update(settings)
    }

    private static func checkedCustomRule(_ rule: ReaderRegexHighlightRule) throws -> ReaderRegexHighlightRule {
        typealias Error = ReaderRegexHighlightMatcher.ValidationError
        guard !rule.isBuiltin, UUID(uuidString: rule.id) != nil else { throw Error.readOnly }
        guard rule.name.utf16.prefix(ReaderRegexHighlightMatcher.maximumNameLength + 1).count
                <= ReaderRegexHighlightMatcher.maximumNameLength else { throw Error.longName }
        var checked = rule
        checked.name = rule.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !checked.name.isEmpty else { throw Error.missingName }
        try ReaderRegexHighlightMatcher.validate(pattern: checked.pattern)
        return checked
    }

    private func editRule(_ id: String, _ edit: (inout ReaderRegexHighlightRule) -> Void) {
        var settings = state.settings
        if let original = settings.builtinRules.first(where: { $0.id == id }) {
            var changed = original
            edit(&changed)
            guard changed != original else { return }
            settings.builtinOverrides[id] = BuiltinOverride(isEnabled: changed.isEnabled, color: changed.color)
        } else if let index = settings.customRules.firstIndex(where: { $0.id == id }) {
            edit(&settings.customRules[index])
        } else { return }
        update(settings)
    }

    private func update(_ settings: Settings) {
        guard settings != state.settings, let encoded = try? JSONEncoder().encode(settings) else { return }
        let matcher = settings.compile()
        let revision = matcher == state.matcher ? state.revision : state.revision &+ 1
        defaults.set(encoded, forKey: key)
        state = State(settings: settings, matcher: matcher, revision: revision)
    }
}

#if canImport(Combine)
extension ReaderRegexHighlightPreferences: ObservableObject {}
#endif
