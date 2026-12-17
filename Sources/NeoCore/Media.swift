import AVFoundation
import Foundation

public struct AudioChunk: Sendable {
    public let samples: [Float]
    public let position: Double?
    public init(_ samples: [Float], position: Double? = nil) { self.samples = samples; self.position = position }
    public static var format: [String: Any] { [
        AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
        AVLinearPCMBitDepthKey: 32, AVLinearPCMIsFloatKey: true,
        AVLinearPCMIsNonInterleaved: false, AVLinearPCMIsBigEndianKey: false
    ] }
    public init(_ buffer: CMSampleBuffer, timed: Bool) throws {
        guard let stream = buffer.formatDescription?.audioStreamBasicDescription,
              stream.mFormatID == kAudioFormatLinearPCM, stream.mChannelsPerFrame == 1,
              stream.mSampleRate == 16000, stream.mBitsPerChannel == 32,
              stream.mFormatFlags & kAudioFormatFlagIsFloat != 0,
              let block = CMSampleBufferGetDataBuffer(buffer) else { throw Notice("音频格式不兼容，需要 16 kHz 单声道 PCM。") }
        let n = CMBlockBufferGetDataLength(block) / 4
        var data = [Float](repeating: 0, count: n)
        guard n > 0, data.withUnsafeMutableBytes({
            CMBlockBufferCopyDataBytes(block, atOffset: 0, dataLength: n * 4, destination: $0.baseAddress!)
        }) == noErr else { throw Notice("未能读取音频。") }
        self.init(data, position: timed ? buffer.presentationTimeStamp.seconds : nil)
    }
}

public enum Input: Sendable {
    case file(URL), capture(AsyncThrowingStream<AudioChunk, Error>)
}
public enum Update: Sendable {
    case ready, speech(Cue), progress(Double), meter(Double)
}

public struct Recognition: Sendable {
    public let folder: URL
    public let pair: Pair
    public init(folder: URL, pair: Pair) { self.folder = folder; self.pair = pair }

    public func run(_ source: Input, recording: URL? = nil, receive: @Sendable (Update) async throws -> Void) async throws {
        let decoder = try Decoder(folder: folder, pair: pair)
        try Task.checkCancellation()
        try await receive(.ready)
        switch source {
        case .capture(let stream):
            let file = try recording.map { try AVAudioFile(forWriting: $0, settings: AudioChunk.format) }
            var ticks = 0
            for try await packet in stream {
                try Task.checkCancellation()
                if let file, !packet.samples.isEmpty {
                    let count = AVAudioFrameCount(packet.samples.count)
                    guard let pcm = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count),
                          let channel = pcm.floatChannelData?[0] else { throw Notice("无法创建录音文件。") }
                    pcm.frameLength = count
                    packet.samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: $0.count) }
                    try file.write(from: pcm)
                }
                ticks += packet.samples.count
                if ticks >= 1600 {
                    ticks = 0
                    let peak = packet.samples.reduce(Float(0)) { max($0, abs($1)) }
                    try await receive(.meter(min(1, Double(peak) * 4)))
                }
                for cue in try decoder.push(packet.samples) { try await receive(.speech(cue)) }
            }
        case .file(let url):
            guard url.isFileURL else { throw Notice("只接受本地媒体文件。") }
            let asset = AVURLAsset(url: url)
            let duration = try await asset.load(.duration).seconds
            guard let track = try await asset.loadTracks(withMediaType: .audio).first else { throw Notice("这个文件没有音轨。") }
            let reader = try AVAssetReader(asset: asset)
            let output = AVAssetReaderTrackOutput(track: track, outputSettings: AudioChunk.format)
            output.alwaysCopiesSampleData = false
            guard reader.canAdd(output) else { throw Notice("无法解码该音轨。") }
            reader.add(output)
            guard reader.startReading() else { throw reader.error ?? Notice("无法读取媒体文件。") }
            defer { if reader.status == .reading { reader.cancelReading() } }
            var sample: Int64 = 0
            var lastProgress = -1.0
            while let chunk = try autoreleasepool(invoking: { try output.copyNextSampleBuffer().map { try AudioChunk($0, timed: true) } }) {
                try Task.checkCancellation()
                // Preserve leading offsets, edit-list gaps and trims without retaining the movie in RAM.
                let time = chunk.position ?? 0
                let expected = time.isFinite && abs(time) < 864000 ? Int64((time * 16000).rounded()) : sample
                while expected > sample {
                    try Task.checkCancellation()
                    let span = Int(min(16000, expected - sample))
                    for cue in try decoder.push([Float](repeating: 0, count: span)) { try await receive(.speech(cue)) }
                    sample += Int64(span)
                }
                let trim = min(chunk.samples.count, Int(max(0, sample - expected)))
                if trim < chunk.samples.count {
                    let frames = trim == 0 ? chunk.samples : Array(chunk.samples.dropFirst(trim))
                    for cue in try decoder.push(frames) { try await receive(.speech(cue)) }
                    sample += Int64(frames.count)
                }
                let progress = duration.isFinite && duration > 0 ? min(1, Double(sample) / 16000 / duration) : 0
                if progress - lastProgress > 0.01 { lastProgress = progress; try await receive(.progress(progress)) }
            }
            if reader.status == .failed { throw reader.error ?? Notice("读取媒体文件失败。") }
        }
        try Task.checkCancellation()
        for cue in try decoder.push([]) { try await receive(.speech(cue)) }
        try await receive(.progress(1))
    }
}
