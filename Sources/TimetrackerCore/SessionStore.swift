import Foundation

/// Reads and writes `sessions.json` (and a small `heartbeat.json`) with atomic writes.
public struct SessionStore: Sendable {
    public let directory: URL

    public var sessionsURL: URL { directory.appendingPathComponent("sessions.json") }
    public var heartbeatURL: URL { directory.appendingPathComponent("heartbeat.json") }

    public init(directory: URL) {
        self.directory = directory
    }

    /// `~/Library/Application Support/<AppName>/`, or `$TIMETRACKER_DATA_DIR` if set (for development).
    public static func defaultDirectory(environment: [String: String] = ProcessInfo.processInfo.environment) -> URL {
        if let override = environment["TIMETRACKER_DATA_DIR"], !override.isEmpty {
            return URL(fileURLWithPath: (override as NSString).expandingTildeInPath, isDirectory: true)
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent(AppInfo.name, isDirectory: true)
    }

    private static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }()

    private static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }()

    public func loadSessions() throws -> [Session] {
        guard FileManager.default.fileExists(atPath: sessionsURL.path) else { return [] }
        let data = try Data(contentsOf: sessionsURL)
        if data.isEmpty { return [] }
        return try Self.decoder.decode([Session].self, from: data)
    }

    public func saveSessions(_ sessions: [Session]) throws {
        try ensureDirectory()
        let data = try Self.encoder.encode(sessions)
        try data.write(to: sessionsURL, options: .atomic)
    }

    private struct Heartbeat: Codable { var lastSeen: Date }

    public func loadHeartbeat() -> Date? {
        guard let data = try? Data(contentsOf: heartbeatURL) else { return nil }
        return (try? Self.decoder.decode(Heartbeat.self, from: data))?.lastSeen
    }

    public func saveHeartbeat(_ date: Date) throws {
        try ensureDirectory()
        let data = try Self.encoder.encode(Heartbeat(lastSeen: date))
        try data.write(to: heartbeatURL, options: .atomic)
    }

    private func ensureDirectory() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }
}
