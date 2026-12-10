import SwiftUI

/// 行距使用字高倍率；页边距保留原有的物理点数，避免升级后移动版心。
struct ReaderSpacingSettings: View {
    @ObservedObject var settings: ReadSettings

    var body: some View {
        Section {
            control("行间距", "line", \.lineSpacing, 0...20) { String(format: "%+.0f%%", ($0 - 10) * 10) }
            control("段间距", "paragraph", \.paragraphSpacing, 0...20) { String(format: "%.0f%%", $0 * 10) }
            control("左边距", "left", \.leftMargin, 0...60)
            control("右边距", "right", \.rightMargin, 0...60)
            control("上边距", "top", \.topMargin, 0...80)
            control("下边距", "bottom", \.bottomMargin, 0...80)
        } header: {
            Text("间距设置")
        } footer: {
            Text("行间距以默认字高为基准，段间距以字高为单位。页边距以点计；调整后保留当前阅读位置。")
        }
    }

    private func control(_ title: String, _ id: String, _ key: ReferenceWritableKeyPath<ReadSettings, Double>,
                         _ range: ClosedRange<Double>, display: ((Double) -> String)? = nil) -> some View {
        ReaderLayoutControl(title: title, identifier: id, value: settings.liveBinding(key), range: range,
                            displayValue: display)
    }
}
