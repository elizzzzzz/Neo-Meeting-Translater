import CryptoKit
import Foundation
import SpeechKit

public enum SpeechFiles {
    public static let standard = URL.applicationSupportDirectory.appending(path: "NeoMeetingTranslater/Models/SenseVoice")
    public static let legacy = URL.applicationSupportDirectory.appending(path: "LocalMeetingInterpreter/models/asr/sensevoice")
    public static let names = ["model.int8.onnx", "tokens.txt", "silero_vad.onnx"]
    public static func available(_ url: URL) -> Bool {
        names.allSatisfy { FileManager.default.isReadableFile(atPath: url.appending(path: $0).path) }
    }
    // The C runtime expects this exact SenseVoice export, vocabulary and VAD.
    // Reject truncated files and incompatible graphs before native model loading.
    static func validate(_ directory: URL) throws {
        let hashes = [
            "model.int8.onnx": "c71f0ce00bec95b07744e116345e33d8cbbe08cef896382cf907bf4b51a2cd51",
            "silero_vad.onnx": "9e2449e1087496d8d4caba907f23e0bd3f78d91fa552479bb9c23ac09cbb1fd6",
            "tokens.txt": "f449eb28dc567533d7fa59be34e2abca8784f771850c78a47fb731a31429a1dc"
        ]
        for file in names {
            try Task.checkCancellation()
            let url = directory.appending(path: file)
            let data = try Data(contentsOf: url, options: .mappedIfSafe)
            let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
            guard digest == hashes[file] else {
                throw Notice("\(file) 损坏或版本不匹配。请用 Scripts/prepare-speech.sh 安装指定版本，然后在设置中重新选择文件夹。")
            }
        }
    }
    public static var directory: URL { available(standard) || !available(legacy) ? standard : legacy }
}

// Confined to a single pipeline task. Never called on the audio render or UI threads.
final class Decoder {
    private let pointer: OpaquePointer
    private let pair: Pair
    private var samples: Int64 = 0
    private var previousEnd = 0.0
    private let limit: Int32

    init(folder: URL, pair: Pair) throws {
        guard SpeechFiles.available(folder) else { throw Notice("请在设置中选择包含 SenseVoice 和 Silero 文件的文件夹。") }
        try SpeechFiles.validate(folder)
        let lang = pair.mode == .talk ? "auto" : pair.from.rawValue
        guard let pointer = neo_open(folder.appending(path: "model.int8.onnx").path,
                                     folder.appending(path: "tokens.txt").path,
                                     folder.appending(path: "silero_vad.onnx").path, lang) else {
            throw Notice("无法打开识别模型，请检查文件版本。")
        }
        self.pointer = pointer; self.pair = pair; limit = pair.mode == .movie ? 112000 : 67200
    }
    deinit { neo_close(pointer) }
    func push(_ frames: [Float]) throws -> [Cue] {
        samples += Int64(frames.count)
        if frames.isEmpty { neo_flush(pointer) }
        else { neo_feed(pointer, frames, Int32(frames.count), limit) }
        var output: [Cue] = []
        while true {
            var offset: Int64 = 0, size: Int32 = 0
            var raw: UnsafePointer<CChar>?, language: UnsafePointer<CChar>?
            let code = neo_read(pointer, &offset, &size, &raw, &language)
            if code == 0 { return output }
            guard code > 0, let raw else { throw Notice("识别语音片段失败。") }
            let text = String(cString: raw).trimmingCharacters(in: .whitespacesAndNewlines)
            let detected = language.map { String(cString: $0).trimmingCharacters(in: CharacterSet(charactersIn: "<>|")) }
            let start = max(previousEnd, Double(offset) / 16000)
            let end = Double(min(samples, offset + Int64(size))) / 16000
            guard end > start, !text.isEmpty else { continue }
            let source = pair.mode == .talk ? detected.flatMap(Language.init(rawValue:)) ?? pair.from : pair.from
            output.append(Cue(text, source: source, start: start, end: end))
            previousEnd = end
        }
    }
}
