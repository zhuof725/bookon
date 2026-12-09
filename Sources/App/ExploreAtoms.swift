import SwiftUI

/// 白鸟社手机首页的尺寸与浅／深色规则。仅作用于探索，不覆盖 App 全局主题。
struct ExploreLook {
    let isDark: Bool
    static let leading: CGFloat = 32
    static let railInset: CGFloat = 24

    static func rgb(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 255) / 255,
              green: Double((hex >> 8) & 255) / 255,
              blue: Double(hex & 255) / 255)
    }

    var page: Color { isDark ? .black : .white }
    var title: Color { Self.rgb(isDark ? 0xf5f5f7 : 0x111111) }
    var heading: Color { Self.rgb(isDark ? 0xf5f5f7 : 0x1d1d1f) }
    var secondary: Color { Self.rgb(isDark ? 0x98989d : 0x828287) }
    var chevron: Color { Self.rgb(isDark ? 0x636366 : 0x8e8e93) }
    var placeholder: Color { Self.rgb(isDark ? 0x141416 : 0xe5e5ea) }
    var panel: Color { isDark ? Self.rgb(0x1c1c1e) : .white }
    var hairline: Color { isDark ? .white.opacity(0.11) : .black.opacity(0.08) }

    func section(_ layout: ExploreLayout) -> some ShapeStyle {
        let stops: [Gradient.Stop]
        if isDark || layout == .categoryList {
            stops = [.init(color: page, location: 0), .init(color: page, location: 1)]
        } else if layout == .editorial {
            stops = [.init(color: .white, location: 0.34), .init(color: Self.rgb(0xfafafc), location: 0.66),
                     .init(color: Self.rgb(0xf3f3f6), location: 1)]
        } else if layout == .genreStack {
            stops = [.init(color: .white, location: 0), .init(color: Self.rgb(0xfafafc), location: 0.65),
                     .init(color: Self.rgb(0xf4f4f7), location: 1)]
        } else {
            stops = [.init(color: .white, location: 0), .init(color: Self.rgb(0xfdfdfe), location: 0.32),
                     .init(color: Self.rgb(0xf9f9fb), location: 0.68), .init(color: Self.rgb(0xf4f4f7), location: 1)]
        }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }
}

/// 不吸附的横滑栏。背景由栏目的整宽渐变负责，横栏自己只裁切滑动内容。
struct ExploreRail<Content: View>: View {
    var spacing: CGFloat
    var trailing: CGFloat
    var top: CGFloat
    var bottom: CGFloat
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(alignment: .top, spacing: spacing) { content() }
                .padding(.leading, ExploreLook.leading)
                .padding(.trailing, trailing)
                .padding(.top, top)
                .padding(.bottom, bottom)
        }
        .scrollIndicators(.hidden)
    }
}

/// LazyHStack/VStack 可能预创建离屏子项；末端真实进入当前轴的滚动视口才翻页。
struct ExploreEndVisibility: ViewModifier {
    let axis: Axis
    let onVisible: () -> Void

    func body(content: Content) -> some View {
        let horizontal = axis == .horizontal
        content.onGeometryChange(for: Bool.self) { geometry in
            let space = NamedCoordinateSpace.scrollView(axis: horizontal ? .horizontal : .vertical)
            let frame = geometry.frame(in: space)
            guard let viewport = geometry.bounds(of: space) else { return false }
            if horizontal {
                if let outer = geometry.bounds(of: .scrollView(axis: .vertical)) {
                    let nested = geometry.frame(in: .scrollView(axis: .vertical))
                    guard nested.maxY > 0 && nested.minY < outer.height else { return false }
                }
                return frame.maxX > 0 && frame.minX < viewport.width
            }
            return frame.maxY > 0 && frame.minY < viewport.height
        } action: { isVisible in
            if isVisible { onVisible() }
        }
    }
}

struct ExploreSectionHeading: View {
    @Environment(\.colorScheme) private var scheme
    let title: String
    var subtitle: String? = nil
    var showsChevron = false

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.system(size: 19, weight: .semibold))
                    .tracking(-0.25)
                    .foregroundStyle(look.title)
                    .lineLimit(1)
                    .frame(minHeight: 23)
                if showsChevron {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(look.chevron)
                        .frame(width: 15, height: 15)
                        .accessibilityHidden(true)
                }
            }
            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 13))
                    .foregroundStyle(look.secondary)
                    .lineLimit(1)
                    .frame(minHeight: 17)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, ExploreLook.leading)
        .padding(.trailing, 20)
        .contentShape(Rectangle())
        .accessibilityAddTraits(.isHeader)
    }
}

/// SwiftUI 按下动效，同参考页的 0.95／0.97 视觉反馈。
struct ExplorePress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let scale: CGFloat

    init(scale: CGFloat = 0.95) { self.scale = scale }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

/// 封面沿用 BookOn 的缓存及书源请求头；书脊反光、规格与阴影独立于下载。
struct ExploreReferenceCover: View {
    struct Size {
        let width: CGFloat
        let height: CGFloat
        let radius: CGFloat
        let shadow: Double
        let blur: CGFloat
        let y: CGFloat

        static let standard = Self(width: 156, height: 236, radius: 4, shadow: 0.22, blur: 8, y: 8)
        static let compact = Self(width: 70.5, height: 104, radius: 3, shadow: 0.20, blur: 6, y: 5)
        static let main = Self(width: 156, height: 236, radius: 4, shadow: 0.26, blur: 10, y: 8)
        static let mini = Self(width: 74, height: 112, radius: 3.5, shadow: 0.22, blur: 6, y: 5)
        static let chart = Self(width: 52, height: 75, radius: 3, shadow: 0.20, blur: 7, y: 6)
        static let stackFront = Self(width: 122, height: 186, radius: 3.5, shadow: 0.48, blur: 14, y: 12)
        static let stackRear = Self(width: 92, height: 140, radius: 3, shadow: 0.38, blur: 9, y: 8)
        static let bentoFront = Self(width: 108, height: 168, radius: 3.5, shadow: 0.26, blur: 8, y: 8)
        static let bentoMini = Self(width: 52, height: 79, radius: 2.5, shadow: 0.22, blur: 5, y: 4)
    }

    @Environment(\.colorScheme) private var scheme
    let book: Book?
    let size: Size

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        let shape = RoundedRectangle(cornerRadius: size.radius)
        ZStack(alignment: .leading) {
            look.placeholder.overlay {
                if let book {
                    Text(book.name)
                        .font(.system(size: size.width < 60 ? 9 : 11, weight: .medium))
                        .foregroundStyle(look.title)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 7)
                }
            }
            if let book, let url = BookCoverLocation.url(for: book) {
                DiscoverCoverImage(url: url, origin: book.origin, preparesDetailTint: true,
                                   usesExternalPlaceholder: true)
                    .id(url)
                if look.isDark { Color.black.opacity(0.14) }
                LinearGradient(stops: [
                    .init(color: .white.opacity(0.35), location: 0),
                    .init(color: .black.opacity(0.18), location: 0.28),
                    .init(color: .white.opacity(0.42), location: 0.55),
                    .init(color: .black.opacity(0.08), location: 1)
                ], startPoint: .leading, endPoint: .trailing)
                .frame(width: 6)
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(shape)
        .overlay { shape.strokeBorder(look.hairline, lineWidth: 0.5) }
        .shadow(color: .black.opacity(look.isDark ? 0 : size.shadow), radius: size.blur, x: 0, y: size.y)
        .accessibilityHidden(true)
    }
}
