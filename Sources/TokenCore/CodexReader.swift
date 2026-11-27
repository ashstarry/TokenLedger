import Foundation

func readCodex(_ file: URL) throws -> Reading {
    var result = Reading()
    var previous: Int64?
    let dates = LogDates()
    let valid = try visitLines(file, marker: "\"token_count\"") { row in
        guard row["type"] as? String == "event_msg", let payload = row["payload"] as? Object,
              payload["type"] as? String == "token_count", let info = payload["info"] as? Object else { return }
        let current = tokenCount((info["total_token_usage"] as? Object)?["total_tokens"])
        let last = tokenCount((info["last_token_usage"] as? Object)?["total_tokens"])
        let old = previous
        if let current { previous = current }
        if let current, old == current { return } // repeated quota/usage notification
        guard let date = dates.parse(row["timestamp"]) else { result.unscopedGap = true; return }

        // The first cumulative value can include an inherited thread. Charge its last request only.
        let delta: Int64?
        if let current, let old, current > old { delta = current - old }
        else { delta = last }
        guard let delta else { result.uncertainDates.append(date); return }
        guard delta > 0 else { return }
        let time = row["timestamp"] as? String ?? ""
        // Replayed events in copied transcripts preserve their timestamp and counters.
        let key = "\(time)|\(current ?? -1)|\(delta)"
        result.events.append(Event(id: key, date: date, tokens: delta))
        if current == nil { previous = nil }
    }
    if !valid { result.unscopedGap = true }
    return result
}
