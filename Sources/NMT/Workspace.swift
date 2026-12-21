import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import NeoCore

enum Page { case start, session, history }
enum Phase: String {
    case idle = "准备开始", opening = "正在准备", live = "正在听译", paused = "暂停采集", reading = "生成字幕", translating = "正在翻译", done = "会话结束"
    var busy: Bool { self != .idle && self != .done }
}

enum Theme: String, CaseIterable {
    case dark = "深色", light = "浅色", auto = "跟随系统"
    var scheme: ColorScheme? { switch self { case .auto: nil; case .dark: .dark; case .light: .light } }
}

enum MovieSource: String, CaseIterable {
    case file = "本机文件"
    case currentPlayer = "当前播放器"

    var icon: String {
        switch self {
        case .file: "folder"
        case .currentPlayer: "play.rectangle"
        }
    }
}

@MainActor @Observable final class PlayerClock {
    var player: AVPlayer?
    var time = 0.0
    var duration = 0.0
    var active: Cue?
    var muted = false
    var playing = false
    private var token: Any?
    private var timeline: (@MainActor @Sendable () -> [Cue])?
    func load(_ url: URL, record: @escaping @MainActor @Sendable () -> [Cue]) {
        clear()
        let player = AVPlayer(url: url)
        self.player = player
        timeline = record
        token = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] tick in
            MainActor.assumeIsolated {
                guard let self, let current = self.player else { return }
                if let length = current.currentItem?.duration.seconds, length.isFinite { self.duration = length }
                self.time = tick.seconds.isFinite ? tick.seconds : 0
                self.playing = current.rate > 0
                let row = Timeline.active(record(), at: self.time)
                if row != self.active { self.active = row }
            }
        }
    }
    func clear() {
        player?.pause()
        if let token { player?.removeTimeObserver(token) }
        muted = false; player = nil; token = nil; timeline = nil; active = nil; duration = 0; time = 0; playing = false
    }
    func seek(_ position: Double) {
        time = position
        active = Timeline.active(timeline?() ?? [], at: position)
        player?.seek(to: CMTime(seconds: position, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
    func toggleMute() { muted.toggle(); player?.isMuted = muted }
    func toggle() {
        if player?.rate != 0 { player?.pause() }
        else {
            if duration > 0 && time >= duration - 0.1 { seek(0) }
            player?.play()
        }
        playing = player?.rate != 0
    }
}

@MainActor @Observable final class Workspace {
    var page = Page.start
    var phase = Phase.idle
    var pair = Pair(.en, .zh, .listen) { didSet { persist(pair, key: "pair") } }
    var systemAudio = false { didSet { defaults.set(systemAudio, forKey: "systemAudio") } }
    var movieSource = MovieSource.file { didSet { defaults.set(movieSource.rawValue, forKey: "movieSource") } }
    var recording = false { didSet { defaults.set(recording, forKey: "recording") } }
    var keep = true { didSet { defaults.set(keep, forKey: "keep") } }
    var theme = Theme.auto { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    var speed: Double = 1 { didSet { defaults.set(speed, forKey: "speed") } }
    var fontSize: Double = 19 { didSet { defaults.set(fontSize, forKey: "fontSize") } }
    var overlay = OverlaySettings() { didSet { persist(overlay, key: "subtitleOverlay") } }
    var settingsTab = SettingsTab.general
    var folder = SpeechFiles.directory { didSet { defaults.set(folder.path, forKey: "folder") } }
    var client = Translator(engine: .magnitude) { didSet { persist(client, key: "client") } }
    var models: [Model] = []
    var connecting = false
    var modelStatus = "正在检查本机服务"
    var message: String?
    var settings = false
    var track = Track.both
    var speak = false { didSet { if !speak { voice.stopSpeaking(at: .immediate) } } }
    var meter = 0.0
    var progress = 0.0
    var record: Record?
    var history: [Record] = []
    var follow = true
    var asrReady: Bool { SpeechFiles.available(folder) }
    var current: Cue? {
        if clock.player != nil { return clock.active }
        if phase == .done { return record?.rows.last }
        return liveCaption
    }
    var visible: String { current.map { track.lines($0) } ?? "" }
    var modelName: String { client.engine == .none ? "仅转写" : (client.model.name.isEmpty ? "未选择模型" : client.model.name) }
    var isFile: Bool { record?.pair.mode == .movie && record?.media != nil }
    var isPlayerCapture: Bool { record?.pair.mode == .movie && record?.media == nil }
    var failed: Int { record?.rows.lazy.filter { $0.failure != nil }.count ?? 0 }
    var pending = 0
    let clock = PlayerClock()
    private let defaults = UserDefaults.standard
    private let capture = Capture()
    private let store = Archive()
    private let voice = AVSpeechSynthesizer()
    private var job: Task<Void, Never>?
    private var translator: Task<Void, Never>?
    private var refreshID = UUID()
    private var sessionID = UUID()
    private var blocked: String?
    private var checkpoint = Date.distantPast
    private var didConnect = false
    private var autoSave = false
    private var playerStarted = false
    private var liveCaption: Cue?
    private var liveCaptionTask: Task<Void, Never>?
    private var savedAudio: URL?
    private var queue = TranslationQueue()
    private var translating = false

    init() {
        if let data = defaults.data(forKey: "pair"), let value = try? JSONDecoder().decode(Pair.self, from: data) { pair = value }
        if let data = defaults.data(forKey: "client"), let value = try? JSONDecoder().decode(Translator.self, from: data) { client = value }
        if let path = defaults.string(forKey: "folder") { folder = URL(filePath: path) }
        systemAudio = defaults.bool(forKey: "systemAudio")
        movieSource = MovieSource(rawValue: defaults.string(forKey: "movieSource") ?? "") ?? .file
        recording = defaults.bool(forKey: "recording")
        keep = defaults.object(forKey: "keep") as? Bool ?? true
        theme = Theme(rawValue: defaults.string(forKey: "theme") ?? "") ?? .auto
        speed = defaults.object(forKey: "speed") as? Double ?? 1
        fontSize = defaults.object(forKey: "fontSize") as? Double ?? 19
        overlay = OverlaySettings.restore(defaults.data(forKey: "subtitleOverlay"))
    }
    private func persist<T: Encodable>(_ value: T, key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
    func firstConnection() async {
        guard !didConnect else { return }
        didConnect = true
        let newProfile = defaults.data(forKey: "client") == nil
        await refresh()
        guard newProfile, client.engine == .magnitude, client.model.id.isEmpty else { return }
        for address in ["http://127.0.0.1:11439", Engine.ollama.base] {
            let local = Translator(engine: .ollama, base: address)
            if let model = try? await local.models().first, client.engine == .magnitude, client.model.id.isEmpty {
                client = local; client.model = model; await refresh(); return
            }
        }
    }
    func choose(_ engine: Engine) {
        refreshID = UUID(); models = []
        client = Translator(engine: engine, base: defaults.string(forKey: "base-" + engine.rawValue), terms: client.terms)
        Task { await refresh() }
    }
    func editBase(_ address: String) {
        guard !phase.busy else { return }
        refreshID = UUID(); connecting = false; client.base = address
        models = []; client.model = Model(""); modelStatus = "请刷新模型列表"
    }
    func refresh(test: Bool = false) async {
        let id = UUID(), config = client
        refreshID = id; connecting = true; modelStatus = test ? "正在测试翻译…" : "正在读取模型…"
        defer { if id == refreshID { connecting = false } }
        if config.engine == .none { models = []; modelStatus = "仅识别原文"; return }
        do {
            if test {
                let value = try await config.translate("The meeting begins at nine.", to: .zh)
                if id == refreshID && config == client { modelStatus = "测试译文 · " + value }
            } else {
                let found = try await config.models()
                guard id == refreshID, client.base == config.base, client.engine == config.engine else { return }
                defaults.set(config.base, forKey: "base-" + config.engine.rawValue)
                models = found
                if let selected = found.first(where: { $0.id == config.model.id }) { client.model = selected }
                else if config.engine != .compatible || config.model.id.isEmpty { client.model = found.first ?? Model("") }
                modelStatus = found.isEmpty ? "没有发现本地文字模型" : "已连接 · \(found.count) 个本地模型"
            }
        } catch {
            guard id == refreshID else { return }
            if !test { models = [] }
            modelStatus = "连接未完成 · " + error.localizedDescription
        }
    }
    func selectMode(_ mode: Mode) {
        pair.mode = mode
        if mode == .talk && !Language.spoken.contains(pair.to) { pair.to = pair.from == .zh ? .en : .zh }
    }
    func start() {
        guard !phase.busy else { return }
        if !asrReady || (client.engine != .none && client.model.id.isEmpty) { settings = true; return }
        var file: URL?
        if pair.mode == .movie && movieSource == .file {
            let panel = NSOpenPanel(); panel.allowedContentTypes = [.movie, .audio]; panel.allowsMultipleSelection = false
            guard panel.runModal() == .OK, let choice = panel.url else { return }
            file = choice
        }
        begin(file: file)
    }
    func begin(file: URL?) {
        reset()
        let id = sessionID
        let useSystem = pair.mode != .talk && (pair.mode == .movie ? movieSource == .currentPlayer : systemAudio)
        let title: String
        if let file {
            title = file.lastPathComponent
        } else if pair.mode == .movie && movieSource == .currentPlayer {
            title = "视频字幕 · 当前播放器"
        } else {
            title = pair.mode.rawValue + " · " + (useSystem ? "系统音频" : "麦克风")
        }
        let new = Record(pair: pair, title: title, media: file, engine: modelName)
        autoSave = keep
        record = new; page = .session; phase = .opening
        if let file { attach(file) }
        if file == nil && recording && keep { savedAudio = store.audio(new.id) }
        let task = Recognition(folder: folder, pair: pair)
        job = Task {
            defer { if id == sessionID { capture.stop(); meter = 0; job = nil; checkFinished() } }
            do {
                if savedAudio != nil { try store.prepare() }
                let source: Input
                if let file { source = .file(file) } else { source = try await capture.start(system: useSystem) }
                try Task.checkCancellation()
                try await task.run(source, recording: savedAudio) { [weak self] update in
                    try Task.checkCancellation()
                    try await self?.accept(update, id: id)
                }
            } catch is CancellationError { }
            catch { if id == sessionID { message = error.localizedDescription } }
        }
    }
    private func accept(_ update: Update, id: UUID) throws {
        guard id == sessionID else { throw CancellationError() }
        switch update {
        case .ready: phase = isFile ? .reading : .live
        case .meter(let level): meter = level
        case .progress(let value): progress = value
        case .speech(var cue):
            cue.failure = blocked
            let index = record?.rows.count ?? 0
            record?.rows.append(cue)
            if isFile, cue.start <= clock.time, clock.time < cue.end { clock.active = cue }
            if !isFile { showLiveCaption(cue) }
            if client.engine != .none && blocked == nil { enqueue(index) }
            else { startPlayback() }
            if Date.now.timeIntervalSince(checkpoint) > 10 { save() }
        }
    }
    private func enqueue(_ index: Int) {
        queue.insert(index); pending = queue.count + (translating ? 1 : 0)
        guard translator == nil else { return }
        let id = sessionID, engine = client
        translator = Task {
            defer { if id == sessionID { translator = nil; checkFinished() } }
            while id == sessionID, !Task.isCancelled,
                  let i = queue.next(record?.rows ?? [], playingAt: clock.player == nil ? nil : clock.time),
                  let row = record?.rows[i], let pair = record?.pair {
                translating = true
                let target = pair.destination(for: row.source)
                do {
                    let translated = try await engine.translate(row.text, to: target)
                    guard id == sessionID && !Task.isCancelled else { return }
                    record?.rows[i].translation = translated; record?.rows[i].failure = nil
                    if !isFile, liveCaption?.id == row.id, let updated = record?.rows[i] { showLiveCaption(updated) }
                    if speak && phase == .live { read(translated, in: target) }
                } catch {
                    guard id == sessionID && !Task.isCancelled else { return }
                    blocked = error.localizedDescription
                    record?.rows[i].failure = blocked
                    for j in queue.drain() { record?.rows[j].failure = blocked }
                    message = "翻译中断，已保留原文。\(error.localizedDescription)"
                }
                translating = false; pending = queue.count
                if Date.now.timeIntervalSince(checkpoint) > 10 { save() }
                startPlayback()
                if let current = clock.active, row.id == current.id { clock.active = record?.rows[i] }
            }
        }
    }
    private func startPlayback() {
        guard isFile && !playerStarted, let player = clock.player else { return }
        playerStarted = true
        if player.currentTime().seconds < 0.1 { player.play() }
    }

    private func showLiveCaption(_ cue: Cue) {
        liveCaption = cue
        liveCaptionTask?.cancel()
        let id = cue.id
        liveCaptionTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2)) } catch { return }
            guard !Task.isCancelled, let self, self.liveCaption?.id == id else { return }
            self.liveCaption = nil
            self.liveCaptionTask = nil
        }
    }
    func retry() {
        guard !phase.busy, let item = record, client.engine != .none, !client.model.id.isEmpty else { return }
        message = nil; blocked = nil; playerStarted = true; autoSave = keep
        for i in item.rows.indices where item.rows[i].translation.isEmpty {
            phase = .translating; enqueue(i)
        }
    }
    private func checkFinished() {
        guard job == nil else { return }
        guard translator == nil else { phase = .translating; return }
        phase = .done
        if record?.rows.isEmpty == true {
            if let savedAudio { try? FileManager.default.removeItem(at: savedAudio) }
            if message == nil { message = "没有检测到语音，请检查输入来源和音量。" }
        } else { save() }
        if let savedAudio, FileManager.default.fileExists(atPath: savedAudio.path) { attach(savedAudio) }
    }
    func pause() {
        let paused = phase == .live
        capture.pause(paused); phase = paused ? .paused : .live; meter = 0
        if paused { voice.stopSpeaking(at: .immediate) }
    }
    func finish() {
        if phase == .live || phase == .paused {
            capture.stop(); phase = .translating
        } else {
            job?.cancel(); translator?.cancel(); capture.stop()
            sessionID = UUID(); job = nil; translator = nil; queue = TranslationQueue(); translating = false; pending = 0
            checkFinished()
        }
        speak = false
    }
    func save() {
        guard let record, autoSave && !record.rows.isEmpty else { return }
        checkpoint = .now
        do { try store.save(record) } catch { message = "无法保存历史。" + error.localizedDescription }
    }
    func leave(_ target: Page) {
        if phase.busy { finish() }
        if record?.rows.isEmpty == true, let savedAudio { try? FileManager.default.removeItem(at: savedAudio) }
        save(); reset(); page = target
        if target == .history { reloadHistory() }
    }
    private func reset() {
        sessionID = UUID(); job?.cancel(); translator?.cancel(); capture.stop()
        job = nil; translator = nil; liveCaptionTask?.cancel(); liveCaptionTask = nil; liveCaption = nil
        clock.clear(); blocked = nil; savedAudio = nil
        record = nil; autoSave = false; playerStarted = false; queue = TranslationQueue(); translating = false; pending = 0
        checkpoint = .distantPast; follow = true; message = nil; phase = .idle; meter = 0; progress = 0; speak = false
    }
    func reloadHistory() {
        do { history = try store.load() } catch { message = error.localizedDescription }
    }
    func remove(_ item: Record) {
        do { try store.remove(item.id); reloadHistory() } catch { message = error.localizedDescription }
    }
    private func attach(_ url: URL) {
        clock.load(url) { [weak self] in self?.record?.rows ?? [] }
    }
    func review(_ item: Record) {
        reset(); record = item; page = .session; phase = .done; playerStarted = true
        let url = item.media ?? store.audio(item.id)
        if FileManager.default.fileExists(atPath: url.path) { attach(url) }
        else if item.media != nil { message = "原文件已移动，仍可查看和导出字幕。" }
    }
    func read(_ text: String, in language: Language) {
        guard !text.isEmpty else { return }
        let line = AVSpeechUtterance(string: text)
        line.voice = AVSpeechSynthesisVoice(language: language.voice)
        line.rate = AVSpeechUtteranceDefaultSpeechRate * Float(speed)
        voice.speak(line)
    }
    func export(_ format: Format, track: Track) {
        guard let record else { return }
        let content = Timeline.export(record.rows, format: format, track: track)
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, content != "WEBVTT\n\n" else { message = "所选字幕轨还没有内容。"; return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "NMT-\(track.rawValue).\(format.rawValue)"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try content.write(to: url, atomically: true, encoding: .utf8) } catch { message = error.localizedDescription }
    }
}
