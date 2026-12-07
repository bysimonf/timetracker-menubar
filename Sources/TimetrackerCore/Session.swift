import Foundation

public enum AppInfo {
    /// Display name, also used for the Application Support folder.
    public static let name = "Timetracker"
}

public enum SessionType: String, Codable, CaseIterable, Sendable {
    case tracking
    case pomodoro
    case shortBreak
    case longBreak

    /// Tracking and Pomodoro focus count as work time; breaks do not.
    public var countsAsWork: Bool {
        switch self {
        case .tracking, .pomodoro: return true
        case .shortBreak, .longBreak: return false
        }
    }

    public var isBreak: Bool { self == .shortBreak || self == .longBreak }
}

public struct Session: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var type: SessionType
    public var start: Date
    /// `nil` while the session is running.
    public var end: Date?
    /// Pomodoro: ran the full 25 min (earns a dot). Break: ran its full length.
    public var completed: Bool

    public init(id: UUID = UUID(), type: SessionType, start: Date, end: Date? = nil, completed: Bool = false) {
        self.id = id
        self.type = type
        self.start = start
        self.end = end
        self.completed = completed
    }

    public var isRunning: Bool { end == nil }

    /// Seconds of this session that fall inside `interval`. A running session counts up to `now`.
    public func overlap(with interval: DateInterval, now: Date) -> TimeInterval {
        let s = max(start, interval.start)
        let e = min(end ?? max(now, start), interval.end)
        return max(0, e.timeIntervalSince(s))
    }
}

/// Fixed v1 durations. `scale` exists only so the app can be exercised quickly in development
/// (e.g. `TIMETRACKER_TIME_SCALE=60` turns 25 min into 25 s); it is not a user setting.
public struct Durations: Equatable, Sendable {
    public var focus: TimeInterval
    public var shortBreak: TimeInterval
    public var longBreak: TimeInterval
    /// A long break follows every Nth completed focus.
    public var cycleLength: Int

    public static let standard = Durations(focus: 25 * 60, shortBreak: 5 * 60, longBreak: 15 * 60, cycleLength: 4)

    public func scaled(by factor: Double) -> Durations {
        guard factor > 0 else { return self }
        return Durations(focus: focus / factor, shortBreak: shortBreak / factor,
                         longBreak: longBreak / factor, cycleLength: cycleLength)
    }

    public func length(of type: SessionType) -> TimeInterval? {
        switch type {
        case .tracking: return nil
        case .pomodoro: return focus
        case .shortBreak: return shortBreak
        case .longBreak: return longBreak
        }
    }
}
