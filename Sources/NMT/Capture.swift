import AVFoundation
import ScreenCaptureKit
import NeoCore

// AVFoundation and ScreenCaptureKit use the same serial callback queue. The only
// state touched by both that queue and the UI is protected by the lock.
private final class AudioSink: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, SCStreamOutput, SCStreamDelegate, @unchecked Sendable {
    let queue = DispatchQueue(label: "nmt.input", qos: .userInitiated)
    let channel: AsyncThrowingStream<AudioChunk, Error>.Continuation
    private let lock = NSLock()
    private let pcm = CapturePCM()
    private var paused = false
    init(_ channel: AsyncThrowingStream<AudioChunk, Error>.Continuation) { self.channel = channel }
    func pause(_ value: Bool) {
        lock.withLock {
            paused = value
            if value { channel.yield(AudioChunk([])) }
        }
    }
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        send(sampleBuffer)
    }
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        if type == .audio { send(sampleBuffer) }
    }
    func stream(_ stream: SCStream, didStopWithError error: Error) { channel.finish(throwing: error) }
    private func send(_ buffer: CMSampleBuffer) {
        guard buffer.isValid, buffer.numSamples > 0 else { return }
        do {
            guard let chunk = try pcm.decode(buffer) else { return }
            lock.withLock {
                if !paused, case .dropped = channel.yield(chunk) {
                    channel.finish(throwing: Notice("音频队列已满，请切换较小的模型后再试。"))
                }
            }
        } catch { channel.finish(throwing: error) }
    }
}

private final class Microphone: @unchecked Sendable {
    private let session = AVCaptureSession()
    private let control = DispatchQueue(label: "nmt.microphone")
    func start(_ sink: AudioSink) async throws {
        guard await AVCaptureDevice.requestAccess(for: .audio) else { throw Notice("请在系统设置的隐私与安全性中允许麦克风。") }
        try Task.checkCancellation()
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            control.async { [self] in
                do {
                    guard let device = AVCaptureDevice.default(for: .audio) else { throw Notice("未找到麦克风。") }
                    let input = try AVCaptureDeviceInput(device: device)
                    let output = AVCaptureAudioDataOutput()
                    output.audioSettings = AudioChunk.format
                    output.setSampleBufferDelegate(sink, queue: sink.queue)
                    guard session.canAddInput(input) else { throw Notice("麦克风不可用。") }
                    session.addInput(input)
                    guard session.canAddOutput(output) else { throw Notice("无法接入音频。") }
                    session.addOutput(output)
                    session.startRunning()
                    guard session.isRunning else { throw Notice("无法启动麦克风。") }
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
    func stop() { control.async { [self] in if session.isRunning { session.stopRunning() } } }
}

@MainActor final class Capture {
    private var mic: Microphone?
    private var stream: SCStream?
    private var sink: AudioSink?
    func start(system: Bool) async throws -> Input {
        let (events, continuation) = AsyncThrowingStream<AudioChunk, Error>.makeStream(bufferingPolicy: .bufferingOldest(450))
        let output = AudioSink(continuation)
        sink = output
        if system {
            let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            try Task.checkCancellation()
            guard let screen = content.displays.first else { throw Notice("找不到可采集的显示器。") }
            let filter = SCContentFilter(display: screen, excludingWindows: [])
            let config = SCStreamConfiguration()
            config.width = 2; config.height = 2; config.minimumFrameInterval = CMTime(value: 1, timescale: 1)
            config.capturesAudio = true; config.excludesCurrentProcessAudio = true
            config.sampleRate = 16000; config.channelCount = 1
            let source = SCStream(filter: filter, configuration: config, delegate: output)
            try source.addStreamOutput(output, type: .audio, sampleHandlerQueue: output.queue)
            stream = source
            try await source.startCapture()
            if Task.isCancelled || sink == nil { try? await source.stopCapture(); throw CancellationError() }
        } else {
            let source = Microphone(); mic = source
            try await source.start(output)
            if Task.isCancelled || sink == nil { source.stop(); throw CancellationError() }
        }
        return .capture(events)
    }
    func pause(_ value: Bool) { sink?.pause(value) }
    func stop() {
        sink?.channel.finish(); sink = nil
        mic?.stop(); mic = nil
        if let stream { Task { try? await stream.stopCapture() } }
        stream = nil
    }
}
