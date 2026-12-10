import UIKit

/// 仅广播绘制状态；进度不会发布到 ReaderView，避免每个字触发分页宿主更新。
final class AloudHighlightModel: NSObject {
    static let changedName = Notification.Name("ReaderAloudHighlightChanged")
    private(set) var value: AloudHighlight?

    func update(_ next: AloudHighlight?) {
        precondition(Thread.isMainThread)
        guard next != value else { return }
        value = next
        NotificationCenter.default.post(name: Self.changedName, object: self)
    }

    func clear() { update(nil) }
}

/// 朗读高亮的颜色：暖色半透明底，深浅主题都能看清且不遮字（对应参考图二）。
enum ReaderAloudHighlightStyle {
    static let color = UIColor { trait in
        trait.userInterfaceStyle == .dark
            ? UIColor(red: 0.95, green: 0.78, blue: 0.45, alpha: 0.28)
            : UIColor(red: 0.86, green: 0.70, blue: 0.40, alpha: 0.38)
    }

    enum Mode: String {
        case light, dark

        static let lightKey = "reader.aloud.highlight.lightRGB.v1"
        static let darkKey = "reader.aloud.highlight.darkRGB.v1"

        var key: String { self == .light ? Self.lightKey : Self.darkKey }
        var tintOpacity: CGFloat { self == .light ? 0.38 : 0.28 }
        var defaultTint: UIColor {
            self == .light ? UIColor(red: 0.86, green: 0.70, blue: 0.40, alpha: 1)
                           : UIColor(red: 0.95, green: 0.78, blue: 0.45, alpha: 1)
        }

        /// RGB only: rendering keeps the same translucency as the automatic highlight.
        func tint(storedRGB: String) -> UIColor? {
            guard storedRGB.utf8.count == 6, let rgb = UInt32(storedRGB, radix: 16) else { return nil }
            return UIColor(red: CGFloat((rgb >> 16) & 255) / 255,
                           green: CGFloat((rgb >> 8) & 255) / 255,
                           blue: CGFloat(rgb & 255) / 255, alpha: 1)
        }

        var customColor: UIColor? {
            tint(storedRGB: UserDefaults.standard.string(forKey: key) ?? "")?.withAlphaComponent(tintOpacity)
        }

        func storedRGB(for color: UIColor) -> String? {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard color.getRed(&r, green: &g, blue: &b, alpha: &a),
                  r.isFinite, g.isFinite, b.isFinite else { return nil }
            func byte(_ component: CGFloat) -> Int { Int((min(max(component, 0), 1) * 255).rounded()) }
            return String(format: "%02X%02X%02X", byte(r), byte(g), byte(b))
        }
    }

    /// 纸色决定深浅色板；关闭高亮优先于自选色，其余预设用于无自选色时。
    static func color(forBackground background: UIColor, legacyOverride: UIColor? = nil) -> UIColor {
        if legacyOverride?.cgColor.alpha == 0 { return .clear }
        let mode = mode(forBackground: background)
        return mode.customColor ?? legacyOverride ?? mode.defaultTint.withAlphaComponent(mode.tintOpacity)
    }

    private static func mode(forBackground background: UIColor) -> Mode {
        var white: CGFloat = 1
        var alpha: CGFloat = 1
        if !background.getWhite(&white, alpha: &alpha) {
            var r: CGFloat = 1, g: CGFloat = 1, b: CGFloat = 1
            background.getRed(&r, green: &g, blue: &b, alpha: &alpha)
            white = 0.299 * r + 0.587 * g + 0.114 * b
        }
        return white < 0.45 ? .dark : .light
    }
}
