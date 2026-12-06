import SwiftUI

/// 参考手机页标题行的 33/16 pt 横向留白、59 pt 行高和双胶囊。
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

/// 分区只定位本页已有的模块，不改变数据源或配置。
struct ExploreSectionPopover: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceTransparency) private var solid
    let boards: [ExploreBoard]
    let onSelect: (String) -> Void
    let onDismiss: () -> Void

    var body: some View {
        let look = ExploreLook(isDark: scheme == .dark)
        let shape = RoundedRectangle(cornerRadius: 34)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("探索分区")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(look.secondary)
                    .padding(.leading, 20).padding(.vertical, 6)
                    .accessibilityAddTraits(.isHeader)
                ForEach(boards) { board in
                    Button {
                        onSelect(board.id)
                    } label: {
                        HStack(spacing: 13) {
                            Image(systemName: board.layout.symbol)
                                .font(.system(size: 18)).frame(width: 22)
                                .accessibilityHidden(true)
                            Text(board.displayTitle).font(.system(size: 16.5)).lineLimit(1)
                            Spacer(minLength: 2)
                        }
                        .foregroundStyle(look.title)
                        .padding(.horizontal, 16)
                        .frame(height: 42)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ExplorePress(scale: 0.98))
                }
            }
            .padding(.horizontal, 8).padding(.top, 10).padding(.bottom, 12)
        }
        .scrollIndicators(.hidden)
        .frame(width: 250, height: min(520, 51 + CGFloat(boards.count) * 42))
        .background {
            if solid { shape.fill(look.panel) } else { shape.fill(.regularMaterial) }
        }
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(look.isDark ? 0.16 : 0.9), lineWidth: 1) }
        .shadow(color: .black.opacity(0.15), radius: 23, y: 18)
        .accessibilityAction(.escape) { onDismiss() }
        .accessibilityIdentifier("explore.sections")
    }
}
