import SwiftUI

/// 固定导航由系统占位；常显的不透明底色同时覆盖状态栏，并让系统切换图标明暗。
struct ExploreTopicChrome<Back: View, Options: View>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let style: ExploreEditorialStyle
    let palette: ExploreTopicPalette
    @ViewBuilder let back: () -> Back
    @ViewBuilder let options: () -> Options

    private var background: Color {
        style == .stack ? palette.top : ExploreLook(isDark: scheme == .dark).page
    }

    func body(content: Content) -> some View {
        content
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarBackButtonHidden(true)
            .toolbar(.visible, for: .navigationBar)
            .toolbarBackground(background, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(style == .stack ? .dark : scheme, for: .navigationBar)
            .toolbar(.hidden, for: .tabBar)
            .toolbar {
                leading
                trailing
            }
    }

    @ToolbarContentBuilder private var leading: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarLeading, content: back).sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarLeading, content: back)
        }
    }

    @ToolbarContentBuilder private var trailing: some ToolbarContent {
        if #available(iOS 26.0, *) {
            ToolbarItem(placement: .topBarTrailing, content: options).sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .topBarTrailing, content: options)
        }
    }
}
