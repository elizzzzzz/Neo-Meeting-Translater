import Foundation

public struct Notice: LocalizedError, Equatable {
    public var errorDescription: String? { message }
    public let message: String
    public init(_ message: String) { self.message = message }
}

public enum Language: String, CaseIterable, Codable, Sendable {
    case en, zh, ja, ko, yue, fr, de, es, pt, it, ru
    public var title: String {
        switch self {
        case .en: "英语"; case .zh: "简体中文"; case .ja: "日语"; case .ko: "韩语"; case .yue: "粤语"
        case .fr: "法语"; case .de: "德语"; case .es: "西班牙语"; case .pt: "葡萄牙语"; case .it: "意大利语"; case .ru: "俄语"
        }
    }
    public static let spoken: [Self] = [.en, .zh, .ja, .ko, .yue]
    public var voice: String {
        switch self { case .zh: "zh-CN"; case .yue: "zh-HK"; case .en: "en-US"; default: rawValue }
    }
}

public enum Mode: String, CaseIterable, Codable, Sendable {
    case listen = "单向听译", talk = "双向对话", movie = "视频字幕"
    public var icon: String {
        switch self { case .listen: "headphones"; case .talk: "bubble.left.and.bubble.right"; case .movie: "play.rectangle" }
    }
}

public struct Pair: Codable, Sendable, Equatable {
    public var from: Language
    public var to: Language
    public var mode: Mode
    public init(_ from: Language, _ to: Language, _ mode: Mode) {
        self.from = from; self.to = to; self.mode = mode
    }
    public func destination(for detected: Language) -> Language {
        mode == .talk && detected == to ? from : to
    }
    public var label: String { from.title + (mode == .talk ? "  ↔  " : "  →  ") + to.title }
}

public struct Cue: Codable, Sendable, Identifiable, Equatable {
    public let id: UUID
    public var start: Double
    public var end: Double
    public let source: Language
    public let text: String
    public var translation: String
    public var failure: String?
    public init(_ text: String, source: Language, start: Double, end: Double, translation: String = "") {
        id = UUID(); self.source = source; self.text = text; self.start = max(0, start)
        self.end = max(self.start + 0.001, end); self.translation = translation
    }
}

public enum Track: String, CaseIterable, Sendable {
    case both = "双语", original = "原文", translated = "译文"
    public func lines(_ cue: Cue) -> String {
        if self == .original { return cue.text }
        if self == .translated { return cue.translation }
        return [cue.text, cue.translation].filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

public enum Format: String, CaseIterable, Sendable { case srt, vtt, txt }
public enum Timeline {
    public static func clock(_ seconds: Double, separator: String? = nil) -> String {
        let ms = Int((max(0, seconds) * 1000).rounded())
        let parts = String(format: "%02d:%02d:%02d", ms / 3600000, ms / 60000 % 60, ms / 1000 % 60)
        guard let separator else { return parts }
        return parts + separator + String(format: "%03d", ms % 1000)
    }
    public static func active(_ rows: [Cue], at position: Double) -> Cue? {
        var lo = 0, hi = rows.count
        while lo < hi {
            let mid = lo + (hi - lo) / 2
            if rows[mid].start <= position { lo = mid + 1 } else { hi = mid }
        }
        return lo > 0 && rows[lo - 1].end > position ? rows[lo - 1] : nil
    }
    public static func export(_ cues: [Cue], format: Format, track: Track) -> String {
        let separator = format == .srt ? "," : "."
        var count = 0
        var output = format == .vtt ? "WEBVTT\n\n" : ""
        for (index, row) in cues.enumerated() {
            var lines = track.lines(row).replacingOccurrences(of: "\r", with: "").split(separator: "\n").joined(separator: "\n")
            guard !lines.isEmpty else { continue }
            if format == .txt { output += "[\(clock(row.start))] \(lines)\n\n"; continue }
            if format == .vtt {
                lines = lines.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
            }
            count += 1
            if format == .srt { output += "\(count)\n" }
            let end = index + 1 < cues.count ? min(cues[index + 1].start, row.end) : row.end
            output += "\(clock(row.start, separator: separator)) --> \(clock(max(row.start + 0.001, end), separator: separator))\n\(lines)\n\n"
        }
        return output
    }
}

// Runs of consecutive indices stay compact even when recognition runs far ahead
// of translation. Never enqueue audio or spawn one task per utterance.
public struct TranslationQueue: Sendable {
    private var indices = IndexSet()
    public init() {}
    public var count: Int { indices.count }
    public mutating func insert(_ index: Int) { indices.insert(index) }
    public mutating func drain() -> IndexSet {
        defer { indices = [] }
        return indices
    }
    public mutating func next(_ cues: [Cue], playingAt position: Double?) -> Int? {
        guard var selected = indices.first else { return nil }
        if let position, position.isFinite {
            var lo = 0, hi = cues.count
            while lo < hi {
                let middle = lo + (hi - lo) / 2
                if cues[middle].end <= position { lo = middle + 1 } else { hi = middle }
            }
            if let nearby = indices.integerGreaterThanOrEqualTo(lo), cues[nearby].start <= position + 12 {
                selected = nearby
            }
        }
        indices.remove(selected)
        return selected
    }
}
