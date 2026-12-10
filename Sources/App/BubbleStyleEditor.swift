import SwiftUI
import PhotosUI
import ImageIO
import UIKit
import UniformTypeIdentifiers

struct BubbleStyleSettingsView: View {
    @ObservedObject var store = BubbleStyleStore.shared
    var showsOwnDone = true
    @AppStorage("reader.bubble.haptics") private var haptics = true
    @AppStorage("reader.bubble.browserFull") private var browserFull = false
    @AppStorage("reader.bubble.edgeBack") private var edgeBack = true
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var draft: BubbleStyle?
    @State private var deleting: BubbleStyle?
    @State private var importing = false
    @State private var exporting = false
    @State private var document: BubbleExportDocument?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                presetSection
                displaySection
                managementSection
                sizingSection
                controlsSection
                if !store.styles.isEmpty { savedStylesSection }
            }
            .frame(maxWidth: 600)
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .tint(.primary)
        .navigationTitle("气泡设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if showsOwnDone {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }.accessibilityIdentifier("bubble.done")
                }
            }
        }
        .sheet(item: $draft) { style in BubbleStyleEditor(store: store, draft: style) }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            perform { try store.importStyle(from: result.get()) }
        }
        .fileExporter(isPresented: $exporting, document: document, contentType: .json, defaultFilename: "bubble-style") { result in
            document = nil
            if case .failure(let error) = result { self.error = error.localizedDescription }
        }
        .alert("删除这个气泡样式？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { style in
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { perform { try store.delete(style.id) } }
        } message: { _ in Text("删除正在使用的样式后会恢复默认气泡。") }
        .alert("气泡样式", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好", role: .cancel) { error = nil }
        } message: { Text(error ?? "") }
    }

    private var ink: UIColor { scheme == .dark ? .white : .black }
    private var customStyle: BubbleStyle? {
        (store.selectedPreset == nil ? store.selectedStyle : nil) ?? store.styles.last
    }

    private var presetSection: some View {
        card("气泡样式", padding: 12) {
            let layout = AnyLayout(HStackLayout(spacing: 6))
            ViewThatFits(in: .horizontal) {
                layout { presetButtons }
                VStack(spacing: 6) { presetButtons }
            }
        }
    }

    @ViewBuilder private var presetButtons: some View {
        ForEach(BubblePreset.allCases) { preset in
            let selected = store.selectedPreset == preset
            Button { perform { try store.select(preset.selectionID) } } label: {
                tile(preset.title, selected: selected) {
                    if let style = selected ? store.selectedStyle : preset.style() {
                        thumbnail(style)
                    } else {
                        referenceThumbnail(selected: selected)
                    }
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(preset == .reference ? "默认气泡" : preset.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .accessibilityIdentifier(preset == .reference ? "bubble.default" : "bubble.\(preset.rawValue)")
        }
        if store.styles.count > 1 {
            Menu {
                ForEach(store.styles) { style in
                    Button {
                        perform { try store.select(style.id) }
                    } label: {
                        if store.selectedID == style.id { Label(style.name, systemImage: "checkmark") }
                        else { Text(style.name) }
                    }
                }
            } label: { customTile }
            .accessibilityIdentifier("bubble.custom")
        } else {
            Button {
                if let customStyle { perform { try store.select(customStyle.id) } }
                else { draft = BubbleStyle() }
            } label: { customTile }
            .buttonStyle(.plain)
            .accessibilityIdentifier("bubble.custom")
        }
    }

    private var customTile: some View {
        let selected = store.selectedPreset == nil
        return tile("自定义气泡", selected: selected) {
            if let customStyle { thumbnail(customStyle) }
            else {
                Image(systemName: "tag").font(.title2)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("自定义气泡")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func tile<Preview: View>(_ title: String, selected: Bool, @ViewBuilder preview: () -> Preview) -> some View {
        VStack(spacing: 4) {
            preview().frame(height: 31).accessibilityHidden(true)
            Text(title).font(.caption).fixedSize()
        }
        .foregroundStyle(selected ? Color.primary : Color.secondary)
        .frame(minWidth: 66, maxWidth: .infinity, minHeight: 56)
        .padding(.horizontal, 3)
        .background(selected ? Color.primary.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(selected ? Color.primary : .clear, lineWidth: 1.5) }
        .contentShape(Rectangle())
    }

    private func thumbnail(_ style: BubbleStyle) -> some View {
        let image = BubbleStyleRenderer.image(style: style, count: 99, fontSize: 18, color: ink)
        let fit = min(1, min(52 / image.size.width, 30 / image.size.height))
        return Image(uiImage: image).resizable()
            .frame(width: fit * image.size.width, height: fit * image.size.height)
    }

    @ViewBuilder private func referenceThumbnail(selected: Bool) -> some View {
        if selected {
            let image = CommentBubble.image(count: 99, fontSize: 18, color: ink)
            let fit = min(1, min(52 / image.size.width, 30 / image.size.height))
            Image(uiImage: image).resizable().frame(width: fit * image.size.width, height: fit * image.size.height)
        } else {
            Image(systemName: "bubble.left").font(.system(size: 27))
                .overlay { Text("99").font(.system(size: 9, weight: .semibold)).offset(y: -2) }
        }
    }

    private var displaySection: some View {
        card("显示偏好") {
            VStack(alignment: .leading, spacing: 12) {
                Text("Browser 默认显示")
                Picker("Browser 默认显示", selection: $browserFull) {
                    Text("半屏").tag(false)
                    Text("全屏").tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("bubble.browserFull")
                Toggle("边缘返回", isOn: $edgeBack).tint(.primary)
                    .accessibilityIdentifier("bubble.edgeBack")
            }
        }
    }

    private var managementSection: some View {
        card("管理", padding: 4) {
            VStack(alignment: .leading, spacing: 0) {
                action("新建样式", symbol: "plus.circle", id: "bubble.new") { draft = BubbleStyle() }
                action("导入样式", symbol: "square.and.arrow.down", id: "bubble.import") { importing = true }
                action("导出当前样式", symbol: "square.and.arrow.up", id: "bubble.export") {
                    perform {
                        document = BubbleExportDocument(data: try store.exportCurrent())
                        exporting = true
                    }
                }
            }
        }
    }

    private var sizingSection: some View {
        VStack(spacing: 24) {
            card("整体大小") {
                VStack(alignment: .leading, spacing: 8) {
                    scaleSlider("当前样式大小", keyPath: \.overall, range: BubbleSizing.overallRange,
                                value: String(format: "%.2f×", store.sizing.overall), id: "bubble.overallScale")
                    Text("只调整当前样式；自定义气泡的宽高比可在样式编辑器内设置。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            card("文字大小") {
                scaleSlider("数字字号比例", keyPath: \.numberRatio, range: BubbleSizing.numberRange,
                            value: "\(Int((store.sizing.numberRatio * 100).rounded()))%", id: "bubble.numberScale")
            }
        }
    }

    private func scaleSlider(_ title: String, keyPath: WritableKeyPath<BubbleSizing, Double>,
                             range: ClosedRange<Double>, value: String, id: String) -> some View {
        VStack(spacing: 6) {
            LabeledContent(title) { Text(value).monospacedDigit() }
            Slider(value: Binding(get: { store.sizing[keyPath: keyPath] }, set: { next in
                var sizing = store.sizing
                sizing[keyPath: keyPath] = next
                perform { try store.updateSizing(sizing) }
            }), in: range, step: keyPath == \.overall ? 0.05 : 0.01)
            .accessibilityLabel(title)
            .accessibilityValue(value)
            .accessibilityIdentifier(id)
        }
    }

    private var controlsSection: some View {
        card("交互") {
            Toggle("触感反馈", isOn: $haptics).tint(.primary)
                .accessibilityIdentifier("bubble.haptics")
        }
    }

    private var savedStylesSection: some View {
        card("自定义样式") {
            VStack(spacing: 8) {
                ForEach(store.styles) { style in
                    HStack {
                        Button { perform { try store.select(style.id) } } label: {
                            HStack {
                                Text(style.name).lineLimit(1)
                                if store.selectedID == style.id { Image(systemName: "checkmark") }
                            }.frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        Button("编辑") { draft = style }
                        Button(role: .destructive) { deleting = style } label: {
                            Label("删除", systemImage: "trash").labelStyle(.iconOnly)
                        }
                    }
                }
            }
        }
    }

    private func action(_ title: String, symbol: String, id: String, run: @escaping () -> Void) -> some View {
        Button(action: run) {
            Label(title, systemImage: symbol)
                .frame(maxWidth: .infinity, minHeight: 49, alignment: .leading)
                .padding(.horizontal, 12)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    private func card<Content: View>(_ title: String, padding: CGFloat = 16, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline).accessibilityAddTraits(.isHeader).padding(.horizontal, 16)
            content().padding(padding).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
    }

    private func perform(_ work: () throws -> Void) {
        do { try work(); error = nil }
        catch { self.error = error.localizedDescription }
    }
}

private struct BubbleExportDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data

    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct BubbleStyleEditor: View {
    @ObservedObject var store: BubbleStyleStore
    @State var draft: BubbleStyle
    @Environment(\.dismiss) private var dismiss
    @State private var photo: PhotosPickerItem?
    @State private var error: String?
    @State private var importing = false
    private var customColor: Binding<Color> {
        Binding(get: { Color(uiColor: BubbleStyleRenderer.hex(draft.colorHex)) }, set: { value in
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            if UIColor(value).getRed(&r, green: &g, blue: &b, alpha: &a) {
                draft.colorHex = String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
            }
        })
    }
    var body: some View {
        NavigationStack {
            Form {
                Section("样式名称") { TextField("自定义气泡", text: $draft.name).accessibilityIdentifier("bubble.name") }
                Section("创建方式") {
                    Picker("创建方式", selection: $draft.mode) {
                        Text("模板").tag("template"); Text("SVG").tag("svg"); Text("图片").tag("image")
                    }.pickerStyle(.segmented)
                }
                if draft.mode == "template" {
                    Section("模板") {
                        Picker("模板", selection: $draft.template) {
                            Text("气泡").tag("bubble"); Text("白色糖果").tag("candy"); Text("方泡").tag("square")
                        }.pickerStyle(.segmented)
                        Text("气泡：简洁轮廓；白色糖果：白底黑边、深灰数字；方泡：方形轮廓和左下尾巴。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else if draft.mode == "svg" {
                    Section("SVG 背景") {
                        TextEditor(text: $draft.svg).font(.system(.caption, design: .monospaced)).frame(minHeight: 150)
                            .accessibilityIdentifier("bubble.svg")
                        Button("填入示例") { draft.svg = "<svg viewBox=\"0 0 40 30\"><rect x=\"2\" y=\"2\" width=\"36\" height=\"26\" rx=\"9\" fill=\"none\" stroke=\"currentColor\"/></svg>" }
                        Text("仅支持静态背景：rect/circle/ellipse/line/polygon/polyline/path（M L H V C Q Z）。颜色用 #RRGGBB 或 currentColor。暂不支持分组、变换、文字、渐变、脚本、外链或嵌入图片；不支持的内容会提示错误，不会加载网络。数字由下方格式绘制。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                } else {
                    Section("背景图片") {
                        PhotosPicker("从相册选择背景图", selection: $photo, matching: .images)
                        if importing { ProgressView("正在导入…") }
                        Text("建议透明 PNG。导入后缩小至 512 像素并保留透明度，原相册图片不修改。最大原图 8 MB。")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Section("文字与数字") {
                    Toggle("显示评论数字", isOn: $draft.showNumber)
                    TextField("显示格式，可用 {n} 代表评论数", text: $draft.format).accessibilityIdentifier("bubble.format")
                    Toggle("文字颜色跟随正文", isOn: $draft.followText)
                    if !draft.followText { ColorPicker("自定义颜色", selection: customColor, supportsOpacity: false) }
                }
                Section("尺寸") {
                    HStack { Text("整体大小"); Spacer(); Text(String(format: "%.2fx", draft.scale)) }
                    Slider(value: $draft.scale, in: 0.6...1.8, step: 0.05).accessibilityIdentifier("bubble.scale")
                    HStack { Text("宽高比"); Spacer(); Text(String(format: "%.2fx", draft.aspect)) }
                    Slider(value: $draft.aspect, in: 0.6...2, step: 0.05)
                }
                if let warning = BubbleStyleStore.validate(draft) { Section { Text(warning).foregroundStyle(.orange) } }
                if let error { Section { Text(error).foregroundStyle(.red) } }
            }
            .safeAreaInset(edge: .top) {
                VStack(spacing: 8) {
                    if BubbleStyleStore.validate(draft) == nil {
                        Image(uiImage: BubbleStyleRenderer.image(style: draft, count: 42, fontSize: 32, color: .label))
                            .accessibilityLabel("气泡实时预览，评论数 42").accessibilityIdentifier("bubble.preview")
                    } else { Image(systemName: "bubble.right").font(.largeTitle) }
                    Text(draft.name).font(.headline)
                    Text("显示 42 · 保存后选用，取消不改变原设置").font(.caption).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity).padding(12).background { AppGlassSurface(shape: RoundedRectangle(cornerRadius: 12, style: .continuous)) }
            }
            .navigationTitle("新建/编辑气泡").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        do { try store.save(draft, selecting: true); dismiss() }
                        catch { self.error = error.localizedDescription }
                    }.disabled(importing || BubbleStyleStore.validate(draft) != nil).accessibilityIdentifier("bubble.save")
                }
            }
            .task(id: photo) {
                guard let photo else { return }
                importing = true
                defer { importing = false }
                do {
                    guard let data = try await photo.loadTransferable(type: Data.self), data.count <= 8_000_000,
                          let src = CGImageSourceCreateWithData(data as CFData, nil),
                          let image = CGImageSourceCreateThumbnailAtIndex(src, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 512, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary),
                          let png = UIImage(cgImage: image).pngData(), png.count <= 2_000_000 else {
                        error = "图片无效或超过大小限制，请选择其他图片"; return
                    }
                    try Task.checkCancellation()
                    draft.imageData = png; error = nil
                } catch is CancellationError {} catch { self.error = error.localizedDescription }
            }
        }
    }
}
