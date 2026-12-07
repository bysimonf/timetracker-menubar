import Foundation

public enum TrackerEvent: Equatable, Sendable {
    /// A 25 min focus ran out; the given break has started at the same instant.
    case focusCompleted(nextBreak: SessionType)
    /// A break ran out; the tracker is idle again.
    case breakCompleted(SessionType)
}

/// The timer state machine. All methods take an explicit `now` so the logic is deterministic and testable.
/// Invariant: at most one session is running (`end == nil`), and it is the current mode.
public struct Tracker: Sendable {
    public private(set) var sessions: [Session]
    public var durations: Durations
    public var stats: Stats

    public init(sessions: [Session] = [], durations: Durations = .standard, stats: Stats = Stats()) {
        self.sessions = sessions
        self.durations = durations
        self.stats = stats
    }

    // MARK: State

    private var currentIndex: Int? { sessions.lastIndex(where: { $0.isRunning }) }

    public var current: Session? { currentIndex.map { sessions[$0] } }

    /// `nil` means Idle.
    public var mode: SessionType? { current?.type }

    /// Time left for countdown modes (focus, breaks); `nil` for Idle and Tracking.
    public func remaining(now: Date) -> TimeInterval? {
        guard let cur = current, let length = durations.length(of: cur.type) else { return nil }
        return max(0, cur.start.addingTimeInterval(length).timeIntervalSince(now))
    }

    /// Elapsed time of the running session.
    public func elapsed(now: Date) -> TimeInterval? {
        guard let cur = current else { return nil }
        return max(0, now.timeIntervalSince(cur.start))
    }

    // MARK: User actions

    /// Closes whatever is running and starts tracking at the same timestamp.
    @discardableResult
    public mutating func startTracking(at now: Date) -> [TrackerEvent] {
        start(.tracking, at: now)
    }

    /// Closes whatever is running and starts a 25 min focus at the same timestamp.
    @discardableResult
    public mutating func startPomodoro(at now: Date) -> [TrackerEvent] {
        start(.pomodoro, at: now)
    }

    /// Ends the running session. A Pomodoro stopped early counts as work time but is not completed.
    @discardableResult
    public mutating func stop(at now: Date) -> [TrackerEvent] {
        let events = advance(to: now)
        closeCurrent(at: now)
        return events
    }

    // MARK: Time passing

    /// Completes countdowns that have run out by `now`. Focus → break starts automatically;
    /// break → Idle. Completion timestamps are the exact due times, not `now`.
    @discardableResult
    public mutating func advance(to now: Date) -> [TrackerEvent] {
        var events: [TrackerEvent] = []
        while let idx = currentIndex,
              let length = durations.length(of: sessions[idx].type) {
            let due = sessions[idx].start.addingTimeInterval(length)
            guard now >= due else { break }
            let finished = sessions[idx].type
            sessions[idx].end = due
            sessions[idx].completed = true
            if finished == .pomodoro {
                let done = stats.completedPomodoros(in: stats.day(containing: due), sessions: sessions)
                let next: SessionType = (durations.cycleLength > 0 && done % durations.cycleLength == 0)
                    ? .longBreak : .shortBreak
                sessions.append(Session(type: next, start: due))
                events.append(.focusCompleted(nextBreak: next))
            } else {
                events.append(.breakCompleted(finished))
            }
        }
        return events
    }

    /// Mac is going to sleep: the active session ends at `date`; a running Pomodoro counts as aborted.
    @discardableResult
    public mutating func handleSleep(at date: Date) -> [TrackerEvent] {
        stop(at: date)
    }

    /// On launch: a session still marked running means the app crashed or was killed.
    /// Close it at the last heartbeat instead of counting the gap.
    public mutating func recover(lastSeen: Date?, now: Date) {
        while let idx = currentIndex {
            let start = sessions[idx].start
            let closeAt = max(start, min(lastSeen ?? start, now))
            advance(to: closeAt)
            closeCurrent(at: closeAt)
        }
    }

    // MARK: Private

    private mutating func start(_ type: SessionType, at now: Date) -> [TrackerEvent] {
        let events = advance(to: now)
        closeCurrent(at: now)
        sessions.append(Session(type: type, start: now))
        return events
    }

    private mutating func closeCurrent(at date: Date) {
        guard let idx = currentIndex else { return }
        let end = max(date, sessions[idx].start)
        sessions[idx].end = end
        if let length = durations.length(of: sessions[idx].type) {
            sessions[idx].completed = end.timeIntervalSince(sessions[idx].start) >= length
        } else {
            sessions[idx].completed = false
        }
    }
}
