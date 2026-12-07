import Foundation

public enum LabelFormatter {
    public static let filledDot: Character = "●"
    public static let emptyDot: Character = "○"

    /// Two groups of four: `●●●○ ○○○○`. Beyond eight: `●●●● ●●●● +2`.
    public static func dots(_ completed: Int) -> String {
        let n = max(0, completed)
        let shown = min(n, 8)
        let slots = (0..<8).map { $0 < shown ? filledDot : emptyDot }
        var s = String(slots[0..<4]) + " " + String(slots[4..<8])
        if n > 8 { s += " +\(n - 8)" }
        return s
    }

    /// Total work time in the menu bar: `3:42h`.
    public static func hoursMinutes(_ t: TimeInterval) -> String {
        let minutes = Int(max(0, t) / 60)
        return String(format: "%d:%02dh", minutes / 60, minutes % 60)
    }

    /// Countdown: `18:32`. Rounds up so a fresh focus shows 25:00 and the last second shows 0:01.
    public static func countdown(_ t: TimeInterval) -> String {
        let secs = Int(max(0, t).rounded(.up))
        return String(format: "%d:%02d", secs / 60, secs % 60)
    }

    /// Stopwatch for the popover: `1:02:33` or `12:33`.
    public static func stopwatch(_ t: TimeInterval) -> String {
        let secs = Int(max(0, t))
        let h = secs / 3600, m = (secs % 3600) / 60, s = secs % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// Longer form for the popover: `3h 42m`, `42m`.
    public static func duration(_ t: TimeInterval) -> String {
        let minutes = Int(max(0, t) / 60)
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m)m" }
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }

    public struct MenuBarLabel: Equatable, Sendable {
        public var dots: String
        /// Day total (`3:42h`) in Idle/Tracking, countdown (`18:32`) during focus and breaks.
        public var value: String
        /// True while a break runs; the app marks it with a cup symbol.
        public var isBreak: Bool

        public var text: String { isBreak ? "\(dots) ☕ \(value)" : "\(dots) \(value)" }
    }

    public static func menuBarLabel(mode: SessionType?, pomodorosToday: Int,
                                    workToday: TimeInterval, remaining: TimeInterval?) -> MenuBarLabel {
        let d = dots(pomodorosToday)
        switch mode {
        case .pomodoro?, .shortBreak?, .longBreak?:
            return MenuBarLabel(dots: d, value: countdown(remaining ?? 0), isBreak: mode?.isBreak ?? false)
        case .tracking?, nil:
            return MenuBarLabel(dots: d, value: hoursMinutes(workToday), isBreak: false)
        }
    }
}
