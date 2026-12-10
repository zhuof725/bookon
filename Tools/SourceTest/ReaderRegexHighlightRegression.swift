import Foundation

struct ReaderRegexHighlightRegression {
    @MainActor
    static func run() throws {
        let rules = ReaderRegexHighlightRule.builtins
        let pairs = [("“", "”"), ("‘", "’"), ("「", "」"), ("『", "』"), ("【", "】")]
        let matcher = ReaderRegexHighlightMatcher(isEnabled: true)
        for (index, pair) in pairs.enumerated() {
            for newline in ["\n", "\r", "\r\n", "\u{000B}", "\u{000C}", "\u{0085}", "\u{2028}", "\u{2029}"] {
                let invalid = "\(pair.0)跨\(newline)行\(pair.1)😀"
                let valid = "\(pair.0)𠮷字\(pair.1)"
                let expected = ReaderRegexHighlightRun(range: NSRange(location: invalid.utf16.count,
                                                                       length: valid.utf16.count),
                                                       color: rules[index].color)
                precondition(matcher.runs(in: invalid + valid) == [expected])
            }
        }
        precondition(ReaderRegexHighlightMatcher.disabled.runs(in: "「内容」").isEmpty)
        precondition(matcher.runs(in: String(repeating: "字", count: 16_384) + "「内容」").isEmpty)

        let red = ReaderRegexHighlightColor(hex: 0xFF0000)
        let blue = ReaderRegexHighlightColor(hex: 0x0000FF)
        let first = ReaderRegexHighlightRule(name: "词", pattern: "😀字", color: red)
        let last = ReaderRegexHighlightRule(name: "单字", pattern: "字", color: blue)
        let empty = ReaderRegexHighlightRule(name: "零宽", pattern: "(?=字)")
        let text = "前「😀字」后"
        let layered = ReaderRegexHighlightMatcher(isEnabled: true, customRules: [first, last, empty])
        let actual = layered.runs(in: text)
        precondition(actual == [
            .init(range: NSRange(location: 1, length: 1), color: rules[2].color),
            .init(range: NSRange(location: 2, length: 2), color: red),
            .init(range: NSRange(location: 4, length: 1), color: blue),
            .init(range: NSRange(location: 5, length: 1), color: rules[2].color)
        ])
        precondition(ReaderRegexHighlightRun.clipped(actual, to: NSRange(location: 4, length: 3)) == [
            .init(range: NSRange(location: 0, length: 1), color: blue),
            .init(range: NSRange(location: 1, length: 1), color: rules[2].color)
        ])
        let longLine = String(repeating: "文", count: 700) + "第12章"
        let simple = ReaderRegexHighlightRule(name: "章节", pattern: "第[0-9]+章")
        precondition(ReaderRegexHighlightMatcher(isEnabled: true, customRules: [simple])
            .runs(in: longLine).first?.range == NSRange(location: 700, length: 4))
        let hard = ReaderRegexHighlightRule(name: "回溯", pattern: "(x+x+)+y")
        let bounded = ReaderRegexHighlightMatcher(isEnabled: true, customRules: [hard, last])
        precondition(bounded.runs(in: String(repeating: "x", count: 700) + "字").first?.color == blue)
        for invalid in ["", "[", "词\n句", String(repeating: "x", count: 257)] {
            precondition((try? ReaderRegexHighlightMatcher.validate(pattern: invalid)) == nil)
        }

        let key = "bookon.regex.regression.\(UUID().uuidString)"
        let defaults = UserDefaults.standard
        defer { defaults.removeObject(forKey: key) }
        let preferences = ReaderRegexHighlightPreferences(defaults: defaults, key: key)
        precondition(!preferences.isEnabled && preferences.enabledCount == 5 && preferences.matcher.isEmpty)
        let copy = rules[0].customCopy()
        precondition(!copy.isBuiltin && copy.id != rules[0].id && copy.pattern == rules[0].pattern)
        preferences.setRuleAppearance(id: rules[0].id, isEnabled: false, color: red)
        precondition(preferences.revision == 0)
        try preferences.saveCustomRule(first)
        try preferences.saveCustomRule(last)
        preferences.setEnabled(true)
        let enabledRevision = preferences.revision
        precondition(enabledRevision > 0 && preferences.matcher.runs(in: text)[2].color == blue)
        preferences.moveCustomRules(from: IndexSet(integer: 1), to: 0)
        precondition(preferences.revision > enabledRevision)
        let restored = ReaderRegexHighlightPreferences(defaults: defaults, key: key)
        precondition(restored.isEnabled && restored.customRules == [last, first])
        precondition(restored.builtinRules[0].color == red && !restored.builtinRules[0].isEnabled)
        precondition(restored.matcher.runs(in: text)[1].range == NSRange(location: 2, length: 3))
        restored.deleteCustomRules(at: IndexSet(integer: 1))
        precondition(restored.customRules == [last])
        print("ReaderRegexHighlight regression passed")
    }
}
