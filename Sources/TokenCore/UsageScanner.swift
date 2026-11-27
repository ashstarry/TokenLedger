import Foundation

private struct Stamp: Equatable {
    let inode: UInt64
    let size: UInt64
    let modified: Date

    init?(_ file: URL) {
        guard let info = try? FileManager.default.attributesOfItem(atPath: file.path),
              let date = info[.modificationDate] as? Date,
              let inode = info[.systemFileNumber] as? UInt64, let size = info[.size] as? UInt64 else { return nil }
        self.inode = inode; self.size = size; self.modified = date
    }
}

private struct FileVersion: Equatable {
    let main: Stamp
    let wal: Stamp?

    init?(_ file: URL) {
        guard let stamp = Stamp(file) else { return nil }
        main = stamp
        wal = file.pathExtension == "db" ? Stamp(URL(fileURLWithPath: file.path + "-wal")) : nil
    }
}

// One scanner is owned by one serial worker. Its cache contains only numeric events and their identities.
public final class UsageScanner {
    private let home: URL
    private let environment: [String: String]
    private var cache: [URL: (FileVersion, Reading)] = [:]
    private var timeZone: TimeZone?

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser,
                environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.home = home
        self.environment = environment
    }

    private func directory(_ key: String, _ fallback: String) -> URL {
        guard let custom = environment[key], custom.hasPrefix("/") else { return home.appendingPathComponent(fallback) }
        return URL(fileURLWithPath: custom, isDirectory: true)
    }

    private func sources(_ provider: Provider) -> [(URL, Bool)] {
        switch provider {
        case .codex:
            let root = directory("CODEX_HOME", ".codex")
            return ["sessions", "archived_sessions"].map { (root.appendingPathComponent($0), true) }
        case .claude:
            return [(directory("CLAUDE_CONFIG_DIR", ".claude").appendingPathComponent("projects"), true)]
        case .antigravity:
            let root = directory("GEMINI_CLI_HOME", ".gemini")
            return ["antigravity/conversations", "antigravity-cli/conversations", "antigravity"].map {
                (root.appendingPathComponent($0), false)
            }
        }
    }

    public func scan() -> Snapshot {
        let calendar = reportingCalendar
        if timeZone != calendar.timeZone { cache.removeAll(); timeZone = calendar.timeZone }
        var alive: Set<URL> = []
        var histories: [Provider: ProviderHistory] = [:]
        for provider in Provider.allCases {
            var history = ProviderHistory()
            var events: [String: Event] = [:]
            var visited: Set<URL> = []
            for (root, recursive) in sources(provider) {
                let fm = FileManager.default
                guard fm.fileExists(atPath: root.path) else { continue }
                let options: FileManager.DirectoryEnumerationOptions = recursive ? [.skipsHiddenFiles] : [.skipsHiddenFiles, .skipsSubdirectoryDescendants]
                guard let files = fm.enumerator(at: root, includingPropertiesForKeys: nil, options: options,
                                                errorHandler: { _, _ in history.unscopedGap = true; return true }) else {
                    history.unscopedGap = true; continue
                }
                for case let file as URL in files {
                    guard file.pathExtension == (provider == .antigravity ? "db" : "jsonl"),
                          file.lastPathComponent != "conversation_summaries.db", visited.insert(file).inserted else { continue }
                    alive.insert(file)
                    do {
                        guard let version = FileVersion(file) else { throw ReadError.unreadable }
                        let reading: Reading
                        if let saved = cache[file], saved.0 == version { reading = saved.1 }
                        else {
                            switch provider {
                            case .codex: reading = try readCodex(file)
                            case .claude: reading = try readClaude(file)
                            case .antigravity: reading = try readAntigravity(file)
                            }
                            // A writer racing this scan will be read again at the next refresh.
                            if version == FileVersion(file) { cache[file] = (version, reading) }
                        }
                        history.unscopedGap = history.unscopedGap || reading.unscopedGap
                        history.missingCounterDays.formUnion(reading.missingCounterDays)
                        for date in reading.uncertainDates { history.uncertainDays.insert(calendar.startOfDay(for: date)) }
                        for event in reading.events {
                            if var old = events[event.id] {
                                old.date = min(old.date, event.date)
                                old.tokens = max(old.tokens, event.tokens)
                                events[event.id] = old
                            } else { events[event.id] = event }
                        }
                    } catch { history.unscopedGap = true }
                }
            }
            for event in events.values {
                history.days[calendar.startOfDay(for: event.date), default: 0] += event.tokens
            }
            history.hasRecords = !events.isEmpty
            histories[provider] = history
        }
        cache = cache.filter { alive.contains($0.key) }
        return Snapshot(updated: Date(), histories: histories)
    }
}
