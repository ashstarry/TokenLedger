import Foundation

func readClaude(_ file: URL) throws -> Reading {
    var result = Reading()
    let dates = LogDates()
    let keys = ["input_tokens", "output_tokens", "cache_read_input_tokens", "cache_creation_input_tokens"]
    let valid = try visitLines(file, marker: "\"usage\"") { row in
        guard row["type"] as? String == "assistant", let message = row["message"] as? Object,
              message["model"] as? String != "<synthetic>" else { return }
        guard let usage = message["usage"] as? Object else { return }
        guard let date = dates.parse(row["timestamp"]) else { result.unscopedGap = true; return }
        let present = keys.filter { usage[$0] != nil }
        let counts = present.compactMap { tokenCount(usage[$0]) }
        guard !counts.isEmpty, counts.count == present.count else { result.uncertainDates.append(date); return }
        let total = counts.reduce(0, +)
        guard total > 0 else { return }
        // One model response may be streamed into multiple assistant rows and replayed in another log.
        // Message IDs survive both. requestId is the secondary identity for legacy rows.
        guard let id = (message["id"] as? String) ?? (row["requestId"] as? String), !id.isEmpty else {
            result.uncertainDates.append(date); return
        }
        result.events.append(Event(id: id, date: date, tokens: total))
    }
    if !valid { result.unscopedGap = true }
    return result
}
