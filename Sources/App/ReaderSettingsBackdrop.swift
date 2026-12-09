import SwiftUI

/// 日常设置悬浮在书页上，不改变阅读容器的可用尺寸或当前阅读位置。
struct ReaderSettingsGlassBackdrop: View {
    @ObservedObject var settings: ReadSettings
    let onDismiss: () -> Void
    let onOpen: (ReaderSettingsDestination) -> Void
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .bottom) {
                Button(action: onDismiss) {
                    Rectangle().fill(.black.opacity(scheme == .dark ? 0.16 : 0.08))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .ignoresSafeArea()
                .accessibilityLabel("关闭阅读设置")
                .accessibilityIdentifier("reader.settings.dismiss")

                ReaderSettingsPanel(settings: settings, onOpen: onOpen)
                    .frame(maxHeight: min(geometry.size.height * 0.58, 480), alignment: .bottom)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .accessibilityAction(.escape, onDismiss)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}
