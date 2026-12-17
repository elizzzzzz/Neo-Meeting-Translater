import Foundation

public struct Record: Identifiable, Codable, Sendable {
    public let id: UUID
    public let started: Date
    public let pair: Pair
    public let title: String
    public let media: URL?
    public let engine: String
    public var rows: [Cue]
    public init(pair: Pair, title: String, media: URL?, engine: String) {
        self.id = UUID(); self.started = .now; self.pair = pair; self.title = title
        self.media = media; self.engine = engine; rows = []
    }
    public func matches(_ term: String) -> Bool {
        term.isEmpty || title.localizedCaseInsensitiveContains(term) || rows.contains {
            $0.text.localizedCaseInsensitiveContains(term) || $0.translation.localizedCaseInsensitiveContains(term)
        }
    }
}

public struct Archive: Sendable {
    public let directory: URL
    public init(directory: URL = .applicationSupportDirectory.appending(path: "NeoMeetingTranslater/Sessions")) {
        self.directory = directory
    }
    func path(_ id: UUID) -> URL { directory.appending(path: id.uuidString + ".json") }
    public func audio(_ id: UUID) -> URL { directory.appending(path: id.uuidString + ".caf") }
    public func prepare() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    public func save(_ record: Record) throws {
        guard !record.rows.isEmpty else { return }
        try prepare()
        try JSONEncoder().encode(record).write(to: path(record.id), options: .atomic)
    }
    public func remove(_ id: UUID) throws {
        let sound = audio(id)
        if FileManager.default.fileExists(atPath: sound.path) { try FileManager.default.removeItem(at: sound) }
        try FileManager.default.removeItem(at: path(id))
    }
    public func load() throws -> [Record] {
        try prepare()
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Record.self, from: Data(contentsOf: $0)) }
            .sorted { $0.started > $1.started }
    }
}
