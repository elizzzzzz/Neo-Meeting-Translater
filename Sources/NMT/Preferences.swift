import SwiftUI
import NeoCore

enum SettingsTab { case general, overlay }

struct Preferences: View {
    @Bindable var app: Workspace
    private var current: Engine { app.client.engine }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("本地设置").font(.title2.weight(.semibold))
                Spacer()
                Picker("设置分类", selection: $app.settingsTab) {
                    Text("通用").tag(SettingsTab.general)
                    Text("字幕浮窗").tag(SettingsTab.overlay)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 190)
                Spacer()
                Button("完成") { app.settings = false }.buttonStyle(ActionStyle(primary: true, height: 32)).keyboardShortcut(.defaultAction)
            }.padding(20)
            if app.settingsTab == .overlay {
                OverlayPreferences(style: $app.overlay)
            } else {
                general
            }
        }.frame(width: 558, height: 580).background(Color.canvas).foregroundStyle(Color.ink).tint(Color.lavender)
            .onExitCommand { app.settings = false }
    }

    private var general: some View {
        Form {
            Section("语音识别") {
                LabeledContent("SenseVoice  ·  Silero VAD") {
                    Text(app.asrReady ? "文件已就绪" : "缺少模型").foregroundStyle(app.asrReady ? Color.ready : .caution)
                    Button("选择文件夹") {
                        let panel = NSOpenPanel(); panel.canChooseFiles = false; panel.canChooseDirectories = true
                        if panel.runModal() == .OK, let url = panel.url { app.folder = url }
                    }.disabled(app.phase.busy)
                }
                Text(app.folder.path).font(.caption).foregroundStyle(Color.muted).textSelection(.enabled)
                if !app.asrReady { Text(SpeechFiles.names.joined(separator: "、")).font(.caption) }
            }
            Section("文字翻译") {
                Picker("推理框架", selection: Binding(get: { current }, set: { app.choose($0) })) {
                    ForEach(Engine.allCases, id: \.self) { engine in Text(engine.rawValue).tag(engine) }
                }
                if current != .none {
                    TextField("本机地址", text: Binding(get: { app.client.base }, set: app.editBase)).onSubmit { Task { await app.refresh() } }
                    if current == .ollama {
                        HStack {
                            Button("默认端口 11434") { app.editBase(Engine.ollama.base); Task { await app.refresh() } }
                            Button("项目端口 11439") { app.editBase("http://127.0.0.1:11439"); Task { await app.refresh() } }
                        }
                    }
                    HStack {
                        Picker("模型", selection: $app.client.model) {
                            if !app.models.contains(app.client.model) { Text(app.modelName).tag(app.client.model) }
                            ForEach(app.models) { model in Text(model.name).tag(model) }
                        }.lineLimit(1).truncationMode(.middle)
                        Button("刷新") { Task { await app.refresh() } }.disabled(app.connecting)
                        Button("试译") { Task { await app.refresh(test: true) } }.disabled(app.connecting || app.client.model.id.isEmpty)
                    }
                    if current == .compatible {
                        TextField("模型 ID", text: Binding(get: { app.client.model.id }, set: { app.client.model = Model($0) }))
                    }
                    HStack {
                        if app.connecting { ProgressView().controlSize(.small) }
                        Text(app.modelStatus).font(.caption).foregroundStyle(Color.muted).textSelection(.enabled)
                    }
                    TextField("术语表", text: $app.client.terms, prompt: Text("每行一项，例如 Neo = 尼奥"), axis: .vertical).lineLimit(1...4)
                }
            }.disabled(app.phase.busy)
            Section("字幕与声音") {
                Picker("外观", selection: $app.theme) { ForEach(Theme.allCases, id: \.self) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                LabeledContent("主窗口字号  \(Int(app.fontSize))") { Slider(value: $app.fontSize, in: 15...29, step: 1).frame(width: 220) }
                LabeledContent(String(format: "译文语速  %.2f×", app.speed)) { Slider(value: $app.speed, in: 0.75...1.5, step: 0.05).frame(width: 220) }
                Toggle("在这台 Mac 上保存字幕历史", isOn: $app.keep).disabled(app.phase.busy)
                Toggle("同时保存麦克风或系统录音", isOn: $app.recording).disabled(!app.keep || app.phase.busy)
                Text("只连接回环地址。请确认所选服务在本机推理。录音前请征得参与者同意。视频会话只保留原文件路径与字幕。")
                    .font(.caption).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
            }
        }.formStyle(.grouped)
    }
}

private struct OverlayPreferences: View {
    @Binding var style: OverlaySettings
    private static let families = NSFontManager.shared.availableFontFamilies.sorted { $0.localizedStandardCompare($1) == .orderedAscending }

    var body: some View {
        VStack(spacing: 0) {
            OverlayText(text: "The doors will open in 10 minutes.\n门将在 10 分钟后打开。", style: style)
                .frame(height: 126)
                .background { SignalArt().background(Color.raised) }
                .clipShape(RoundedRectangle(cornerRadius: 12)).padding(.horizontal, 20)
            Form {
                Section {
                    Picker("字体", selection: $style.font) {
                        ForEach(OverlaySettings.fonts, id: \.0) { Text($0.1).tag($0.0) }
                        if !OverlaySettings.fonts.contains(where: { $0.0 == style.font }), !Self.families.contains(style.font) {
                            Text("系统（原字体不可用）").tag(style.font)
                        }
                        Divider()
                        ForEach(Self.families, id: \.self) { family in Text(family).tag(family) }
                    }
                    slider("字号", $style.fontSize, OverlaySettings.fontSizes)
                    ColorPicker("字色", selection: color($style.foreground), supportsOpacity: false)
                    ColorPicker("底色", selection: color($style.background), supportsOpacity: false)
                    slider("背景透明度", $style.transparency, 0...1, percent: true)
                }
                Section {
                    slider("宽度", $style.width, OverlaySettings.widths)
                    slider("高度", $style.height, OverlaySettings.heights)
                }
                HStack {
                    Text("拖动浮窗移动，拖动边缘缩放。移开鼠标或静止 2 秒后隐藏按钮。")
                        .font(.caption).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("恢复默认") { style = OverlaySettings() }
                }
            }.formStyle(.grouped).scrollContentBackground(.hidden)
        }
    }

    private func slider(_ label: String, _ binding: Binding<Double>, _ range: ClosedRange<Double>, percent: Bool = false) -> some View {
        let value = percent ? "\(Int((binding.wrappedValue * 100).rounded()))%" : "\(Int(binding.wrappedValue)) pt"
        let scale = percent ? 100.0 : 1.0
        let rounded = Binding(get: { binding.wrappedValue }, set: { binding.wrappedValue = ($0 * scale).rounded() / scale })
        return LabeledContent(label) {
            Slider(value: rounded, in: range).frame(width: 230)
                .accessibilityLabel(label).accessibilityValue(value)
            Text(value).monospacedDigit().frame(width: 68, alignment: .trailing)
        }
    }

    private func color(_ rgb: Binding<Int>) -> Binding<Color> {
        Binding(get: { Color(rgb: rgb.wrappedValue) }, set: { if let value = $0.rgb { rgb.wrappedValue = value } })
    }
}
