import XCTest
import TokenCore

final class CalendarListTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = reportingCalendar
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func days(_ unit: Calendar.Component, containing selected: Date, through today: Date) -> [Date] {
        let range = calendar.dateInterval(of: unit, for: selected)!
        return calendar.usageDays(in: range, through: today)
    }

    func testCurrentWeekAndMonthUseDifferentCalendarStarts() {
        let today = date(2024, 5, 16)
        XCTAssertEqual(days(.weekOfYear, containing: today, through: today), (13...16).map { date(2024, 5, $0) })
        XCTAssertEqual(days(.month, containing: today, through: today), (1...16).map { date(2024, 5, $0) })
    }

    func testMonthGridAlignsWeekdaysAndIncludesTheFullMonth() {
        // Monday-first February, leap February and Sunday-first November.
        for (year, month, offset, count) in [(2021, 2, 0, 28), (2024, 2, 3, 29), (2026, 11, 6, 30)] {
            let interval = calendar.dateInterval(of: .month, for: date(year, month, 15))!
            let slots = calendar.monthSlots(in: interval)
            XCTAssertEqual(slots.prefix(while: { $0 == nil }).count, offset)
            XCTAssertEqual(slots.count, offset + count)
            XCTAssertEqual(slots.compactMap { $0 }, (1...count).map { date(year, month, $0) })
        }
    }

    func testHistoricalPeriodsIncludeEveryLocalDay() {
        let today = date(2027, 1, 1)
        XCTAssertEqual(days(.month, containing: date(2024, 2, 20), through: today), (1...29).map { date(2024, 2, $0) })
        let week = days(.weekOfYear, containing: date(2026, 11, 1), through: today)
        XCTAssertEqual(week, (26...31).map { date(2026, 10, $0) } + [date(2026, 11, 1)])
        // Includes both sides of the spring daylight-saving transition.
        XCTAssertEqual(days(.month, containing: date(2026, 3, 8), through: today), (1...31).map { date(2026, 3, $0) })
    }
}
