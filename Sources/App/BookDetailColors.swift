import CoreGraphics
import SwiftUI
import UIKit

/// Cover-only samples in standard, non-extended sRGB; no UI or theme state is retained.
struct BookDetailSwatches: Equatable, Sendable {
    struct RGB: Equatable, Sendable {
        let red: Double
        let green: Double
        let blue: Double

        static let black = gray(0)
        static let white = gray(1)

        static func gray(_ value: Double) -> Self {
            Self(red: value, green: value, blue: value)
        }

        var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
        var chroma: Double { max(red, green, blue) - min(red, green, blue) }

        func mixed(with other: Self, amount: Double) -> Self {
            Self(red: red + (other.red - red) * amount,
                 green: green + (other.green - green) * amount,
                 blue: blue + (other.blue - blue) * amount)
        }

        // Only used for chromatic pixels/samples. Returns a position on the hue wheel in [0, 6).
        var hue: Double {
            let peak = max(red, green, blue)
            let delta = chroma
            guard delta > 0 else { return 0 }
            if peak == red {
                let phase = (green - blue) / delta
                return phase < 0 ? phase + 6 : phase
            }
            if peak == green { return 2 + (blue - red) / delta }
            return 4 + (red - green) / delta
        }

        func muted(maxChroma: Double) -> Self {
            guard chroma > maxChroma else { return self }
            return mixed(with: .gray(0.2126 * red + 0.7152 * green + 0.0722 * blue),
                         amount: 1 - maxChroma / chroma)
        }

        private var luminance: Double {
            func linear(_ value: Double) -> Double {
                value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }

        /// Move toward a neutral endpoint only as far as necessary to meet a contrast bound.
        func limited(to range: ClosedRange<Double>) -> Self {
            let value = luminance
            guard !range.contains(value) else { return self }
            let lighten = value < range.lowerBound
            let target = lighten ? range.lowerBound : range.upperBound
            let endpoint = lighten ? Self.white : .black
            var low = 0.0
            var high = 1.0
            for _ in 0..<14 {
                let mid = (low + high) / 2
                let value = mixed(with: endpoint, amount: mid).luminance
                if lighten ? value >= target : value <= target { high = mid }
                else { low = mid }
            }
            return mixed(with: endpoint, amount: high)
        }
    }

    let dominant: RGB
    let companion: RGB?

    private struct Bucket {
        var weight = 0.0
        var red = 0.0
        var green = 0.0
        var blue = 0.0

        mutating func add(_ color: RGB, weight: Double) {
            self.weight += weight
            red += color.red * weight
            green += color.green * weight
            blue += color.blue * weight
        }

        var average: RGB? {
            guard weight > 0 else { return nil }
            return RGB(red: red / weight, green: green / weight, blue: blue / weight)
        }
    }

    static func sample(_ image: UIImage) -> Self? {
        guard let source = image.cgImage, source.width > 0, source.height > 0,
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let scale = min(1, 48.0 / Double(max(source.width, source.height)))
        let width = max(1, Int((Double(source.width) * scale).rounded()))
        let height = max(1, Int((Double(source.height) * scale).rounded()))
        let rowBytes = width * 4
        let rgba = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        guard let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: rowBytes, space: space, bitmapInfo: rgba),
              let data = context.data else { return nil }
        let bounds = CGRect(x: 0, y: 0, width: CGFloat(width), height: CGFloat(height))
        context.clear(bounds)
        context.interpolationQuality = .medium
        // Orientation is immaterial to a whole-image histogram.
        context.draw(source, in: bounds)
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        var overall = Bucket()
        var histogram = Array(repeating: Bucket(), count: 12)
        var coloredPixels = 0
        for offset in stride(from: 0, to: height * rowBytes, by: 4) {
            let alpha = Double(bytes[offset + 3])
            guard alpha >= 192 else { continue }
            let color = RGB(red: min(1, Double(bytes[offset]) / alpha),
                            green: min(1, Double(bytes[offset + 1]) / alpha),
                            blue: min(1, Double(bytes[offset + 2]) / alpha))
            let chroma = color.chroma
            // Ignore nearly white paper/margins, but keep pale colors and grayscale artwork.
            if min(color.red, color.green, color.blue) >= 0.90, chroma < 0.06 { continue }
            overall.add(color, weight: 1)
            guard chroma >= 0.045 else { continue }
            coloredPixels += 1
            let bin = Int((color.hue * 2).rounded()) % histogram.count
            histogram[bin].add(color, weight: chroma * (0.35 + chroma))
        }
        // Require some coherent color evidence so stray pixels don't tint a monochrome cover.
        guard coloredPixels >= min(4, max(1, Int(overall.weight * 0.04))),
              let strongest = histogram.indices.max(by: { histogram[$0].weight < histogram[$1].weight }),
              let dominant = histogram[strongest].average else {
            return overall.average.map { Self(dominant: $0, companion: nil) }
        }
        let companion = histogram.indices.filter { $0 != strongest }.sorted {
            histogram[$0].weight > histogram[$1].weight
        }.lazy.compactMap { index -> RGB? in
            guard histogram[index].weight >= histogram[strongest].weight * 0.30,
                  let candidate = histogram[index].average else { return nil }
            let difference = abs(candidate.hue - dominant.hue)
            return min(difference, 6 - difference) >= 0.38 ? candidate : nil
        }.first
        return Self(dominant: dominant, companion: companion)
    }
}

struct BookDetailHeroColors {
    let foreground: Color
    let secondary: Color
    let accent: Color
    let onAccent: Color
    let panel: Color
    let control: Color
    let outline: Color
    let top: Color
    let bottom: Color
    /// A third, contrast-bounded gradient stop or radial highlight over `top`/`bottom`.
    let glow: Color

    init(swatches: BookDetailSwatches?, isManga: Bool, isDark: Bool) {
        typealias RGB = BookDetailSwatches.RGB
        let tint = swatches?.dominant ?? .gray(0.48)
        let highlight = swatches?.companion ?? tint
        if isManga && !isDark {
            // A bright, two-tone wash with dark ink. Keep text surfaces above L = 0.60.
            let paper = 0.60...1.0
            top = highlight.mixed(with: tint, amount: 0.20).mixed(with: .white, amount: 0.60).limited(to: paper).color
            bottom = tint.mixed(with: .white, amount: 0.72).limited(to: paper).color
            glow = tint.mixed(with: .white, amount: 0.82).color
            panel = tint.mixed(with: .white, amount: 0.88).color
            control = highlight.mixed(with: .white, amount: 0.78).color
            outline = tint.mixed(with: .gray(0.43), amount: 0.25).color
            foreground = RGB.gray(0.09).mixed(with: tint, amount: 0.12).limited(to: 0...0.025).color
            secondary = RGB.gray(0.24).mixed(with: tint, amount: 0.22).limited(to: 0...0.080).color
            accent = tint.muted(maxChroma: 0.48).mixed(with: .gray(0.32), amount: 0.38).limited(to: 0.065...0.145).color
            onAccent = RGB.white.color
        } else {
            // Novels use a deep tint in both modes. Dark-mode manga retains its
            // two-tone treatment but uses deep surfaces and light ink as well.
            let base = tint.muted(maxChroma: isManga ? 0.32 : 0.24)
            let deepTop = isManga ? highlight.mixed(with: base, amount: 0.28).muted(maxChroma: 0.32) : base
            let ceiling = isDark ? 0.095 : 0.122
            top = deepTop.mixed(with: .gray(isDark ? 0.19 : 0.43), amount: 0.36)
                .limited(to: (isDark ? 0.038 : 0.078)...ceiling).color
            bottom = base.mixed(with: .black, amount: isDark ? 0.47 : 0.22)
                .limited(to: (isDark ? 0.020 : 0.052)...(ceiling - 0.033)).color
            glow = deepTop.mixed(with: .white, amount: 0.22).limited(to: 0.060...ceiling).color
            panel = base.mixed(with: .gray(isDark ? 0.29 : 0.42), amount: 0.60)
                .limited(to: (isDark ? 0.047 : 0.083)...ceiling).color
            control = base.mixed(with: .white, amount: 0.24).limited(to: 0.072...ceiling).color
            outline = base.mixed(with: .white, amount: 0.42).limited(to: 0.21...0.48).color
            foreground = RGB.white.mixed(with: base, amount: 0.035).color
            secondary = RGB.white.mixed(with: base, amount: 0.12).color
            accent = tint.mixed(with: .white, amount: isManga ? 0.65 : 0.94).limited(to: 0.54...1).color
            onAccent = RGB.gray(0.09).mixed(with: base, amount: 0.16).limited(to: 0...0.025).color
        }
    }
}
