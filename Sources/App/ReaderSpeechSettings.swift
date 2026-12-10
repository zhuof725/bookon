import SwiftUI
import UIKit

/// Reuses the current reader's controller. This view supplies sections to the parent Form.
struct ReaderSpeechSettings: View {
    @ObservedObject var settings: ReadSettings
    @ObservedObject var aloud: ReaderAloudController
    @ObservedObject private var engines = SpeakEngineModel.shared
    let openVoices: () -> Void
    var stopSourceAudio: () -> Void = {}
    @AppStorage(AloudTTSConfig.readerInterfaceKey) private var readerInterface = AloudTTSConfig.ReaderInterface.player.rawValue
    @AppStorage(AloudTTSConfig.mixAudioKey) private var mixAudio = false
    @AppStorage(AloudTTSConfig.preloadKey) private var preload = AloudTTSConfig.defaultPreloadCount
    @AppStorage(AloudTTSConfig.tailTrimKey) private var tail = 0
    @AppStorage(ReaderAloudHighlightStyle.Mode.lightKey) private var light = ""
    @AppStorage(ReaderAloudHighlightStyle.Mode.darkKey) private var dark = ""
    @State private var showEngines = false
    @State private var confirmReset = false

    var body: some View {
        engineSection
        Section("朗读界面") {
            Picker("朗读时界面", selection: $readerInterface) {
                ForEach(AloudTTSConfig.ReaderInterface.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
            }
            .accessibilityIdentifier("reader.speech.interface")
        }
        colorSection
        Section {
            Toggle("与其他应用同时播放", isOn: $mixAudio)
                .accessibilityIdentifier("reader.speech.mix")
        } header: { Text("音频混合") } footer: {
            Text("开启后允许在线朗读和系统语音与其他 App 同时播放；关闭后朗读独占音频输出。")
        }
        Section("朗读状态") {
            LabeledContent("当前状态", value: aloud.playbackStatus.rawValue)
                .accessibilityIdentifier("reader.speech.status")
        }
        speedSection
        Section {
            StepSlider(title: "预加载段落", units: "段", range: AloudTTSConfig.preloadRange, step: 1,
                       id: "preload", value: $preload)
        } header: { Text("预加载") } footer: {
            Text("范围 1–20。在线引擎可提前准备更多段落，减少等待。")
        }
        Section {
            StepSlider(title: "裁剪尾部", units: "ms", range: AloudTTSConfig.tailTrimRange, step: 50,
                       id: "tail", value: $tail)
        } header: { Text("尾部裁剪") } footer: {
            Text("仅裁去在线朗读音频结尾检测到的静音，最长为所设时长。0 为关闭。")
        }
        resetSection
    }

    private var engineSection: some View {
        Section("朗读引擎") {
            VStack(alignment: .leading, spacing: 8) {
                Text("引擎").appFont(.body)
                Menu {
                    engineOption(nil)
                    ForEach(engines.list) { engine in engineOption(engine) }
                } label: {
                    HStack {
                        Text(aloud.engineName).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 6)
                        Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold))
                    }
                    .foregroundStyle(.primary)
                    .frame(minHeight: 34)
                    .contentShape(Rectangle())
                }
                .accessibilityIdentifier("reader.speech.engine")
            }
            Button { showEngines = true } label: {
                LabeledContent {
                    Text("\(engines.list.count) 个源")
                } label: { Label("朗读管理", systemImage: "waveform.circle") }
            }
            .accessibilityIdentifier("reader.speech.manage")
            Button(action: openVoices) {
                Label("音色、角色与朗读净化", systemImage: "person.wave.2")
            }
            .accessibilityIdentifier("reader.speech.voices")
        }
        .onAppear { engines.reload(); aloud.refreshEngineLabel() }
        .sheet(isPresented: $showEngines, onDismiss: { engines.reload(); aloud.refreshEngineLabel() }) {
            SpeakEngineList(aloud: aloud)
        }
    }

    private func engineOption(_ engine: HTTPTTS?) -> some View {
        let system = engine == nil && AloudTTSConfig.selectedEngine == nil
        let selected = system || engine.map { "\($0.id)" == AloudTTSConfig.selectedEngineID } == true
        return Button {
            stopSourceAudio()
            aloud.selectEngine(engine)
        } label: {
            if selected { Label(engine?.displayName ?? "系统语音", systemImage: "checkmark") }
            else { Text(engine?.displayName ?? "系统语音") }
        }
    }

    private var colorSection: some View {
        Section {
            Picker("高亮样式", selection: settings.liveBinding(\.highlightStyle)) {
                ForEach(ReaderHighlightPreset.allCases) { preset in
                    Text(preset.title).tag(preset.rawValue)
                }
            }
            .accessibilityIdentifier("reader.settings.highlight")
            colorRow("浅色模式高亮色", mode: .light, value: $light)
            colorRow("深色模式高亮色", mode: .dark, value: $dark)
            if !light.isEmpty || !dark.isEmpty {
                Button("恢复预设高亮色") { light = ""; dark = "" }
            }
            highlightPreview
        } header: {
            Text("朗读高亮")
        } footer: {
            Text("开启高亮时，自选颜色优先于预设。关闭高亮只停止着色，不影响朗读。")
        }
    }

    private var highlightPreview: some View {
        let paper = settings.currentPaper
        let highlight = ReaderAloudHighlightStyle.color(forBackground: UIColor(paper.bg),
                                                        legacyOverride: settings.runningHighlightColor)
        return Text("正在朗读的句子")
            .appFont(.body)
            .padding(4)
            .foregroundStyle(paper.fg)
            .background(Color(uiColor: highlight), in: RoundedRectangle(cornerRadius: 5))
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(paper.bg, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityIdentifier("reader.settings.highlight.preview")
    }

    private func colorRow(_ title: String, mode: ReaderAloudHighlightStyle.Mode, value: Binding<String>) -> some View {
        ColorPicker(title, selection: Binding(get: {
            Color(uiColor: mode.tint(storedRGB: value.wrappedValue) ?? mode.defaultTint)
        }, set: { color in
            if let rgb = mode.storedRGB(for: UIColor(color)) { value.wrappedValue = rgb }
        }), supportsOpacity: false)
        .accessibilityIdentifier("reader.speech.color.\(mode.rawValue)")
        .onChange(of: value.wrappedValue) { aloud.speechHighlightColorsDidChange() }
    }

    private var speedSection: some View {
        Section {
            StepSlider(title: "朗读速度", units: "倍", range: AloudTTSConfig.settingsSpeedRange, step: 1,
                       id: "speed", value: Binding(get: { aloud.speed }, set: { aloud.speed = $0 }),
                       display: { String(format: "%.1f", AloudTTSConfig.rateDisplay(for: $0)) })
        } header: { Text("语速") } footer: {
            Text("范围 0.1–3.0 倍。在线引擎按原规则传递 speakSpeed；系统声部受设备允许的速率限制。")
        }
    }

    private var resetSection: some View {
        Section {
            Button("恢复默认设置", role: .destructive) { confirmReset = true }
                .accessibilityIdentifier("reader.speech.reset")
        }
        .onChange(of: mixAudio) { aloud.applyAudioMixPreference() }
        .alert("恢复朗读默认设置？", isPresented: $confirmReset) {
            Button("取消", role: .cancel) {}
            Button("恢复", role: .destructive) {
                aloud.speed = AloudTTSConfig.defaultSpeechRate
                preload = AloudTTSConfig.defaultPreloadCount
                tail = 0
                mixAudio = false
                readerInterface = AloudTTSConfig.ReaderInterface.player.rawValue
                light = ""; dark = ""
                aloud.speechHighlightColorsDidChange()
            }
        } message: { Text("已导入的引擎、当前音色和角色设定不会被删除或更换。") }
    }

    private struct StepSlider: View {
        let title: String
        let units: String
        let range: ClosedRange<Int>
        let step: Int
        let id: String
        @Binding var value: Int
        var display: (Int) -> String = { String($0) }

        var body: some View {
            VStack(spacing: 3) {
                LabeledContent(title, value: "\(display(value)) \(units)")
                    .monospacedDigit()
                    .accessibilityIdentifier("reader.speech.value.\(id)")
                HStack(spacing: 6) {
                    stepButton(-step)
                    Slider(value: Binding(get: { Double(min(range.upperBound, max(range.lowerBound, value))) },
                                          set: { value = Int($0.rounded()) }),
                           in: Double(range.lowerBound)...Double(range.upperBound), step: Double(step))
                    .accessibilityLabel(title)
                    .accessibilityIdentifier("reader.speech.\(id)")
                    stepButton(step)
                }
            }
        }
        private func stepButton(_ delta: Int) -> some View {
            Button {
                value = min(range.upperBound, max(range.lowerBound, value + delta))
            } label: {
                Image(systemName: delta < 0 ? "minus.circle.fill" : "plus.circle.fill")
                    .font(.title3).frame(width: 44, height: 44)
            }
            .buttonStyle(.borderless)
            .disabled(delta < 0 ? value <= range.lowerBound : value >= range.upperBound)
            .accessibilityLabel((delta < 0 ? "减少" : "增加") + title)
        }
    }
}
