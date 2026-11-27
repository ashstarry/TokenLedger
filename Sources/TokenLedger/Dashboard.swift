import SwiftUI
import TokenCore

extension Provider {
    var tint: Color {
        switch self {
        case .codex: return Color(red: 0.30, green: 0.46, blue: 0.88)
        case .claude: return Color(red: 0.81, green: 0.41, blue: 0.27)
        case .antigravity: return Color(red: 0.12, green: 0.57, blue: 0.45)
        }
    }
}

struct Dashboard: View {
    @ObservedObject var store: UsageStore
    @State private var period = Period.day
    // nil follows the local clock across midnight and on wake.
    @State private var selected: Date?
    private var now: Date { store.snapshot?.updated ?? Date() }
    private var range: DateInterval { period.range(selected ?? now) }
    private var current: Bool { range.start == period.range(now).start }

    private func dateText(_ date: Date, year: Bool = false) -> String {
        var format = Date.FormatStyle.dateTime.month().day().locale(L10n.locale)
        if year { format = format.year() }
        return date.formatted(format)
    }

    private var title: String {
        switch period {
        case .day: return dateText(range.start, year: true)
        case .week: return dateText(range.start, year: true) + " – " + dateText(range.end.addingTimeInterval(-1))
        case .month: return range.start.formatted(.dateTime.year().month(.wide).locale(L10n.locale))
        }
    }

    private func move(_ direction: Int) {
        guard let target = reportingCalendar.date(byAdding: period.component, value: direction, to: range.start) else { return }
        selected = target >= period.range(now).start ? nil : target
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Label(L10n.text("Token usage"), systemImage: "chart.bar.fill").font(.headline)
                Spacer()
                Picker(L10n.text("Reporting period"), selection: $period) {
                    ForEach(Period.allCases, id: \.self) { value in Text(value.label).tag(value) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: L10n.isChinese ? 114 : 160)
            }
            HStack(spacing: 5) {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if !current {
                    Button(L10n.text("Back to current")) { selected = nil }.buttonStyle(.link).font(.caption)
                }
                Button { move(-1) } label: { Image(systemName: "chevron.left").frame(width: 22, height: 20) }
                    .help(period.previousLabel).accessibilityLabel(period.previousLabel)
                Button { move(1) } label: { Image(systemName: "chevron.right").frame(width: 22, height: 20) }
                    .disabled(current).help(period.nextLabel).accessibilityLabel(period.nextLabel)
            }.buttonStyle(.borderless)
            if let snapshot = store.snapshot {
                let total = snapshot.amount(range)
                VStack(alignment: .leading, spacing: 4) {
                    Text(total.partial && total.available ? L10n.text("Recorded total · Partial data") : L10n.text("Recorded total"))
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(total.available ? compactCount(total.value) : "—")
                            .font(.system(size: 35, weight: .semibold, design: .rounded)).monospacedDigit()
                            .minimumScaleFactor(0.7).lineLimit(1)
                        Text("tokens").font(.callout).foregroundStyle(.secondary)
                    }
                }
                VStack(spacing: 13) {
                    ForEach(Provider.allCases, id: \.self) { provider in
                        let history = snapshot.histories[provider]
                        let amount = history?.tokens(in: range) ?? 0
                        let known = history?.hasRecords == true
                        let partial = history?.partial(in: range) == true
                        let missingCounts = history?.hasMissingCounters(in: range) == true
                        let issue = missingCounts ? L10n.text("Missing counts") : (known ? L10n.text("Partial history") : (partial ? L10n.text("Incomplete read") : L10n.text("No records")))
                        VStack(spacing: 6) {
                            HStack {
                                Circle().fill(provider.tint).frame(width: 8, height: 8)
                                Text(provider.rawValue).font(.system(size: 13, weight: .medium))
                                Spacer()
                                if !known || partial {
                                    Text(issue).font(.caption2).foregroundStyle(.secondary)
                                        .help(missingCounts ? L10n.text("Some records have no token count. Only confirmed usage is shown.") : issue)
                                }
                                Text(known ? compactCount(amount) : "—").monospacedDigit()
                            }
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.secondary.opacity(0.12))
                                    if amount > 0 {
                                        Capsule().fill(provider.tint).frame(width: max(2, proxy.size.width * CGFloat(amount) / CGFloat(max(1, total.value))))
                                    }
                                }
                            }.frame(height: 3)
                        }
                    }
                }
                Divider()
                switch period {
                case .day: weekStrip(snapshot)
                case .week: weekList(snapshot)
                case .month: MonthCalendar(month: range, today: now, snapshot: snapshot, select: showDay)
                }
            } else {
                HStack { ProgressView().controlSize(.small); Text(L10n.text("Reading local usage…")).foregroundStyle(.secondary) }
                    .frame(maxWidth: .infinity, minHeight: 160)
            }

            Divider()
            HStack(spacing: 8) {
                if store.scanning { ProgressView().controlSize(.mini) }
                if let updated = store.snapshot?.updated {
                    Text(L10n.text("Local · Updated %@", updated.formatted(.dateTime.hour().minute().locale(L10n.locale))))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { store.refresh() } label: { Image(systemName: "arrow.clockwise") }
                    .disabled(store.scanning).help(L10n.text("Refresh now")).accessibilityLabel(L10n.text("Refresh now"))
                Button { NSApp.terminate(nil) } label: { Image(systemName: "power") }
                    .help(L10n.text("Quit TokenLedger")).accessibilityLabel(L10n.text("Quit TokenLedger"))
            }.buttonStyle(.borderless)
        }
        .padding(20).frame(width: period == .month ? 398 : 358).environment(\.locale, L10n.locale)
    }

    private func showDay(_ day: Date) {
        selected = reportingCalendar.isDate(day, inSameDayAs: now) ? nil : day
        period = .day
    }

    private func weekList(_ snapshot: Snapshot) -> some View {
        let days = reportingCalendar.usageDays(in: range, through: now)
        let rowHeight: CGFloat = 27
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(L10n.text("Daily usage this week"))
                Spacer()
                Text(days.count == 1 ? L10n.text("1 day") : L10n.text("%ld days", days.count))
            }.font(.caption).foregroundStyle(.secondary)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(days.reversed(), id: \.self) { day in
                        let amount = snapshot.amount(Period.day.range(day))
                        let value = amount.available ? (amount.partial ? "≥ " : "") + compactCount(amount.value) : "—"
                        Button { showDay(day) } label: {
                            HStack(spacing: 7) {
                                Text(dateText(day))
                                Text(day.formatted(.dateTime.weekday(.abbreviated).locale(L10n.locale)))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(value).monospacedDigit()
                                Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                            }
                            .font(.subheadline)
                            .frame(height: rowHeight)
                            .padding(.trailing, 6)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.text("%@, %@", dateText(day), L10n.text("%@ tokens", value)))
                        .accessibilityHint(L10n.text("Show usage by provider for this day"))
                    }
                }
            }
            .frame(height: CGFloat(min(days.count, 7)) * rowHeight)
            .id(range)
        }
    }

    private func weekStrip(_ snapshot: Snapshot) -> some View {
        let calendar = reportingCalendar
        let end = min(now, range.end.addingTimeInterval(-1))
        let days = (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: end)) }
        let values = days.map { snapshot.amount(Period.day.range($0)) }
        let peak = max(1, values.map(\.value).max() ?? 0)
        return VStack(alignment: .leading, spacing: 8) {
            Text(L10n.text("7 days through %@", dateText(end))).font(.caption).foregroundStyle(.secondary)
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(days.enumerated()), id: \.offset) { i, day in
                    let selectedDay = period == .day && calendar.isDate(day, inSameDayAs: range.start)
                    let usage = values[i].available ? L10n.text("%@ tokens", compactCount(values[i].value)) : L10n.text("No records")
                    let label = L10n.text("%@, %@", dateText(day), values[i].partial ? L10n.text("%@ · Partial data", usage) : usage)
                    Button { showDay(day) } label: {
                        VStack(spacing: 4) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(selectedDay ? Color.accentColor : Color.secondary.opacity(0.38))
                                .frame(height: 2 + 31 * CGFloat(values[i].value) / CGFloat(peak))
                                .frame(maxHeight: 33, alignment: .bottom)
                            Text(String(calendar.component(.day, from: day)))
                                .font(.caption2.monospacedDigit()).foregroundStyle(selectedDay ? .primary : .secondary)
                        }.frame(maxWidth: .infinity).contentShape(Rectangle())
                    }.buttonStyle(.plain).help(label).accessibilityLabel(label)
                }
            }
        }
    }
}
