import SwiftUI
import UIKit

/// 可选页眉/页脚只呈现真实书名、章名和页码/进度。
enum ReaderRunningFurniture {
    static let height: CGFloat = 16
    static let outerSpace: CGFloat = 8
}

struct ReaderRunningHeader: View {
    let title: String
    let chapter: String
    let foreground: Color

    var body: some View {
        HStack(spacing: 10) {
            Text(title).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("reader.header.title")
            Text(chapter).lineLimit(1).frame(maxWidth: 110, alignment: .trailing)
                .accessibilityIdentifier("reader.header.chapter")
        }
        .appFont(.caption2)
        .foregroundStyle(foreground.opacity(0.58))
        .frame(height: ReaderRunningFurniture.height)
        .overlay(alignment: .bottom) {
            Rectangle().fill(foreground.opacity(0.15)).frame(height: 0.5).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("reader.header")
    }
}

struct ReaderRunningFooter: View {
    let title: String
    let chapter: String
    let position: String
    let foreground: Color

    var body: some View {
        HStack(spacing: 8) {
            Text(title).lineLimit(1).accessibilityIdentifier("reader.footer.title")
            Spacer(minLength: 2)
            Text(chapter).lineLimit(1).frame(maxWidth: 120)
                .accessibilityIdentifier("reader.footer.chapter")
            Spacer(minLength: 2)
            Text(position).monospacedDigit().lineLimit(1)
                .accessibilityIdentifier("reader.footer.position")
        }
        .appFont(.caption2).foregroundStyle(foreground.opacity(0.58))
        .frame(height: ReaderRunningFurniture.height)
        .overlay(alignment: .top) {
            Rectangle().fill(foreground.opacity(0.15)).frame(height: 0.5).allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("reader.footer")
    }
}

// MARK: - 用户布局

struct ReaderFurnitureLayout: Codable, Equatable {
    enum Page: String, CaseIterable, Identifiable {
        case first, body
        var id: String { rawValue }
        var title: String { self == .first ? "首页" : "正文" }
    }

    enum Slot: String, CaseIterable, Identifiable {
        case topLeft, topCenter, topRight, bottomLeft, bottomCenter, bottomRight
        var id: String { rawValue }
        var top: Bool { Self.allCases.prefix(3).contains(self) }
        var title: String {
            switch self {
            case .topLeft: "左上"; case .topCenter: "上方居中"; case .topRight: "右上"
            case .bottomLeft: "左下"; case .bottomCenter: "下方居中"; case .bottomRight: "右下"
            }
        }
    }

    enum Component: String, Codable, CaseIterable, Identifiable {
        case book, chapter, position, clock, battery
        var id: String { rawValue }
        var title: String {
            switch self { case .book: "书名"; case .chapter: "章节名"; case .position: "阅读位置"
            case .clock: "时间"; case .battery: "电量" }
        }
    }

    private var first: [String: Component]? = nil
    private var body: [String: Component]? = nil

    init() {}

    var needsBattery: Bool { [first, body].contains { $0?.values.contains(.battery) == true } }
    static func read(_ data: Data) -> Self {
        guard data.count <= 8192, let value = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
        return value
    }
    var encoded: Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return (try? encoder.encode(self)) ?? Data()
    }

    func custom(for page: Page) -> [String: Component]? { page == .first ? first : body }
    func components(for page: Page) -> [String: Component] {
        custom(for: page) ?? [Slot.topLeft.rawValue: .book, Slot.bottomLeft.rawValue: .chapter,
                              Slot.bottomRight.rawValue: .position]
    }
    mutating func set(_ component: Component?, at slot: Slot, page: Page) {
        var values = components(for: page)
        values[slot.rawValue] = component
        if page == .first { first = values } else { body = values }
    }
    mutating func swap(_ a: Slot, _ b: Slot, page: Page) {
        guard a != b else { return }
        var values = components(for: page)
        let source = values[a.rawValue]
        values[a.rawValue] = values[b.rawValue]
        values[b.rawValue] = source
        if page == .first { first = values } else { body = values }
    }
}

struct ReaderFurnitureRow: View {
    let components: [String: ReaderFurnitureLayout.Component]
    let top: Bool
    let book: String
    let chapter: String
    let position: String
    let foreground: Color
    let customFont: Bool

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(top ? ReaderFurnitureLayout.Slot.allCases.prefix(3) : ReaderFurnitureLayout.Slot.allCases.suffix(3))) { slot in
                let alignment: Alignment = switch slot {
                case .topLeft, .bottomLeft: .leading
                case .topRight, .bottomRight: .trailing
                default: .center
                }
                if let component = components[slot.rawValue] {
                    label(component).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: alignment)
                        .accessibilityIdentifier("reader.furniture.value." + slot.rawValue)
                } else { Color.clear.frame(maxWidth: .infinity).accessibilityHidden(true) }
            }
        }
        .appFont(.system(size: 11))
        .environment(\.readerUsesThemeUIFont, customFont)
        .foregroundStyle(foreground.opacity(0.64))
        .frame(height: ReaderRunningFurniture.height)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func label(_ component: ReaderFurnitureLayout.Component) -> some View {
        switch component {
        case .book: Text(book)
        case .chapter: Text(chapter)
        case .position: Text(position).monospacedDigit()
        case .clock:
            TimelineView(.periodic(from: .now, by: 15)) { tick in
                Text(tick.date, format: .dateTime.hour().minute()).monospacedDigit()
            }
        case .battery:
            TimelineView(.periodic(from: .now, by: 30)) { _ in
                let level = UIDevice.current.batteryLevel
                if level >= 0 {
                    let percent = Int((level * 100).rounded())
                    let symbol = percent <= 10 ? "battery.0percent" : percent <= 35 ? "battery.25percent"
                        : percent <= 60 ? "battery.50percent" : percent <= 85 ? "battery.75percent" : "battery.100percent"
                    Label("\(percent)%", systemImage: symbol)
                        .monospacedDigit()
                }
            }
        }
    }
}

/// Edits the actual page. Only the six edge slots and the center tools accept touches.
struct ReaderFurnitureEditor: View {
    @ObservedObject var settings: ReadSettings
    let foreground: Color
    let background: Color
    let onDone: () -> Void

    @State private var page = ReaderFurnitureLayout.Page.body
    @State private var showingAdd = false
    @State private var destination = ReaderFurnitureLayout.Slot.topLeft
    @ThemePalette private var palette
    private typealias Slot = ReaderFurnitureLayout.Slot
    private typealias Component = ReaderFurnitureLayout.Component

    private var layout: ReaderFurnitureLayout { .read(settings.furnitureLayoutData) }
    private var fields: [String: Component] { layout.components(for: page) }

    var body: some View {
        ZStack {
            Rectangle().fill(.black.opacity(0.16)).ignoresSafeArea()
            VStack {
                slots(top: true)
                Spacer(minLength: 12)
                controls
                Spacer(minLength: 12)
                slots(top: false)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
        }
        .accessibilityIdentifier("reader.furniture.editor")
        .accessibilityAction(.escape, onDone)
        .sheet(isPresented: $showingAdd) { componentPicker }
    }

    private var controls: some View {
        VStack(spacing: 12) {
            Picker("应用于", selection: $page) {
                ForEach(ReaderFurnitureLayout.Page.allCases) { page in Text(page.title).tag(page) }
            }
            .pickerStyle(.segmented)
            Button {
                destination = Slot.allCases.first { fields[$0.rawValue] == nil } ?? .topLeft
                showingAdd = true
            } label: {
                Label("添加组件", systemImage: "plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("reader.furniture.add")
            Button(action: onDone) {
                Label("退出编辑", systemImage: "chevron.down")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("reader.furniture.done")
        }
        .frame(maxWidth: 210)
        .padding(12)
        .foregroundStyle(palette.primary)
        .appGlass(in: RoundedRectangle(cornerRadius: 22, style: .continuous), tint: palette.surface, tintOpacity: 0.38)
    }

    private func slots(top: Bool) -> some View {
        HStack(spacing: 8) {
            ForEach(Slot.allCases.filter { $0.top == top }) { slot in
                let component = fields[slot.rawValue]
                Button {
                    destination = slot
                    showingAdd = true
                } label: {
                    Text(component?.title ?? "＋ \(slot.title)")
                        .appFont(.caption.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .foregroundStyle(foreground)
                        .background(background.opacity(0.92), in: RoundedRectangle(cornerRadius: 12))
                        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(foreground.opacity(0.32)) }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(slot.title)，\(component?.title ?? "空位置")")
                .accessibilityIdentifier("reader.furniture.slot." + slot.rawValue)
                .contextMenu {
                    if component != nil {
                        Button("移除组件", role: .destructive) { set(nil, at: slot) }
                    }
                }
                .draggable(slot.rawValue)
                .dropDestination(for: String.self) { items, _ in
                    guard let item = items.first, let source = Slot(rawValue: item), source != slot,
                          fields[source.rawValue] != nil else { return false }
                    var next = layout
                    next.swap(source, slot, page: page)
                    persist(next, enabling: slot)
                    return true
                }
            }
        }
    }

    private var componentPicker: some View {
        NavigationStack {
            Form {
                Picker("放置位置", selection: $destination) {
                    ForEach(Slot.allCases) { slot in Text(slot.title).tag(slot) }
                }
                Section("选择组件") {
                    ForEach(Component.allCases) { item in
                        Button(item.title) { set(item, at: destination); showingAdd = false }
                            .accessibilityIdentifier("reader.furniture.component." + item.rawValue)
                    }
                    if fields[destination.rawValue] != nil {
                        Button("移除这个位置的组件", role: .destructive) {
                            set(nil, at: destination)
                            showingAdd = false
                        }
                    }
                }
            }
            .navigationTitle("添加组件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { showingAdd = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func set(_ component: Component?, at slot: Slot) {
        var next = layout
        next.set(component, at: slot, page: page)
        persist(next, enabling: component == nil ? nil : slot)
    }

    private func persist(_ next: ReaderFurnitureLayout, enabling slot: Slot?) {
        settings.objectWillChange.send()
        settings.furnitureLayoutData = next.encoded
        if let slot {
            if slot.top { settings.showRunningHeader = true }
            else { settings.showRunningFooter = true }
        }
    }
}

/// Reference-counted by SwiftUI state for the visible BookOn reader, not a global launch preference.
struct ReaderBatteryActivity: ViewModifier {
    let wantsBattery: Bool
    @State private var original: Bool?
    func body(content: Content) -> some View {
        content.onChange(of: wantsBattery, initial: true) { _, wants in
            if wants {
                guard original == nil else { return }
                original = UIDevice.current.isBatteryMonitoringEnabled
                UIDevice.current.isBatteryMonitoringEnabled = true
            } else { restore() }
        }
        .onDisappear { restore() }
    }
    private func restore() {
        guard let original else { return }
        UIDevice.current.isBatteryMonitoringEnabled = original
        self.original = nil
    }
}
