import AVKit
import SwiftUI
import NeoCore

private struct PlayerSurface: NSViewRepresentable {
    let player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .none
        view.player = player
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) { if view.player !== player { view.player = player } }
}

private struct Playback: View {
    let app: Workspace
    let player: AVPlayer
    var clock: PlayerClock { app.clock }
    var body: some View {
        VStack(spacing: 0) {
            if app.isFile {
                ZStack(alignment: .bottom) {
                    PlayerSurface(player: player).background(Color.black)
                    if !app.visible.isEmpty {
                        Text(app.visible).font(.system(size: app.fontSize, weight: .medium)).lineSpacing(4)
                            .multilineTextAlignment(.center).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 7).background(.black.opacity(0.73), in: RoundedRectangle(cornerRadius: 8))
                            .padding(.horizontal, 16).padding(.bottom, 12).allowsHitTesting(false)
                    }
                }.clipShape(RoundedRectangle(cornerRadius: 12))
            }
            HStack(spacing: 13) {
                Tool(clock.playing ? "暂停" : "播放", clock.playing ? "pause.fill" : "play.fill") { clock.toggle() }
                    .keyboardShortcut(.space, modifiers: [])
                Text(Timeline.clock(clock.time))
                Slider(value: Binding(get: { min(clock.time, max(0.01, clock.duration)) }, set: { clock.seek($0) }), in: 0...max(0.01, clock.duration))
                    .accessibilityLabel("播放进度")
                Text(Timeline.clock(clock.duration))
                Tool(clock.muted ? "取消静音" : "静音", clock.muted ? "speaker.slash" : "speaker.wave.2") { clock.toggleMute() }
            }.font(.system(size: 12, design: .monospaced)).foregroundStyle(Color.muted).padding(.vertical, 6)
        }
    }
}

private struct CaptionRow: View {
    let row: Cue
    let pair: Pair
    let app: Workspace
    let wide: Bool
    let selected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                Button {
                    app.clock.seek(row.start); app.clock.player?.play()
                } label: {
                    HStack(spacing: 4) {
                        if app.clock.player != nil { Image(systemName: "play.circle") }
                        Text(Timeline.clock(row.start)).monospacedDigit()
                    }
                }.buttonStyle(.plain).disabled(app.clock.player == nil)
                Text(row.source.title + " → " + pair.destination(for: row.source).title)
                if row.failure != nil { Text("待补译").foregroundStyle(Color.caution) }
                Spacer()
                if !row.translation.isEmpty {
                    Button { app.read(row.translation, in: pair.destination(for: row.source)) } label: {
                        Image(systemName: "speaker.wave.2").frame(width: 26, height: 20).contentShape(Rectangle())
                    }.buttonStyle(.plain).help("朗读译文").accessibilityLabel("朗读译文")
                }
            }.font(.system(size: 12, weight: .medium)).foregroundStyle(selected ? Color.lavender : .muted)
            let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 26)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            layout {
                if app.track != .translated { Text(row.text).frame(maxWidth: .infinity, alignment: .leading) }
                if app.track != .original && (!row.translation.isEmpty || app.track == .translated) {
                    Text(row.translation.isEmpty ? "—" : row.translation).foregroundStyle(Color.lavender).frame(maxWidth: .infinity, alignment: .leading)
                }
            }.font(.system(size: app.fontSize)).lineSpacing(5).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }.padding(.horizontal, 16).padding(.vertical, 12)
            .background(selected ? Color.lavender.opacity(0.09) : .clear, in: RoundedRectangle(cornerRadius: 10))
            .contextMenu {
                Button("复制双语字幕") {
                    NSPasteboard.general.clearContents(); NSPasteboard.general.setString(Track.both.lines(row), forType: .string)
                }
            }
    }
}

private struct Transcript: View {
    @Bindable var app: Workspace
    @State private var query = ""
    let wide: Bool
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text("字幕记录").font(.headline)
                Text("\(app.record?.rows.count ?? 0)").foregroundStyle(Color.muted).monospacedDigit()
                Spacer()
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.muted)
                    TextField("搜索字幕", text: $query).textFieldStyle(.plain).frame(width: 105)
                    if !query.isEmpty { Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain) }
                }.padding(.horizontal, 9).frame(height: 28).background(Color.raised, in: RoundedRectangle(cornerRadius: 7))
                Tool(app.follow ? "停止跟随" : "跟随当前字幕", "arrow.down.to.line", selected: app.follow) { app.follow.toggle() }
            }.padding(.horizontal, 12).padding(.vertical, 5)
            Divider()
            if let item = app.record, !item.rows.isEmpty {
                let entries = query.isEmpty ? item.rows : item.rows.filter { $0.text.localizedCaseInsensitiveContains(query) || $0.translation.localizedCaseInsensitiveContains(query) }
                if entries.isEmpty { Text("没有匹配的字幕").foregroundStyle(Color.muted).frame(maxHeight: .infinity) }
                else {
                    ScrollViewReader { reader in
                        ScrollView {
                            LazyVStack(spacing: 2) {
                                ForEach(entries) { cue in
                                    CaptionRow(row: cue, pair: item.pair, app: app, wide: wide, selected: cue.id == app.current?.id).id(cue.id)
                                }
                            }.padding(6)
                        }
                        .onChange(of: app.current?.id, initial: true) { _, value in
                            if app.follow, query.isEmpty, let value { reader.scrollTo(value, anchor: app.isFile ? .center : .bottom) }
                        }
                        .onChange(of: app.follow) { _, enabled in if enabled, let id = app.current?.id { reader.scrollTo(id, anchor: .center) } }
                    }
                }
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "waveform").font(.system(size: 26))
                    Text(app.phase == .done ? "暂无字幕" : app.isFile ? "正在识别音轨…" : app.isPlayerCapture ? "等待播放器声音…" : "等待语音输入…")
                }.foregroundStyle(Color.muted).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.background(Color.panel, in: RoundedRectangle(cornerRadius: 12))
    }
}

struct Session: View {
    @Bindable var app: Workspace
    @State private var panel: CaptionPanel?
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(app.record?.title ?? "").font(.system(size: 17, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    Text([app.record?.pair.label, app.record?.engine].compactMap{$0}.joined(separator: "   ·   ")).font(.caption).foregroundStyle(Color.muted).lineLimit(1).truncationMode(.middle)
                }
                Spacer()
                TrackPicker(app: app)
                Tool(panel == nil ? "字幕浮窗" : "关闭字幕浮窗", "rectangle.on.rectangle", selected: panel != nil) {
                    if let panel { panel.close() }
                    else {
                        let window = CaptionPanel(app: app) { panel = nil }
                        panel = window
                        window.orderFront(nil)
                    }
                }
                Menu {
                    ForEach(Format.allCases, id: \.self) { format in
                        Menu(format.rawValue.uppercased()) {
                            ForEach(Track.allCases, id: \.self) { track in Button(track.rawValue) { app.export(format, track: track) } }
                        }
                    }
                } label: { Label("导出", systemImage: "square.and.arrow.up") }.fixedSize().disabled(app.record?.rows.isEmpty != false)
            }
            GeometryReader { geo in
                if let player = app.clock.player, app.isFile, geo.size.width > 865 {
                    HStack(spacing: 16) {
                        Playback(app: app, player: player).frame(width: geo.size.width * 0.57)
                        Transcript(app: app, wide: false)
                    }
                } else {
                    VStack(spacing: 8) {
                        if let player = app.clock.player {
                            Playback(app: app, player: player).frame(height: app.isFile ? geo.size.height * 0.53 : 44)
                        }
                        Transcript(app: app, wide: geo.size.width > 865)
                    }
                }
            }
            HStack(spacing: 10) {
                if app.phase == .live {
                    HStack(spacing: 3) {
                        ForEach(0..<10) { index in Capsule().fill(Double(index)/10 < app.meter ? Color.ready : .border).frame(width: 4, height: 14) }
                    }.accessibilityLabel("输入音量")
                } else if app.phase.busy && app.phase != .paused {
                    if app.phase == .reading { ProgressView(value: app.progress).frame(width: 85) }
                    else { ProgressView().controlSize(.small) }
                }
                Text(app.phase == .done && app.isFile ? "字幕记录" : app.phase.rawValue).foregroundStyle(Color.muted)
                if app.pending > 0 { Text("待译 \(app.pending)").foregroundStyle(Color.muted) }
                Spacer()
                if !app.isFile && app.phase.busy && app.client.engine != .none {
                    Tool("自动朗读译文，建议戴耳机", app.speak ? "speaker.wave.2.fill" : "speaker.slash", selected: app.speak) { app.speak.toggle() }
                }
                if app.phase == .live || app.phase == .paused {
                    Button { app.pause() } label: { Label(app.phase == .paused ? "继续" : "暂停", systemImage: app.phase == .paused ? "play" : "pause") }.buttonStyle(ActionStyle())
                }
                if app.phase.busy {
                    Button(app.phase == .translating ? "停止翻译" : app.isFile ? "停止生成" : app.isPlayerCapture ? "停止字幕" : "结束同传") { app.finish() }.buttonStyle(ActionStyle(primary: true))
                } else {
                    if app.record?.rows.contains(where: { $0.translation.isEmpty }) == true && app.client.engine != .none {
                        Button("补译缺失字幕") { app.retry() }.buttonStyle(ActionStyle())
                    }
                    Button("查看历史") { app.leave(.history) }.buttonStyle(ActionStyle())
                    Button("新会话") { app.leave(.start) }.buttonStyle(ActionStyle(primary: true))
                }
            }.frame(height: 42)
        }.padding(.horizontal, 24).padding(.bottom, 14)
            .onChange(of: app.settings) { _, editing in
                // Keep the settings sheet reachable even when a large panel covers the main window.
                guard let panel else { return }
                if editing, let main = NSApp.mainWindow, panel.frame.intersects(main.frame) {
                    panel.level = .normal
                    panel.order(.below, relativeTo: main.windowNumber)
                } else if !editing {
                    panel.level = .floating
                    panel.orderFront(nil)
                }
            }
            .onDisappear { panel?.close() }
    }
}
