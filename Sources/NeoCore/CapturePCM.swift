import AVFoundation

// Owned by one capture callback queue. Some devices negotiate a native sample
// rate despite a 16 kHz request. Keep converter state between successive packets.
public final class CapturePCM {
    private let output = AVAudioFormat(standardFormatWithSampleRate: 16_000, channels: 1)!
    private var converter: AVAudioConverter?
    public init() {}

    public func decode(_ sample: CMSampleBuffer) throws -> AudioChunk? {
        guard let description = sample.formatDescription,
              let stream = description.audioStreamBasicDescription,
              stream.mFormatID == kAudioFormatLinearPCM, stream.mSampleRate > 0 else {
            throw Notice("无法读取音频设备的 PCM 格式。")
        }
        let format = AVAudioFormat(cmAudioFormatDescription: description)
        if format.commonFormat == .pcmFormatFloat32, format.channelCount == 1, format.sampleRate == 16_000,
           stream.mFormatFlags & kAudioFormatFlagIsBigEndian == 0, sample.dataBuffer != nil {
            converter = nil
            return try AudioChunk(sample, timed: false)
        }
        let frames = AVAudioFrameCount(sample.numSamples)
        guard let pcm = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames) else {
            throw Notice("无法分配输入音频缓冲区。")
        }
        pcm.frameLength = frames
        guard CMSampleBufferCopyPCMDataIntoAudioBufferList(sample, at: 0, frameCount: Int32(frames), into: pcm.mutableAudioBufferList) == noErr else {
            throw Notice("无法复制设备音频。")
        }
        return try convert(pcm)
    }

    func convert(_ pcm: AVAudioPCMBuffer) throws -> AudioChunk? {
        if converter?.inputFormat != pcm.format {
            converter = AVAudioConverter(from: pcm.format, to: output)
            converter?.downmix = true
        }
        let capacity = AVAudioFrameCount(ceil(Double(pcm.frameLength) * output.sampleRate / pcm.format.sampleRate)) + 64
        guard let converter, let result = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: capacity) else {
            throw Notice("无法将输入音频转换为 16 kHz 单声道。")
        }
        var error: NSError?
        let input = Packet(pcm)
        let status = converter.convert(to: result, error: &error) { _, state in
            guard let packet = input.take() else { state.pointee = .noDataNow; return nil }
            state.pointee = .haveData
            return packet
        }
        if let error { throw error }
        guard status != .error else { throw Notice("音频采样率转换失败。") }
        guard result.frameLength > 0, let samples = result.floatChannelData else { return nil }
        return AudioChunk(Array(UnsafeBufferPointer(start: samples[0], count: Int(result.frameLength))))
    }

    // The synchronous conversion block can request more input than this callback
    // received. Hand the packet to the converter exactly once.
    private final class Packet: @unchecked Sendable {
        private var value: AVAudioPCMBuffer?
        init(_ pcm: AVAudioPCMBuffer) { value = pcm }
        func take() -> AVAudioPCMBuffer? { defer { value = nil }; return value }
    }
}
