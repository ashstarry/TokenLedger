import Foundation
import SQLite3

private final class ConversationDB {
    private var handle: OpaquePointer?

    init(_ file: URL) throws {
        let fm = FileManager.default
        let hasWAL = fm.fileExists(atPath: file.path + "-wal")
        if hasWAL && !fm.fileExists(atPath: file.path + "-shm") { throw ReadError.unreadable }
        let uri = file.absoluteString + (hasWAL ? "?mode=ro" : "?mode=ro&immutable=1")
        guard sqlite3_open_v2(uri, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_URI, nil) == SQLITE_OK else {
            sqlite3_close(handle); throw ReadError.unreadable
        }
        sqlite3_busy_timeout(handle, 350)
        if sqlite3_exec(handle, "BEGIN", nil, nil, nil) != SQLITE_OK {
            sqlite3_close(handle); throw ReadError.unreadable
        }
    }

    deinit { sqlite3_close(handle) }

    func rows(_ sql: String, _ row: (OpaquePointer) -> Void) throws {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw ReadError.unreadable
        }
        defer { sqlite3_finalize(statement) }
        while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW: row(statement)
            case SQLITE_DONE: return
            default: throw ReadError.unreadable
            }
        }
    }
}

private func data(_ statement: OpaquePointer, _ column: Int32) -> Data? {
    guard let pointer = sqlite3_column_blob(statement, column) else { return nil }
    return Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, column)))
}

private struct StepKey: Hashable {
    let step: Data
    let response: Data
}

// An input cache hit is a separate bucket. Output field 3 includes fields 9 and 10.
private func generationTokens(_ usage: Proto) throws -> Int64? {
    let counts = [2, 3, 5, 9, 10].compactMap(usage.integer)
    guard !counts.isEmpty else { return nil }
    guard counts.allSatisfy({ $0 < 1_000_000_000_000_000 }) else { throw ReadError.invalid }
    let output = usage.integer(3) ?? ((usage.integer(9) ?? 0) + (usage.integer(10) ?? 0))
    return Int64((usage.integer(2) ?? 0) + (usage.integer(5) ?? 0) + output)
}

func readAntigravity(_ file: URL) throws -> Reading {
    let db = try ConversationDB(file)
    var result = Reading()
    var stepDates: [Data: Set<Date>] = [:]
    var requestDates: [StepKey: Set<Date>] = [:]
    let conversation = file.deletingPathExtension().lastPathComponent
    func responseID(_ response: Data) -> String { conversation + "|" + response.base64EncodedString() }
    var stepEvents: [String: Event] = [:]
    var haveSteps = false
    try db.rows("SELECT 1 FROM sqlite_master WHERE type='table' AND name='steps'") { _ in haveSteps = true }
    if haveSteps {
        try db.rows("SELECT metadata FROM steps") { statement in
            guard let bytes = data(statement, 0), let packet = try? Proto(bytes),
                  let step = packet.blob(12), let date = try? packet.child(1)?.timestamp() else { return }
            stepDates[step, default: []].insert(date)
            if let usage = try? packet.child(9), let response = usage.blob(7), !response.isEmpty {
                requestDates[StepKey(step: step, response: response), default: []].insert(date)
                do {
                    if let tokens = try generationTokens(usage) {
                        let key = responseID(response)
                        let event = Event(id: key, date: date, tokens: tokens)
                        if let old = stepEvents[key], old.tokens != tokens {
                            result.uncertainDates.append(date)
                            stepEvents[key] = old.tokens >= tokens ? old : event
                        } else { stepEvents[key] = event }
                    }
                } catch { result.uncertainDates.append(date) }
            }
        }
    }

    let calendar = reportingCalendar
    try db.rows("SELECT idx, data FROM gen_metadata") { statement in
        do {
            guard let bytes = data(statement, 1) else { throw ReadError.invalid }
            let packet = try Proto(bytes)
            guard let model = try packet.child(1) else { throw ReadError.invalid }
            let usage = try model.child(4)
            let response = usage?.blob(7)
            var date = try model.child(9)?.child(4)?.timestamp()
            var candidates: Set<Date> = []
            if date == nil, let step = packet.blob(4) {
                candidates = stepDates[step] ?? []
                if let response, let exact = requestDates[StepKey(step: step, response: response)] {
                    candidates = exact
                }
                // For daily totals different timestamps on the same local day are equivalent.
                if let first = candidates.first,
                   candidates.allSatisfy({ calendar.isDate($0, inSameDayAs: first) }) { date = first }
            }
            func markGap() {
                if let date { result.uncertainDates.append(date) }
                else if !candidates.isEmpty { result.uncertainDates.append(contentsOf: candidates) }
                else { result.unscopedGap = true }
            }
            guard let date else { markGap(); return }
            guard let usage, let tokens = try generationTokens(usage) else {
                result.missingCounterDays.insert(calendar.startOfDay(for: date))
                return
            }
            let key = response.map(responseID) ?? (conversation + "|row:" + String(sqlite3_column_int64(statement, 0)))
            if let stepEvent = stepEvents.removeValue(forKey: key), stepEvent.tokens != tokens {
                markGap()
                result.events.append(Event(id: key, date: date, tokens: min(tokens, stepEvent.tokens)))
            } else {
                result.events.append(Event(id: key, date: date, tokens: tokens))
            }
        } catch {
            result.unscopedGap = true
        }
    }
    // Some completed requests have counters only in steps. Matching response IDs were consumed above.
    result.events.append(contentsOf: stepEvents.values)
    return result
}
