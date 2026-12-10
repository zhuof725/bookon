import SwiftUI
import UIKit

/// 首页格子对应真实设置页，不保留只用于装饰的入口。
enum ReaderSettingsDestination: String, CaseIterable, Identifiable, Hashable {
    case display, spacing, speech, highlight, bubbles, title, furniture, more, fonts, preferences

    var id: String { rawValue }
    var title: String {
        switch self {
        case .display: "显示设置"
        case .spacing: "间距设置"
        case .speech: "朗读设置"
        case .highlight: "高亮设置"
        case .bubbles: "气泡设置"
        case .title: "标题样式"
        case .furniture: "页眉页脚"
        case .more: "更多设置"
        case .fonts: "字体管理"
        case .preferences: "完整阅读设置"
        }
    }

    var symbol: String {
        switch self {
        case .display: "textformat.size"
        case .spacing: "text.alignleft"
        case .speech: "speaker.wave.2"
        case .highlight: "highlighter"
        case .bubbles: "bubble.left.and.bubble.right"
        case .title: "textformat"
        case .furniture: "doc.text"
        case .more: "ellipsis.circle"
        case .fonts: "textformat"
        case .preferences: "slider.horizontal.3"
        }
    }
}

/// 面板只控制共享的阅读设置；同一实例驱动底下的正文，滑杆变化立即可见。
struct ReaderSettingsPanel: View {
    @ObservedObject var settings: ReadSettings
    let onOpen: (ReaderSettingsDestination) -> Void
    @ObservedObject private var fonts = ReadingFontManager.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @ThemePalette private var palette
    @State private var fontError: String?

    private let tiles: [ReaderSettingsDestination] = [.display, .spacing, .speech, .highlight, .bubbles, .title, .furniture, .more]
    private var accent: Color { Color(uiColor: .systemBlue) }
    private var tileBackground: Color { palette.primary.opacity(scheme == .dark ? 0.13 : 0.08) }
    private var outerShape: RoundedRectangle { RoundedRectangle(cornerRadius: 26, style: .continuous) }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }.scrollIndicators(.hidden)
        }
        .frame(maxWidth: 480)
        .clipShape(outerShape)
        .appGlass(in: outerShape, tint: palette.surface, tintOpacity: 0.26)
        .overlay { outerShape.strokeBorder(palette.border.opacity(0.8), lineWidth: 0.75).allowsHitTesting(false) }
        .contentShape(outerShape)
        .foregroundStyle(palette.primary)
        .tint(accent)
        .buttonStyle(.plain)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("reader.settings.panel")
        .alert("字体不可用", isPresented: Binding(get: { fontError != nil }, set: { if !$0 { fontError = nil } })) {
            Button("好", role: .cancel) { fontError = nil }
        } message: { Text(fontError ?? "") }
    }

    private var content: some View {
        VStack(spacing: 12) {
            VStack(spacing: 7) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) { sizingRow; fontMenu }
                    VStack(alignment: .trailing, spacing: 6) { sizingRow; fontMenu }
                }
                divider
                paperRow(.day)
                paperRow(.night)
                followSwitch
                divider
                turnRow
            }
            .padding(12)
            .background(tileBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            tileGrid
            Button { onOpen(.preferences) } label: {
                HStack {
                    Label("完整阅读设置", systemImage: "slider.horizontal.3")
                        .appFont(.subheadline.weight(.medium))
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).accessibilityHidden(true)
                }
                .padding(.horizontal, 12).frame(minHeight: 44)
                .background(tileBackground, in: RoundedRectangle(cornerRadius: 14))
                .contentShape(Rectangle())
            }
            .accessibilityIdentifier("reader.settings.preferences")
        }
        .padding(14)
    }

    private var divider: some View { Divider().overlay(palette.border.opacity(0.32)).padding(.vertical, 3) }

    private var sizingRow: some View {
        HStack(spacing: 6) {
            sizeButton("小", label: "减小字号", id: "down", delta: -1, enabled: settings.fontSize > 12)
            Slider(value: settings.liveBinding(\.fontSize), in: 12...36, step: 1)
                .frame(minWidth: 56, minHeight: 44)
                .accessibilityLabel("正文字号")
                .accessibilityValue("\(Int(settings.fontSize)) 点")
                .accessibilityIdentifier("reader.settings.font.slider")
            sizeButton("大", label: "增大字号", id: "up", delta: 1, enabled: settings.fontSize < 36)
        }
    }

    private func sizeButton(_ text: String, label: String, id: String, delta: Double, enabled: Bool) -> some View {
        Button { settings.adjustFont(delta) } label: {
            Text(text).appFont(.subheadline.weight(.semibold))
                .frame(width: 34, height: 34)
                .background(tileBackground, in: Circle())
                .frame(width: 36, height: 44)
                .contentShape(Rectangle())
        }
        .opacity(enabled ? 1 : 0.42)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier("reader.settings.font." + id)
    }

    private var fontMenu: some View {
        let name = fonts.selectedPostScriptName.isEmpty ? "系统字体" : fonts.selectedDisplayName
        return Menu {
            ForEach(fonts.builtInFonts + fonts.importedFonts.flatMap(\.faces)) { face in
                Button {
                    do { try fonts.select(face.id) }
                    catch { fontError = error.localizedDescription }
                } label: {
                    let title = face.id.isEmpty ? "系统字体" : face.name
                    if fonts.selectedPostScriptName == face.id { Label(title, systemImage: "checkmark") }
                    else { Text(title) }
                }
            }
            Divider()
            Button("字体管理", systemImage: "folder") { onOpen(.fonts) }
        } label: {
            HStack(spacing: 6) {
                Text(name).appFont(.subheadline.weight(.medium)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: 111).padding(.horizontal, 9)
            .frame(minHeight: 39)
            .background(tileBackground, in: RoundedRectangle(cornerRadius: 14))
            .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("阅读字体")
        .accessibilityValue(name)
        .accessibilityIdentifier("reader.settings.font.menu")
    }

    private func paperRow(_ mode: ReaderDayNightMode) -> some View {
        HStack(spacing: 7) {
            railIcon(mode == .day ? "sun.max" : "moon")
            ScrollView(.horizontal) {
                HStack(spacing: 5) {
                    ForEach(mode.quickThemeIndices, id: \.self) { index in
                        let paper = ReadSettings.themes[index]
                        let selected = settings.selectedTheme(for: mode) == index
                        Button { settings.selectQuickTheme(index, for: mode) } label: {
                            let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
                            Text("文").appFont(.subheadline)
                                .foregroundStyle(paper.fg).frame(width: 34, height: 34)
                                .background(paper.bg, in: shape)
                                .overlay { shape.strokeBorder(selected ? accent : Color.clear, lineWidth: 2) }
                                .frame(width: 37, height: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityLabel(mode.title + paper.name)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("reader.settings.paper.\(index)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private var followSwitch: some View {
        Toggle(isOn: Binding(get: { settings.followsSystemAppearance }, set: { value in
            settings.setFollowsSystemAppearance(value, system: scheme == .dark ? .night : .day)
        })) {
            HStack(spacing: 7) {
                railIcon("circle.lefthalf.filled")
                Text("跟随系统深浅色").appFont(.subheadline.weight(.medium))
            }
        }
        .toggleStyle(.switch)
        .frame(minHeight: 44)
        .accessibilityIdentifier("reader.settings.followSystem")
    }

    private var turnRow: some View {
        HStack(spacing: 7) {
            railIcon("book.closed")
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    turnPill(.curl, id: "curl")
                    turnPill(.slide, id: "slide")
                    turnPill(.translation, id: "translation")
                    turnPill(.instant, id: "instant")
                    turnPill(nil, id: "vertical")
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    private func turnPill(_ style: PageTurnStyle?, id: String) -> some View {
        let selected = style.map { settings.pageMode == 1 && settings.pageTurnStyle == $0.rawValue } ?? (settings.pageMode == 0)
        return Button { settings.setTurnStyle(style) } label: {
            Text(style?.title ?? "上下滚动").appFont(.subheadline)
                .foregroundStyle(selected ? Color.white : palette.primary)
                .padding(.horizontal, 10).frame(minHeight: 35)
                .background(selected ? accent : tileBackground, in: Capsule())
                .frame(minHeight: 44).contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("reader.settings.turn." + id)
    }

    private func railIcon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 15, weight: .semibold))
            .frame(width: 18).accessibilityHidden(true)
    }

    private var tileGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: typeSize.isAccessibilitySize ? 2 : 4), spacing: 9) {
            ForEach(tiles) { tile in
                Button { onOpen(tile) } label: {
                    VStack(spacing: 5) {
                        Image(systemName: tile.symbol).font(.system(size: 19, weight: .medium))
                            .accessibilityHidden(true)
                        Text(tile.title).appFont(.caption.weight(.medium))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 2).padding(.vertical, 5)
                    .frame(maxWidth: .infinity, minHeight: 55)
                    .background(tileBackground, in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("reader.settings.tile." + tile.rawValue)
            }
        }
    }
}
