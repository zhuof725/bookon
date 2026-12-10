import SwiftUI
import UIKit

/// 子页面共用同一份 ReadSettings；正文与浮动面板不需要等“保存”。
struct ReaderSettingsForm: View {
    @ObservedObject var settings: ReadSettings
    let destination: ReaderSettingsDestination
    var onEditFurniture: (() -> Void)? = nil
    @ThemePalette private var palette

    var body: some View {
        Form {
            switch destination {
            case .display:
                Section("正文") {
                    ReaderLayoutControl(title: "字号", identifier: "font", value: settings.liveBinding(\.fontSize), range: 12...36)
                    ReaderSettingsLinkRow(symbol: "textformat", title: "字体管理", identifier: "reader.fontManager") {
                        FontManagerView()
                    }
                }
                ReaderAppearanceControls(settings: settings)
            case .spacing:
                ReaderSpacingSettings(settings: settings)
            case .furniture:
                if let onEditFurniture {
                    Section {
                        Button(action: onEditFurniture) {
                            Label("在阅读页面上编辑位置", systemImage: "hand.tap")
                        }
                        .accessibilityIdentifier("reader.furniture.editOnPage")
                    }
                }
                Section {
                    Toggle("显示页眉", isOn: settings.liveBinding(\.showRunningHeader))
                        .accessibilityIdentifier("reader.settings.header")
                    Toggle("显示页脚", isOn: settings.liveBinding(\.showRunningFooter))
                        .accessibilityIdentifier("reader.settings.footer")
                    Toggle("组件使用自定义字体", isOn: settings.liveBinding(\.furnitureUsesCustomFont))
                        .accessibilityIdentifier("reader.furniture.themeFont")
                    if !settings.furnitureLayoutData.isEmpty {
                        Button("恢复默认位置") { settings.liveBinding(\.furnitureLayoutData).wrappedValue = Data() }
                            .accessibilityIdentifier("reader.furniture.reset")
                    }
                } footer: {
                    Text("页眉显示书名。页脚在翻页模式显示章节和页码，在上下滚动模式显示章名和章节序号。不会隐藏正文里的章节标题。")
                }
            case .highlight, .more, .speech, .bubbles, .title, .fonts, .preferences:
                EmptyView() // These destinations have dedicated screens.
            }
        }
        .scrollContentBackground(.hidden)
        .background { AppThemeCanvas().ignoresSafeArea() }
        .foregroundStyle(palette.primary)
        .navigationTitle(destination.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
