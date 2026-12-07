import SwiftUI
import TimetrackerCore

struct PopoverView: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            TodaySection(model: model)
            ControlsSection(model: model)
            Divider()
            WeekSection(model: model)
            Divider()
            HStack {
                if let error = model.lastError {
                    Label(error, systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(.orange)
                        .lineLimit(2)
                }
                Spacer()
                Button("Quit") { model.quit() }
                    .keyboardShortcut("q")
            }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear { model.weekOffset = 0 }
    }
}

// MARK: - Today

private struct TodaySection: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Today")
                .font(.caption)
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            HStack(alignment: .firstTextBaseline) {
                Text(LabelFormatter.duration(model.workToday))
                    .font(.system(size: 28, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(LabelFormatter.dots(model.pomodorosToday))
                        .font(.system(size: 13))
                    Text(model.pomodorosToday == 1 ? "1 Pomodoro" : "\(model.pomodorosToday) Pomodoros")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

// MARK: - Status and buttons

private struct ControlsSection: View {
    let model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: statusSymbol)
                    .foregroundStyle(statusColor)
                    .frame(width: 18)
                Text(statusTitle)
                    .fontWeight(.medium)
                Spacer()
                if let detail = statusDetail {
                    Text(detail)
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            buttons
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(.quaternary.opacity(0.5)))
    }

    @ViewBuilder private var buttons: some View {
        HStack(spacing: 8) {
            switch model.mode {
            case nil:
                Button { model.startTracking() } label: { Label("Start tracking", systemImage: "stopwatch") }
                Button { model.startPomodoro() } label: { Label("Start Pomodoro", systemImage: "timer") }
                    .buttonStyle(.borderedProminent)
            case .tracking?:
                Button { model.startPomodoro() } label: { Label("Switch to Pomodoro", systemImage: "timer") }
                Button { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .buttonStyle(.borderedProminent)
            case .pomodoro?:
                Button { model.startTracking() } label: { Label("Switch to tracking", systemImage: "stopwatch") }
                    .help("Keeps the time; this Pomodoro earns no dot.")
                Button { model.stop() } label: { Label("Stop", systemImage: "stop.fill") }
                    .help("Stopping early keeps the time but earns no dot.")
            case .shortBreak?, .longBreak?:
                Button { model.startPomodoro() } label: { Label("Start Pomodoro", systemImage: "timer") }
                    .buttonStyle(.borderedProminent)
                Button { model.stop() } label: { Text("Skip break") }
            }
        }
        .controlSize(.regular)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var statusTitle: String {
        switch model.mode {
        case nil: return "Idle"
        case .tracking?: return "Tracking"
        case .pomodoro?: return "Focus"
        case .shortBreak?: return "Short break"
        case .longBreak?: return "Long break"
        }
    }

    private var statusDetail: String? {
        switch model.mode {
        case nil: return nil
        case .tracking?: return model.elapsed.map(LabelFormatter.stopwatch)
        case .pomodoro?, .shortBreak?, .longBreak?:
            return model.remaining.map { "\(LabelFormatter.countdown($0)) left" }
        }
    }

    private var statusSymbol: String {
        switch model.mode {
        case nil: return "pause.circle"
        case .tracking?: return "stopwatch.fill"
        case .pomodoro?: return "timer"
        case .shortBreak?, .longBreak?: return "cup.and.saucer.fill"
        }
    }

    private var statusColor: Color {
        switch model.mode {
        case nil: return .secondary
        case .tracking?: return .blue
        case .pomodoro?: return .red
        case .shortBreak?, .longBreak?: return .green
        }
    }
}

// MARK: - Week

private struct WeekSection: View {
    let model: AppModel

    var body: some View {
        let week = model.week
        let calendar = model.tracker.stats.calendar
        let today = calendar.startOfDay(for: model.now)
        // Bars are scaled to the longest day, but never less than 8 hours.
        let scale = max(8 * 3600, week.days.map(\.work).max() ?? 0)

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button { model.weekOffset -= 1 } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.borderless)
                    .help("Previous week")
                Spacer()
                VStack(spacing: 0) {
                    Text(title(for: week, calendar: calendar))
                        .fontWeight(.medium)
                    Text(range(for: week))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button { model.weekOffset += 1 } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.borderless)
                    .disabled(model.weekOffset >= 0)
                    .help("Next week")
            }

            VStack(spacing: 5) {
                ForEach(week.days) { day in
                    let isToday = day.day.start == today
                    let isFuture = day.day.start > today
                    HStack(spacing: 8) {
                        Text(day.day.start.formatted(.dateTime.weekday(.abbreviated)))
                            .frame(width: 34, alignment: .leading)
                            .fontWeight(isToday ? .bold : .regular)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(.quaternary)
                                Capsule()
                                    .fill(isToday ? Color.accentColor : Color.secondary.opacity(0.6))
                                    .frame(width: geo.size.width * min(1, day.work / scale))
                            }
                        }
                        .frame(height: 6)
                        Text(isFuture ? "–" : LabelFormatter.hoursMinutes(day.work).dropLast())
                            .monospacedDigit()
                            .frame(width: 44, alignment: .trailing)
                            .fontWeight(isToday ? .bold : .regular)
                    }
                    .foregroundStyle(isFuture ? .tertiary : .primary)
                    .font(.callout)
                }
            }

            HStack {
                Text("Total").fontWeight(.medium)
                Spacer()
                Text(LabelFormatter.duration(week.total))
                    .monospacedDigit()
                    .fontWeight(.semibold)
            }
            .font(.callout)
        }
    }

    private func title(for week: Stats.WeekSummary, calendar: Calendar) -> String {
        switch model.weekOffset {
        case 0: return "This week"
        case -1: return "Last week"
        default: return "Week \(calendar.component(.weekOfYear, from: week.start))"
        }
    }

    private func range(for week: Stats.WeekSummary) -> String {
        guard let first = week.days.first?.day.start, let last = week.days.last?.day.start else { return "" }
        let style = Date.FormatStyle.dateTime.month(.abbreviated).day()
        let sameYear = Calendar.current.isDate(first, equalTo: Date(), toGranularity: .year)
        return "\(first.formatted(style)) – \(last.formatted(sameYear ? style : style.year()))"
    }
}
