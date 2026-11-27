import SwiftUI
import TokenCore

struct MonthCalendar: View {
    let month: DateInterval
    let today: Date
    let snapshot: Snapshot
    let select: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
    private static let weekdays: [(short: String, full: String)] = {
        var calendar = reportingCalendar
        calendar.locale = L10n.locale
        let short = L10n.isChinese ? calendar.veryShortStandaloneWeekdaySymbols : calendar.shortStandaloneWeekdaySymbols
        let full = calendar.standaloneWeekdaySymbols
        return (0..<7).map { offset in
            let index = (reportingCalendar.firstWeekday - 1 + offset) % 7
            return (short[index], full[index])
        }
    }()

    var body: some View {
        let slots = reportingCalendar.monthSlots(in: month)
        LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Self.weekdays.indices, id: \.self) { index in
                Text(Self.weekdays[index].short)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 3)
                    .accessibilityLabel(Self.weekdays[index].full)
            }
            ForEach(slots.indices, id: \.self) { index in
                if let day = slots[index] {
                    cell(day)
                } else {
                    Color.clear.frame(height: 37).accessibilityHidden(true)
                }
            }
        }
    }

    private func cell(_ day: Date) -> some View {
        let calendar = reportingCalendar
        let isToday = calendar.isDate(day, inSameDayAs: today)
        let future = day > calendar.startOfDay(for: today)
        let amount = snapshot.amount(Period.day.range(day))
        let value = amount.available ? (amount.partial ? "≥" : "") + compactCount(amount.value) : "—"
        let hasUsage = !future && amount.available && amount.value > 0
        let label = day.formatted(.dateTime.month().day().locale(L10n.locale))
        return Button { select(day) } label: {
            VStack(spacing: 1) {
                Text(String(calendar.component(.day, from: day)))
                    .font(.system(size: 13, weight: isToday ? .bold : .medium, design: .rounded))
                    .foregroundStyle(isToday ? Color.accentColor : Color.primary)
                Text(future ? " " : value)
                    .font(.system(size: 10, weight: .medium)).monospacedDigit()
                    .foregroundStyle(hasUsage ? Color.primary : Color.secondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 1)
            .frame(maxWidth: .infinity)
            .frame(height: 37)
            .background {
                RoundedRectangle(cornerRadius: 6)
                    .fill(hasUsage || isToday ? Color.accentColor.opacity(0.10) : Color.secondary.opacity(0.055))
            }
            .overlay {
                if isToday {
                    RoundedRectangle(cornerRadius: 6).strokeBorder(Color.accentColor, lineWidth: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(future)
        .opacity(future ? 0.4 : 1)
        .accessibilityLabel(future ? label : L10n.text("%@, %@", label, amount.available ? L10n.text("%@ tokens", value) : L10n.text("No records")))
    }
}
