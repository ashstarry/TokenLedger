import Foundation
import Combine
import TokenCore

private actor ScanWorker {
    private let scanner = UsageScanner()
    func scan() -> Snapshot { scanner.scan() }
}

@MainActor
final class UsageStore: ObservableObject {
    @Published private(set) var snapshot: Snapshot?
    @Published private(set) var scanning = false
    static let shared = UsageStore()
    private let worker = ScanWorker()
    private var timer: AnyCancellable?

    func start() {
        guard timer == nil else { return }
        refresh()
        timer = Timer.publish(every: 60, on: .main, in: .common).autoconnect().sink { [weak self] _ in
            self?.refresh()
        }
    }

    func refresh() {
        guard !scanning else { return }
        scanning = true
        Task(priority: .utility) {
            snapshot = await worker.scan()
            scanning = false
        }
    }
}

enum Period: String, CaseIterable {
    case day = "Day", week = "Week", month = "Month"

    var label: String { L10n.text(rawValue) }
    var previousLabel: String {
        switch self {
        case .day: return L10n.text("Previous day")
        case .week: return L10n.text("Previous week")
        case .month: return L10n.text("Previous month")
        }
    }
    var nextLabel: String {
        switch self {
        case .day: return L10n.text("Next day")
        case .week: return L10n.text("Next week")
        case .month: return L10n.text("Next month")
        }
    }

    var component: Calendar.Component {
        switch self { case .day: return .day; case .week: return .weekOfYear; case .month: return .month }
    }

    func range(_ date: Date) -> DateInterval {
        reportingCalendar.dateInterval(of: component, for: date)!
    }
}

extension Snapshot {
    func amount(_ range: DateInterval) -> (value: Int64, available: Bool, partial: Bool) {
        let present = histories.values.filter(\.hasRecords)
        let partial = present.count < Provider.allCases.count || present.contains { $0.partial(in: range) }
        return (present.reduce(0) { $0 + $1.tokens(in: range) }, !present.isEmpty, partial)
    }
}

func compactCount(_ value: Int64) -> String {
    let units: [(Int64, String)] = L10n.isChinese
        ? [(100_000_000, "亿"), (10_000, "万")]
        : [(1_000_000_000, "B"), (1_000_000, "M"), (1_000, "K")]
    guard let (divisor, suffix) = units.first(where: { value >= $0.0 }) else { return String(value) }
    // Round down so a displayed lower bound remains valid.
    let whole = value / divisor
    let tenth = value % divisor / (divisor / 10)
    return (tenth == 0 ? String(whole) : "\(whole)\(L10n.locale.decimalSeparator ?? ".")\(tenth)") + suffix
}
