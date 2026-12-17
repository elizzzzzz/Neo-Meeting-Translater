import Foundation
import Testing
@testable import NeoCore

@Test func oppositeLanguage() {
    let dialog = Pair(.zh, .ja, .talk)
    #expect(dialog.destination(for: .zh) == .ja)
    #expect(dialog.destination(for: .ja) == .zh)
    #expect(Pair(.zh, .ja, .listen).destination(for: .ja) == .ja)
}

@Test func cueBoundaries() {
    let rows = [Cue("A", source: .en, start: 1, end: 2), Cue("B", source: .en, start: 3, end: 5)]
    #expect(Timeline.active(rows, at: 0.999) == nil)
    #expect(Timeline.active(rows, at: 1)?.text == "A")
    #expect(Timeline.active(rows, at: 2) == nil)
    #expect(Timeline.active(rows, at: 4.999)?.text == "B")
    #expect(Timeline.active([], at: 7) == nil)
    #expect(Timeline.active(rows, at: 5) == nil)
}

@Test func exports() {
    let a = Cue("A & B < C", source: .en, start: 3599.9997, end: 3604.1)
    let b = Cue("Hello", source: .en, start: 3602.62, end: 3604, translation: "你好")
    let srt = Timeline.export([a,b], format: .srt, track: .translated)
    #expect(srt == "1\n01:00:02,620 --> 01:00:04,000\n你好\n\n")
    let vtt = Timeline.export([a,b], format: .vtt, track: .both)
    #expect(vtt.hasPrefix("WEBVTT\n\n01:00:00.000 --> 01:00:02.620\nA &amp; B &lt; C"))
    #expect(vtt.contains("Hello\n你好"))
    let txt = Timeline.export([a,b], format: .txt, track: .original)
    #expect(!txt.contains("你好"))
    #expect(txt.contains("Hello"))
}

@Test func localModelEndpoints() throws {
    #expect(try Translator(engine: .magnitude).endpoint("chat/completions").absoluteString == "http://127.0.0.1:10100/inference/v1/chat/completions")
    #expect(try Translator(engine: .ollama, base: "http://localhost:11434/").endpoint("api/chat").absoluteString == "http://127.0.0.1:11434/api/chat")
    for invalid in ["https://example.org/v1", "http://localhost.test:1234", "http://user@localhost:80", "http://127.0.0.1:88/v1?server=x", "http://192.168.0.1:80"] {
        #expect(throws: Notice.self) { try Translator(engine: .compatible, base: invalid).endpoint("models") }
    }
    #expect(!Translator.localID("large:cloud", engine: .ollama))
    #expect(Translator.localID("hf:owner/repo/model.gguf", engine: .magnitude))
    #expect(!Translator.localID("remote/vendor", engine: .magnitude))
}

@Test func privateArchive() throws {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    let store = Archive(directory: folder.appending(path: "sessions"))
    try store.prepare()
    let source = folder.appending(path: "original.mp4")
    try Data([3,4,5]).write(to: source)
    var item = Record(pair: Pair(.en, .zh, .movie), title: "Test", media: source, engine: "Local")
    try store.save(item)
    #expect(try store.load().isEmpty)
    item.rows = [Cue("Hello", source: .en, start: 1, end: 2)]
    try store.save(item)
    item.rows[0].translation = "你好"
    try store.save(item)
    let loaded = try store.load()
    #expect(loaded.count == 1)
    #expect(loaded[0].matches("hELLo"))
    #expect(loaded[0].matches("你好"))
    try Data([2]).write(to: store.audio(item.id))
    try store.remove(item.id)
    #expect(!FileManager.default.fileExists(atPath: store.audio(item.id).path))
    #expect(try Data(contentsOf: source) == Data([3,4,5]))
    #expect(try store.load().isEmpty)
}

@Test func playbackTranslationPriority() {
    var queue = TranslationQueue()
    let rows = (0..<10000).map { i in Cue("row", source: .en, start: Double(i)*3, end: Double(i)*3+2) }
    for i in rows.indices { queue.insert(i) }
    queue.insert(8000)
    #expect(queue.count == rows.count)
    #expect(queue.next(rows, playingAt: 24001) == 8000)
    #expect(queue.next(rows, playingAt: 24002) == 8001)
    #expect(queue.next(rows, playingAt: 24002) == 8002)
    #expect(queue.next(rows, playingAt: 24002) == 8003)
    #expect(queue.next(rows, playingAt: 24002) == 8004)
    #expect(queue.next(rows, playingAt: 24002) == 0)
    #expect(queue.next(rows, playingAt: 1500) == 500)
    #expect(queue.next(rows, playingAt: nil) == 1)
    #expect(queue.drain().count == rows.count - 8)
    #expect(queue.next(rows, playingAt: 0) == nil)
}

@Test func magnitudeBackoff() {
    let engine = Translator(engine: .magnitude)
    #expect(engine.retryDelay(status: 409, retries: 0) == .seconds(2))
    #expect(engine.retryDelay(status: 503, retries: 1) == .seconds(5))
    #expect(engine.retryDelay(status: 409, retries: 2) == nil)
    #expect(engine.retryDelay(status: 400, retries: 0) == nil)
    #expect(Translator(engine: .ollama).retryDelay(status: 409, retries: 0) == nil)
}
