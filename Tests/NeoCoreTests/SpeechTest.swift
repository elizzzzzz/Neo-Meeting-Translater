import Testing
import Foundation
import AVFoundation
@testable import NeoCore
@Test(.enabled(if: SpeechFiles.available(SpeechFiles.directory))) func silence() throws {
    guard SpeechFiles.available(SpeechFiles.directory) else { return }
    let decoder = try Decoder(folder: SpeechFiles.directory, pair: Pair(.en, .zh, .listen))
    #expect(try decoder.push([Float](repeating: 0, count: 32000)).isEmpty)
    #expect(try decoder.push([]).isEmpty)
}
private actor Collector {
    var rows: [Cue] = []
    func update(_ event: Update) { if case .speech(let cue) = event { rows.append(cue) } }
}
@Test(.enabled(if: ProcessInfo.processInfo.environment["NEO_TEST_MOVIE"] != nil)) func movie() async throws {
    guard let path = ProcessInfo.processInfo.environment["NEO_TEST_MOVIE"] else { return }
    let consumer = Collector()
    let job = Recognition(folder: SpeechFiles.directory, pair: Pair(.en, .zh, .movie))
    try await job.run(.file(URL(filePath: path))) { await consumer.update($0) }
    var rows = await consumer.rows
    let first = try #require(rows.first)
    print(rows)
    #expect(first.start > 0.25 && first.start < 1.8)
    #expect(first.text.lowercased().contains("doors"))
    if let url = ProcessInfo.processInfo.environment["NEO_TEST_OLLAMA"] {
        var client = Translator(engine: .ollama, base: url)
        client.model = try #require(try await client.models().first { $0.id == "qwen2.5:3b" })
        for i in rows.indices { rows[i].translation = try await client.translate(rows[i].text, to: .zh) }
        let srt = Timeline.export(rows, format: .srt, track: .both)
        print(srt)
        #expect(srt.contains("分钟"))
    }
}

@Test(.enabled(if: ProcessInfo.processInfo.environment["NEO_TEST_MAGNITUDE"] != nil))
func magnitudeLocal() async throws {
    var client = Translator(engine: .magnitude)
    let installed = try await client.models()
    print("Magnitude", installed.map(\.name))
    let name = try #require(ProcessInfo.processInfo.environment["NEO_TEST_MAGNITUDE"])
    client.model = try #require(installed.first { $0.name.localizedCaseInsensitiveContains(name) })
    let result = try await client.translate("The doors will open in ten minutes.", to: .zh)
    print("Magnitude translation", result)
    #expect(result.contains("分钟"))
    if let movie = ProcessInfo.processInfo.environment["NEO_TEST_MOVIE"] {
        let consumer = Collector()
        try await Recognition(folder: SpeechFiles.directory, pair: Pair(.en, .zh, .movie)).run(.file(URL(filePath: movie))) { await consumer.update($0) }
        let rows = await consumer.rows
        #expect(rows.count == 2)
        for row in rows {
            let output = try await client.translate(row.text, to: .zh)
            print("Gemma", row.start, output)
            #expect(!output.isEmpty && output != row.text)
        }
    }
}

@Test(.enabled(if: SpeechFiles.available(SpeechFiles.directory)))
func liveArchiveAndPause() async throws {
    let url = URL.temporaryDirectory.appending(path: UUID().uuidString + ".caf")
    defer { try? FileManager.default.removeItem(at: url) }
    let stream = AsyncThrowingStream<AudioChunk, Error> { channel in
        channel.yield(AudioChunk([Float](repeating: 0, count: 16000)))
        channel.yield(AudioChunk([]))
        channel.yield(AudioChunk([Float](repeating: 0, count: 8000)))
        channel.finish()
    }
    let job = Recognition(folder: SpeechFiles.directory, pair: Pair(.en, .zh, .talk))
    let collector = Collector()
    try await job.run(.capture(stream), recording: url) { await collector.update($0) }
    #expect(await collector.rows.isEmpty)
    #expect(try AVAudioFile(forReading: url).length == 24000)
}

@Test func negotiatedStereoCapture() throws {
    let pcm = CapturePCM()
    for rate in [48_000.0, 44_100.0] {
        let format = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: rate, channels: 2, interleaved: true))
        let size = AVAudioFrameCount(rate / 100)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size))
        buffer.frameLength = size
        let data = try #require(buffer.int16ChannelData)
        for i in 0..<Int(size) { data[0][2*i] = 0; data[0][2*i+1] = 16_384 }
        var output: [Float] = []
        for _ in 0..<100 {
            if let chunk = try pcm.convert(buffer) { output += chunk.samples }
        }
        #expect((15900...16000).contains(output.count))
        #expect(output.last.map { $0 > 0.1 && $0 < 0.45 } == true)
    }
}

@Test func incompatibleSpeechModel() throws {
    let directory = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: directory) }
    for name in SpeechFiles.names { try Data([1, 2, 3]).write(to: directory.appending(path: name)) }
    #expect(throws: Notice.self) { try SpeechFiles.validate(directory) }
}
