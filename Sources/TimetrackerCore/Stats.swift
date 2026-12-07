import Foundation

/// Day/week aggregation. Sessions crossing midnight are split by day because every total is
/// computed as the overlap of a session with a day interval. Weeks start on Monday (ISO 8601).
public struct Stats: Sendable {
    public var calendar: Calendar

    public init(calendar: Calendar = Stats.isoCalendar()) {
        self.calendar = calendar
    }

    public static func isoCalendar(timeZone: TimeZone = .current) -> Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        cal.locale = Locale.current
        return cal
    }

    public func day(containing date: Date) -> DateInterval {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 1, to: start)!
        return DateInterval(start: start, end: end)
    }

    public func workTime(in interval: DateInterval, sessions: [Session], now: Date) -> TimeInterval {
        sessions.reduce(0) { sum, s in
            s.type.countsAsWork ? sum + s.overlap(with: interval, now: now) : sum
        }
    }

    /// Completed Pomodoros are attributed to the day they were finished on.
    public func completedPomodoros(in interval: DateInterval, sessions: [Session]) -> Int {
        sessions.filter { s in
            guard s.type == .pomodoro, s.completed, let end = s.end else { return false }
            return interval.contains(end) && end != interval.end
        }.count
    }

    public func todayWorkTime(sessions: [Session], now: Date) -> TimeInterval {
        workTime(in: day(containing: now), sessions: sessions, now: now)
    }

    public func todayPomodoros(sessions: [Session], now: Date) -> Int {
        completedPomodoros(in: day(containing: now), sessions: sessions)
    }

    // MARK: Weeks

    public func weekStart(containing date: Date) -> Date {
        calendar.dateInterval(of: .weekOfYear, for: date)!.start
    }

    /// Monday of the week `offset` weeks away from the week containing `now` (0 = this week, -1 = last week).
    public func weekStart(offset: Int, from now: Date) -> Date {
        calendar.date(byAdding: .weekOfYear, value: offset, to: weekStart(containing: now))!
    }

    public struct DayTotal: Identifiable, Equatable, Sendable {
        public var id: Date { day.start }
        public var day: DateInterval
        public var work: TimeInterval
        public var pomodoros: Int
    }

    public struct WeekSummary: Equatable, Sendable {
        public var start: Date
        public var days: [DayTotal]
        public var total: TimeInterval { days.reduce(0) { $0 + $1.work } }
        public var pomodoros: Int { days.reduce(0) { $0 + $1.pomodoros } }
    }

    public func week(startingAt monday: Date, sessions: [Session], now: Date) -> WeekSummary {
        let days: [DayTotal] = (0..<7).map { i in
            let dayStart = calendar.date(byAdding: .day, value: i, to: monday)!
            let interval = day(containing: dayStart)
            return DayTotal(day: interval,
                            work: workTime(in: interval, sessions: sessions, now: now),
                            pomodoros: completedPomodoros(in: interval, sessions: sessions))
        }
        return WeekSummary(start: monday, days: days)
    }
}
