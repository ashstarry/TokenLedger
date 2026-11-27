import Foundation

public enum Provider: String, CaseIterable, Sendable {
    case codex = "Codex"
    case claude = "Claude Code"
    case antigravity = "Antigravity"
}

struct Event {
    var id: String
    var date: Date
    var tokens: Int64
}

struct Reading {
    var events: [Event] = []
    var uncertainDates: [Date] = []
    var missingCounterDays: Set<Date> = []
    var unscopedGap = false
}

public struct ProviderHistory: Sendable {
    public var days: [Date: Int64] = [:]
    public var uncertainDays: Set<Date> = []
    var missingCounterDays: Set<Date> = []
    public var unscopedGap = false
    public var hasRecords = false

    public func tokens(in range: DateInterval) -> Int64 {
        days.reduce(0) { $0 + (range.start <= $1.key && $1.key < range.end ? $1.value : 0) }
    }

    public func hasMissingCounters(in range: DateInterval) -> Bool {
        missingCounterDays.contains { range.start <= $0 && $0 < range.end }
    }

    public func partial(in range: DateInterval) -> Bool {
        unscopedGap || hasMissingCounters(in: range) || uncertainDays.contains { range.start <= $0 && $0 < range.end }
    }
}

public struct Snapshot: Sendable {
    public let updated: Date
    public let histories: [Provider: ProviderHistory]
}

public var reportingCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .current
    calendar.firstWeekday = 2
    return calendar
}

extension Calendar {
    /// Leading empty cells align the first day of a full month to the reporting week's first column.
    public func monthSlots(in month: DateInterval) -> [Date?] {
        let offset = (component(.weekday, from: month.start) - firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset) + usageDays(in: month, through: month.end)
    }

    /// Local days in a reporting period, up to and including the current day.
    public func usageDays(in period: DateInterval, through now: Date) -> [Date] {
        var days: [Date] = []
        var day = startOfDay(for: period.start)
        while day < period.end && day <= now {
            days.append(day)
            guard let next = date(byAdding: .day, value: 1, to: day) else { break }
            day = startOfDay(for: next)
        }
        return days
    }
}

typealias Object = [String: Any]

final class LogDates {
    private let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private let whole = Date.ISO8601FormatStyle(includingFractionalSeconds: false)

    func parse(_ value: Any?) -> Date? {
        guard let value = value as? String else { return nil }
        return (try? fractional.parse(value)) ?? (try? whole.parse(value))
    }
}

enum ReadError: Error { case unreadable, invalid }

func tokenCount(_ value: Any?) -> Int64? {
    guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
          let count = Int64(number.stringValue), count >= 0, count < 1_000_000_000_000_000 else { return nil }
    return count
}
