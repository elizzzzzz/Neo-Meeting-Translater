import SwiftUI
import NeoCore

struct Preferences: View {
    @Bindable var app: Workspace
    private var current: Engine { app.client.engine }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("本地设置").font(.title2.weight(.semibold))
                Spacer()
                Button("完成") { app.settings = false }.buttonStyle(ActionStyle(primary: true, height: 32)).keyboardShortcut(.defaultAction)
            }.padding(20)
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
                    LabeledContent("字幕字号  \(Int(app.fontSize))") { Slider(value: $app.fontSize, in: 15...29, step: 1).frame(width: 220) }
                    LabeledContent(String(format: "译文语速  %.2f×", app.speed)) { Slider(value: $app.speed, in: 0.75...1.5, step: 0.05).frame(width: 220) }
                    Toggle("在这台 Mac 上保存字幕历史", isOn: $app.keep).disabled(app.phase.busy)
                    Toggle("同时保存麦克风或系统录音", isOn: $app.recording).disabled(!app.keep || app.phase.busy)
                    Text("只连接回环地址。请确认所选服务在本机推理。录音前请征得参与者同意。视频会话只保留原文件路径与字幕。")
                        .font(.caption).foregroundStyle(Color.muted).fixedSize(horizontal: false, vertical: true)
                }
            }.formStyle(.grouped)
        }.frame(width: 558, height: 620).background(Color.canvas).foregroundStyle(Color.ink).tint(Color.lavender).onExitCommand { app.settings = false }
    }
}
