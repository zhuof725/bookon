import SwiftUI

/// Scroll content stays below the status bar; only the page color extends above it.
struct ExploreHomeViewport<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var displayScale
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { viewport in
            content()
                .padding(.top, 1 / displayScale)
                .frame(width: viewport.size.width, height: viewport.size.height)
                .clipped()
        }
        .background { ExploreLook(isDark: scheme == .dark).page.ignoresSafeArea() }
    }
}

/// 保留标题行的横向留白与 59 pt 行高，动作区只放右上角的更多菜单。
struct ExploreHomeHeader<Actions: View>: View {
    @Environment(\.colorScheme) private var scheme
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        HStack(spacing: 12) {
            Text("探索")
                .font(.system(size: 30, weight: .bold))
                .tracking(-0.5)
                .foregroundStyle(look.heading)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            actions()
        }
        .padding(.leading, 33)
        .padding(.trailing, 16)
        .padding(.top, 7)
        .padding(.bottom, 8)
        .background(look.page)
    }
}

struct ExploreHomePill: View {
    @Environment(\.colorScheme) private var scheme
    let title: String

    var body: some View {
        let dark = scheme == .dark
        let light = [ExploreLook.rgb(0xfdfdff), ExploreLook.rgb(0xf4f5f8), ExploreLook.rgb(0xe3e5e9)]
        let night = [ExploreLook.rgb(0x333335), ExploreLook.rgb(0x242426), ExploreLook.rgb(0x1c1c1e)]
        Text(title)
            .font(.system(size: 17))
            .foregroundStyle(dark ? ExploreLook.rgb(0xf5f5f7) : ExploreLook.rgb(0x111113))
            .lineLimit(1)
            .padding(.horizontal, 15)
            .frame(height: 44)
            .background {
                Capsule().fill(LinearGradient(colors: dark ? night : light, startPoint: .top, endPoint: .bottom))
            }
            .overlay { Capsule().strokeBorder(.white.opacity(dark ? 0.13 : 0.85), lineWidth: 0.5) }
            .shadow(color: .black.opacity(dark ? 0.30 : 0.11), radius: 4, y: 2)
            .contentShape(Capsule())
    }
}

struct ExploreCircleControl: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    let symbol: String
    var tint: Color? = nil

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(tint == nil ? look.title : .white)
            .frame(width: 44, height: 44)
            .background {
                if let tint {
                    Circle().fill(tint)
                } else if solid {
                    Circle().fill(look.panel)
                } else {
                    Circle().fill(.regularMaterial)
                }
            }
            .overlay { Circle().strokeBorder(tint == nil ? look.hairline : .white.opacity(0.16), lineWidth: 0.75) }
            .shadow(color: .black.opacity(scheme == .dark ? 0.28 : 0.13), radius: 5, y: 2)
            .contentShape(Circle())
    }
}
