import XCTest
import SQLite3
@testable import TokenCore

final class UsageTests: XCTestCase {
    private var root: URL!
    private let stamp = "2024-05-16T19:30:00Z"
    private var day: Date { reportingCalendar.startOfDay(for: ISO8601DateFormatter().date(from: stamp)!) }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }

    private func file(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        return url
    }

    private func write(_ rows: [[String: Any]], to file: URL) throws {
        var bytes = Data()
        for row in rows { bytes.append(try JSONSerialization.data(withJSONObject: row)); bytes.append(10) }
        try bytes.write(to: file, options: .atomic)
    }

    private func codex(_ total: Int, _ increment: Int) -> [String: Any] {
        ["type": "event_msg", "timestamp": stamp, "payload": ["type": "token_count", "info": [
            "total_token_usage": ["total_tokens": total], "last_token_usage": ["total_tokens": increment]
        ]]]
    }

    func testCodexInheritedBaselineDuplicatesResetAndCacheInvalidation() throws {
        let f = try file(".codex/sessions/s.jsonl")
        let archive = try file(".codex/archived_sessions/s.jsonl")
        let rows = [codex(1000, 7), codex(1000, 7), codex(1020, 20), codex(4, 4)]
        try write(rows, to: f)
        try write(rows, to: archive)
        let scanner = UsageScanner(home: root, environment: [:])
        XCTAssertEqual(scanner.scan().histories[.codex]?.days[day], 31)
        try write(rows + [codex(14, 10)], to: f)
        XCTAssertEqual(scanner.scan().histories[.codex]?.days[day], 41)
    }

    func testClaudeStreamingCrossFileAndCache() throws {
        func claude(_ count: Int) -> [String: Any] {
            ["type": "assistant", "timestamp": stamp, "requestId": "request", "message": ["id": "message",
                "usage": ["input_tokens": 20, "output_tokens": count, "cache_read_input_tokens": 500,
                          "cache_creation_input_tokens": 30, "cache_creation": ["nested": 30]]]]
        }
        try write([claude(1), claude(50)], to: file(".claude/projects/p/s.jsonl"))
        try write([claude(50)], to: file(".claude/projects/p/subagents/a.jsonl"))
        let result = UsageScanner(home: root, environment: [:]).scan()
        XCTAssertEqual(result.histories[.claude]?.days[day], 600)
        XCTAssertEqual(result.histories[.antigravity]?.hasRecords, false)
    }

    // Wire fixtures for the two SQLite columns the reader actually consumes.
    private func varint(_ number: Int) -> [UInt8] {
        var n = number
        var bytes: [UInt8] = []
        while n >= 128 { bytes.append(UInt8(n & 127) | 128); n >>= 7 }
        bytes.append(UInt8(n))
        return bytes
    }
    private func num(_ key: Int, _ value: Int) -> [UInt8] { varint(key << 3) + varint(value) }
    private func msg(_ key: Int, _ bytes: [UInt8]) -> [UInt8] {
        varint(key << 3 | 2) + varint(bytes.count) + bytes
    }

    func testAntigravityRequestTimeAndOutputIncludesThinking() throws {
        let url = try file(".gemini/antigravity/conversations/test.db")
        var db: OpaquePointer?
        XCTAssertEqual(sqlite3_open(url.path, &db), SQLITE_OK)
        func sql(_ query: String) { XCTAssertEqual(sqlite3_exec(db, query, nil, nil, nil), SQLITE_OK) }
        func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02X", $0) }.joined() }
        sql("CREATE TABLE steps(metadata BLOB)")
        sql("CREATE TABLE gen_metadata(idx INTEGER, data BLOB)")
        let ts = Int(ISO8601DateFormatter().date(from: stamp)!.timeIntervalSince1970)
        let identity = [UInt8](arrayLiteral: 42)
        let stepID = msg(12, [1])
        let step = msg(1, num(1, ts)) + stepID + msg(9, msg(7, identity))
        let other = msg(1, num(1, ts - 172800)) + stepID + msg(9, msg(7, [43]) + num(2, 3))
        sql("INSERT INTO steps VALUES (X'\(hex(other))'), (X'\(hex(step))')")
        let usage = num(2, 50) + num(3, 7) + num(5, 100) + num(9, 5) + num(10, 2) + msg(7, identity)
        let packet = msg(4, [1]) + msg(1, msg(4, usage))
        sql("INSERT INTO gen_metadata VALUES (0, X'\(hex(packet))')")
        let missing = msg(4, [1]) + msg(1, msg(4, num(1, 9)))
        sql("INSERT INTO gen_metadata VALUES (1, X'\(hex(missing))')")
        let datedMissing = msg(1, msg(4, num(1, 9)) + msg(9, msg(4, num(1, ts))))
        sql("INSERT INTO gen_metadata VALUES (2, X'\(hex(datedMissing))')")
        XCTAssertEqual(sqlite3_close(db), SQLITE_OK)
        let history = UsageScanner(home: root, environment: [:]).scan().histories[.antigravity]!
        XCTAssertEqual(history.days[day], 157)
        XCTAssertEqual(history.days.values.reduce(0, +), 160)
        XCTAssertEqual(history.uncertainDays.count, 2)
        let today = reportingCalendar.dateInterval(of: .day, for: day)!
        let tomorrow = reportingCalendar.dateInterval(of: .day, for: today.end)!
        XCTAssertTrue(history.hasMissingCounters(in: today))
        XCTAssertTrue(history.partial(in: today))
        XCTAssertFalse(history.hasMissingCounters(in: tomorrow))
        XCTAssertFalse(history.partial(in: tomorrow))
        XCTAssertFalse(history.unscopedGap)
        XCTAssertThrowsError(try Proto(Data([0x12, 0xff])))
    }
}
