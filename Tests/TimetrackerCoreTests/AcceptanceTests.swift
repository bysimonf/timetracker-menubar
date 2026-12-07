import Foundation
import Testing
@testable import TimetrackerCore

private let berlin = TimeZone(identifier: "Europe/Berlin")!
private let stats = Stats(calendar: Stats.isoCalendar(timeZone: berlin))

private func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0) -> Date {
    var c = DateComponents()
    (c.year, c.month, c.day, c.hour, c.minute, c.second) = (y, mo, d, h, mi, s)
    return stats.calendar.date(from: c)!
}

private func makeTracker(_ sessions: [Session] = []) -> Tracker {
    Tracker(sessions: sessions, durations: .standard, stats: stats)
}

private let min = 60.0

// Monday 2026-12-07, 09:00
private let t0 = date(2026, 12, 7, 9, 0)

@Suite("Acceptance checklist")
struct AcceptanceTests {

    @Test("Tracking start/stop updates today's total live")
    func trackingUpdatesTotalLive() {
        var t = makeTracker()
        t.startTracking(at: t0)
        #expect(t.mode == .tracking)
        #expect(stats.todayWorkTime(sessions: t.sessions, now: t0) == 0)
        #expect(stats.todayWorkTime(sessions: t.sessions, now: t0 + 90) == 90)
        #expect(stats.todayWorkTime(sessions: t.sessions, now: t0 + 30 * min) == 30 * min)
        t.stop(at: t0 + 42 * min)
        #expect(t.mode == nil)
        // Total stops growing after Stop.
        #expect(stats.todayWorkTime(sessions: t.sessions, now: t0 + 3 * 3600) == 42 * min)
    }

    @Test("Switching Tracking to Pomodoro and back loses no time")
    func switchingLosesNoTime() {
        var t = makeTracker()
        t.startTracking(at: t0)
        t.startPomodoro(at: t0 + 10 * min + 0.37)
        t.startTracking(at: t0 + 20 * min + 0.91)
        t.stop(at: t0 + 50 * min)

        let s = t.sessions
        #expect(s.map(\.type) == [.tracking, .pomodoro, .tracking])
        // Each session ends at exactly the instant the next starts.
        #expect(s[0].end == s[1].start)
        #expect(s[1].end == s[2].start)
        #expect(stats.todayWorkTime(sessions: s, now: t0 + 2 * 3600) == 50 * min)
        // Interrupted Pomodoro: time counts, no dot.
        #expect(s[1].completed == false)
        #expect(stats.todayPomodoros(sessions: s, now: t0 + 2 * 3600) == 0)
    }

    @Test("Completed Pomodoro adds a dot; aborted one does not")
    func completedVsAborted() {
        var t = makeTracker()
        t.startPomodoro(at: t0)
        let events = t.advance(to: t0 + 25 * min)
        #expect(events == [.focusCompleted(nextBreak: .shortBreak)])
        #expect(t.sessions[0].completed)
        #expect(t.sessions[0].end == t0 + 25 * min)
        #expect(t.mode == .shortBreak)
        #expect(stats.todayPomodoros(sessions: t.sessions, now: t0 + 26 * min) == 1)

        // Skip the break, start another focus and abort it after 10 min.
        t.startPomodoro(at: t0 + 27 * min)
        t.stop(at: t0 + 37 * min)
        #expect(stats.todayPomodoros(sessions: t.sessions, now: t0 + 40 * min) == 1)
        // Aborted focus time still counts as work; break time does not.
        #expect(stats.todayWorkTime(sessions: t.sessions, now: t0 + 40 * min) == 35 * min)
    }

    @Test("Focus end starts the break automatically; break end returns to Idle")
    func breakFlow() {
        var t = makeTracker()
        t.startPomodoro(at: t0)
        // A single late tick covering both the focus and the whole break.
        let events = t.advance(to: t0 + 31 * min)
        #expect(events == [.focusCompleted(nextBreak: .shortBreak), .breakCompleted(.shortBreak)])
        #expect(t.mode == nil)
        #expect(t.sessions[1].start == t0 + 25 * min)
        #expect(t.sessions[1].end == t0 + 30 * min)
    }

    @Test("Long break after every 4th completed Pomodoro")
    func longBreakCycle() {
        var t = makeTracker()
        var clock = t0
        var breaks: [SessionType] = []
        for _ in 1...9 {
            t.startPomodoro(at: clock)
            clock += 25 * min
            for case .focusCompleted(let next) in t.advance(to: clock) { breaks.append(next) }
            clock += t.durations.length(of: t.mode!)!
            t.advance(to: clock)
            #expect(t.mode == nil)
        }
        #expect(breaks == [.shortBreak, .shortBreak, .shortBreak, .longBreak,
                           .shortBreak, .shortBreak, .shortBreak, .longBreak, .shortBreak])
        // An aborted Pomodoro does not advance the cycle.
        var u = makeTracker()
        u.startPomodoro(at: t0); u.advance(to: t0 + 25 * min)
        u.startPomodoro(at: t0 + 30 * min); u.stop(at: t0 + 35 * min)
        u.startPomodoro(at: t0 + 40 * min)
        #expect(u.advance(to: t0 + 65 * min) == [.focusCompleted(nextBreak: .shortBreak)])
    }

    @Test("Dots and total reset at midnight; sessions crossing midnight are split")
    func midnightReset() {
        var t = makeTracker()
        let evening = date(2026, 12, 7, 23, 0)
        t.startPomodoro(at: evening)
        t.advance(to: evening + 25 * min)
        t.startTracking(at: date(2026, 12, 7, 23, 30))

        let beforeMidnight = date(2026, 12, 7, 23, 59)
        let afterMidnight = date(2026, 12, 8, 0, 1)
        // While still tracking: at 23:59 the label shows the day's dot and 55 min,
        // at 00:01 empty dots and only the new day's minute.
        func label(at now: Date) -> String {
            LabelFormatter.menuBarLabel(
                mode: t.mode,
                pomodorosToday: stats.todayPomodoros(sessions: t.sessions, now: now),
                workToday: stats.todayWorkTime(sessions: t.sessions, now: now),
                remaining: t.remaining(now: now)).text
        }
        #expect(label(at: beforeMidnight) == "●○○○ ○○○○ 0:54h")
        #expect(label(at: afterMidnight) == "○○○○ ○○○○ 0:01h")

        t.stop(at: date(2026, 12, 8, 0, 45))
        #expect(stats.todayPomodoros(sessions: t.sessions, now: beforeMidnight) == 1)
        #expect(stats.todayPomodoros(sessions: t.sessions, now: afterMidnight) == 0)
        // Monday: 25 min focus + 30 min tracking before midnight. Tuesday: 45 min after.
        #expect(stats.workTime(in: stats.day(containing: evening), sessions: t.sessions, now: afterMidnight) == 55 * min)
        #expect(stats.todayWorkTime(sessions: t.sessions, now: date(2026, 12, 8, 12)) == 45 * min)

    }

    @Test("Week view shows correct totals; previous weeks reachable; weeks start Monday")
    func weekView() {
        var sessions: [Session] = []
        // Sunday 2026-11-29 (previous ISO week): 1h
        sessions.append(Session(type: .tracking, start: date(2026, 11, 29, 10), end: date(2026, 11, 29, 11)))
        // Mon 2026-11-30: 2h tracking + 1 completed Pomodoro + a break (not work)
        sessions.append(Session(type: .tracking, start: date(2026, 11, 30, 9), end: date(2026, 11, 30, 11)))
        sessions.append(Session(type: .pomodoro, start: date(2026, 11, 30, 11), end: date(2026, 11, 30, 11, 25), completed: true))
        sessions.append(Session(type: .shortBreak, start: date(2026, 11, 30, 11, 25), end: date(2026, 11, 30, 11, 30), completed: true))
        // Sun 2026-12-06 23:00 → Mon 2026-12-07 01:00 crosses both midnight and the week boundary
        sessions.append(Session(type: .tracking, start: date(2026, 12, 6, 23), end: date(2026, 12, 7, 1)))
        // Today (Mon 2026-12-07) running since 09:00
        sessions.append(Session(type: .tracking, start: date(2026, 12, 7, 9)))

        let now = date(2026, 12, 7, 10, 30)
        let thisMonday = stats.weekStart(offset: 0, from: now)
        #expect(thisMonday == date(2026, 12, 7))
        let thisWeek = stats.week(startingAt: thisMonday, sessions: sessions, now: now)
        #expect(thisWeek.days.count == 7)
        #expect(thisWeek.days[0].work == 2.5 * 3600) // 1h after midnight + 1.5h running
        #expect(thisWeek.total == 2.5 * 3600)

        let lastMonday = stats.weekStart(offset: -1, from: now)
        #expect(lastMonday == date(2026, 11, 30))
        let lastWeek = stats.week(startingAt: lastMonday, sessions: sessions, now: now)
        #expect(lastWeek.days[0].work == 2 * 3600 + 25 * min)
        #expect(lastWeek.days[0].pomodoros == 1)
        #expect(lastWeek.days[6].work == 1 * 3600)   // Sun 23:00–24:00
        #expect(lastWeek.total == 3 * 3600 + 25 * min)

        let twoBack = stats.week(startingAt: stats.weekStart(offset: -2, from: now), sessions: sessions, now: now)
        #expect(twoBack.start == date(2026, 11, 23))
        #expect(twoBack.days[6].work == 1 * 3600)    // Sun 2026-11-29
    }

    @Test("Week totals stay correct across a DST change")
    func weekAcrossDST() {
        // Europe/Berlin switches to summer time on Sunday 2026-03-29 (that day has 23 hours).
        let monday = stats.weekStart(offset: 0, from: date(2026, 3, 29, 12))
        #expect(monday == date(2026, 3, 23))
        let sessions = [Session(type: .tracking, start: date(2026, 3, 29, 1), end: date(2026, 3, 29, 4))]
        let week = stats.week(startingAt: monday, sessions: sessions, now: date(2026, 4, 1))
        #expect(week.days[6].day.start == date(2026, 3, 29))
        #expect(week.days[6].work == 2 * 3600) // 01:00–04:00 local is only 2 real hours that night
        #expect(week.total == 2 * 3600)
    }

    @Test("Data survives app restart")
    func persistenceRoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tt-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SessionStore(directory: dir)
        #expect(try store.loadSessions().isEmpty)

        var t = makeTracker()
        t.startPomodoro(at: t0)
        t.advance(to: t0 + 25 * min)
        t.startTracking(at: t0 + 26 * min)
        try store.saveSessions(t.sessions)

        let loaded = try store.loadSessions()
        #expect(loaded.count == 3)
        #expect(loaded.map(\.type) == [.pomodoro, .shortBreak, .tracking])
        #expect(loaded.map(\.id) == t.sessions.map(\.id))
        #expect(loaded[0].completed)
        #expect(loaded[2].end == nil)
        // Dates survive (second precision is what the JSON format keeps).
        #expect(loaded[0].start == t0)
        #expect(loaded[1].end == t0 + 26 * min)

        let raw = try String(contentsOf: store.sessionsURL, encoding: .utf8)
        #expect(raw.contains("\"type\" : \"shortBreak\""))
    }

    @Test("App killed while running: closed at last heartbeat on next launch")
    func crashRecovery() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("tt-tests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let store = SessionStore(directory: dir)

        var t = makeTracker()
        t.startTracking(at: t0)
        try store.saveSessions(t.sessions)
        try store.saveHeartbeat(t0 + 47 * min)

        // Relaunch three hours later.
        var relaunched = makeTracker(try store.loadSessions())
        relaunched.recover(lastSeen: store.loadHeartbeat(), now: t0 + 3 * 3600)
        #expect(relaunched.mode == nil)
        #expect(relaunched.sessions[0].end == t0 + 47 * min)
        #expect(stats.todayWorkTime(sessions: relaunched.sessions, now: t0 + 3 * 3600) == 47 * min)

        // A Pomodoro that had already run out before the last heartbeat still earns its dot.
        var p = makeTracker()
        p.startPomodoro(at: t0)
        p.recover(lastSeen: t0 + 27 * min, now: t0 + 5 * 3600)
        #expect(p.mode == nil)
        #expect(stats.todayPomodoros(sessions: p.sessions, now: t0 + 5 * 3600) == 1)
        #expect(p.sessions[1].type == .shortBreak && p.sessions[1].end == t0 + 27 * min)

        // One cut off before 25 min is aborted.
        var q = makeTracker()
        q.startPomodoro(at: t0)
        q.recover(lastSeen: t0 + 12 * min, now: t0 + 5 * 3600)
        #expect(q.sessions[0].completed == false)
        #expect(q.sessions[0].end == t0 + 12 * min)
    }

    @Test("Sleep ends the active session; a running Pomodoro counts as aborted")
    func sleepEndsSession() {
        var t = makeTracker()
        t.startTracking(at: t0)
        t.handleSleep(at: t0 + 20 * min)
        #expect(t.mode == nil)
        // Waking up hours later adds nothing.
        t.advance(to: t0 + 4 * 3600)
        #expect(stats.todayWorkTime(sessions: t.sessions, now: t0 + 4 * 3600) == 20 * min)

        var p = makeTracker()
        p.startPomodoro(at: t0)
        p.handleSleep(at: t0 + 24 * min)
        #expect(p.mode == nil)
        #expect(p.sessions[0].completed == false)
        #expect(stats.todayPomodoros(sessions: p.sessions, now: t0 + 3600) == 0)
        #expect(stats.todayWorkTime(sessions: p.sessions, now: t0 + 3600) == 24 * min)
    }
}

@Suite("Menu bar label")
struct LabelTests {
    @Test func dots() {
        #expect(LabelFormatter.dots(0) == "○○○○ ○○○○")
        #expect(LabelFormatter.dots(3) == "●●●○ ○○○○")
        #expect(LabelFormatter.dots(5) == "●●●● ●○○○")
        #expect(LabelFormatter.dots(8) == "●●●● ●●●●")
        #expect(LabelFormatter.dots(10) == "●●●● ●●●● +2")
    }

    @Test func idleAndTrackingShowTotal() {
        let l = LabelFormatter.menuBarLabel(mode: .tracking, pomodorosToday: 3, workToday: 3 * 3600 + 42 * min + 59, remaining: nil)
        #expect(l.text == "●●●○ ○○○○ 3:42h")
        #expect(!l.isBreak)
        #expect(LabelFormatter.menuBarLabel(mode: nil, pomodorosToday: 0, workToday: 0, remaining: nil).text == "○○○○ ○○○○ 0:00h")
    }

    @Test func focusShowsCountdown() {
        let l = LabelFormatter.menuBarLabel(mode: .pomodoro, pomodorosToday: 3, workToday: 9999, remaining: 18 * min + 32)
        #expect(l.text == "●●●○ ○○○○ 18:32")
        #expect(LabelFormatter.countdown(25 * min) == "25:00")
        #expect(LabelFormatter.countdown(0.2) == "0:01")
    }

    @Test func breakIsMarked() {
        let l = LabelFormatter.menuBarLabel(mode: .longBreak, pomodorosToday: 4, workToday: 0, remaining: 14 * min + 5)
        #expect(l.isBreak)
        #expect(l.value == "14:05")
        #expect(l.text == "●●●● ○○○○ ☕ 14:05")
    }
}
