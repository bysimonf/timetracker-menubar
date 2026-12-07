import AppKit
import Observation
import TimetrackerCore

/// Owns the tracker, drives the 1-second clock, persists on every state change,
/// writes a heartbeat every minute, and reacts to sleep and quit.
@MainActor
@Observable
final class AppModel {
    static let shared = AppModel()

    private(set) var tracker: Tracker
    private(set) var now = Date()
    /// 0 = current week, -1 = previous week, …
    var weekOffset = 0
    private(set) var lastError: String?

    @ObservationIgnored private let store: SessionStore
    @ObservationIgnored private let notifier: Notifier
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var lastHeartbeat = Date.distantPast
    @ObservationIgnored private var activity: NSObjectProtocol?
    @ObservationIgnored private var observers: [(NotificationCenter, NSObjectProtocol)] = []

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        var durations = Durations.standard
        if let scale = environment["TIMETRACKER_TIME_SCALE"].flatMap(Double.init), scale > 0 {
            durations = durations.scaled(by: scale)
        }
        store = SessionStore(directory: SessionStore.defaultDirectory(environment: environment))
        notifier = Notifier()

        var sessions: [Session] = []
        do {
            sessions = try store.loadSessions()
        } catch {
            // Never overwrite a file we could not read: move it aside and start fresh.
            let backup = store.sessionsURL.deletingPathExtension()
                .appendingPathExtension("unreadable-\(Int(Date().timeIntervalSince1970)).json")
            try? FileManager.default.moveItem(at: store.sessionsURL, to: backup)
            lastError = "Could not read sessions.json; moved it to \(backup.lastPathComponent)."
        }

        tracker = Tracker(sessions: sessions, durations: durations)
        let launch = Date()
        tracker.recover(lastSeen: store.loadHeartbeat(), now: launch)
        now = launch
        if tracker.sessions != sessions { persist() }
        writeHeartbeat(launch)

        startClock()
        observeSystem()
    }

    // MARK: Derived state for views

    var mode: SessionType? { tracker.mode }
    var workToday: TimeInterval { tracker.stats.todayWorkTime(sessions: tracker.sessions, now: now) }
    var pomodorosToday: Int { tracker.stats.todayPomodoros(sessions: tracker.sessions, now: now) }
    var remaining: TimeInterval? { tracker.remaining(now: now) }
    var elapsed: TimeInterval? { tracker.elapsed(now: now) }

    var label: LabelFormatter.MenuBarLabel {
        LabelFormatter.menuBarLabel(mode: mode, pomodorosToday: pomodorosToday,
                                    workToday: workToday, remaining: remaining)
    }

    var week: Stats.WeekSummary {
        let stats = tracker.stats
        let monday = stats.weekStart(offset: weekOffset, from: now)
        return stats.week(startingAt: monday, sessions: tracker.sessions, now: now)
    }

    // MARK: Actions

    func startTracking() { mutate { $0.startTracking(at: $1) } }
    func startPomodoro() { mutate { $0.startPomodoro(at: $1) } }
    func stop() { mutate { $0.stop(at: $1) } }

    func quit() {
        NSApplication.shared.terminate(nil)
    }

    // MARK: Clock

    private func startClock() {
        let timer = Timer(timeInterval: 1, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
        updateActivity()
    }

    private func tick() {
        mutate { tracker, now in tracker.advance(to: now) }
        if now.timeIntervalSince(lastHeartbeat) >= 60 { writeHeartbeat(now) }
    }

    /// Applies a tracker change at the current time, persists if anything changed, and fires notifications.
    private func mutate(_ change: (inout Tracker, Date) -> [TrackerEvent], at date: Date = Date()) {
        now = date
        let before = tracker.sessions
        let events = change(&tracker, date)
        if tracker.sessions != before {
            persist()
            writeHeartbeat(date)
            updateActivity()
        }
        for event in events { notifier.handle(event, durations: tracker.durations) }
    }

    // MARK: Persistence

    private func persist() {
        do {
            try store.saveSessions(tracker.sessions)
            lastError = nil
        } catch {
            lastError = "Could not save: \(error.localizedDescription)"
        }
    }

    private func writeHeartbeat(_ date: Date) {
        lastHeartbeat = date
        try? store.saveHeartbeat(date)
    }

    // MARK: System events

    private func observeSystem() {
        let ws = NSWorkspace.shared.notificationCenter
        observers.append((ws, ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.mutate { $0.handleSleep(at: $1) } }
        }))
        observers.append((ws, ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }))
        let nc = NotificationCenter.default
        observers.append((nc, nc.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { [weak self] _ in
            // Quitting ends the running session now (a running Pomodoro counts as aborted).
            MainActor.assumeIsolated { self?.mutate { $0.stop(at: $1) } }
        }))
    }

    /// Keep App Nap from delaying the countdown and notifications while something is running.
    private func updateActivity() {
        if tracker.mode != nil, activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(
                options: [.userInitiatedAllowingIdleSystemSleep],
                reason: "Timer running")
        } else if tracker.mode == nil, let a = activity {
            ProcessInfo.processInfo.endActivity(a)
            activity = nil
        }
    }
}
