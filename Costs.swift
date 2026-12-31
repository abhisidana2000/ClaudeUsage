import Foundation

/// Sums what Claude Code usage would cost at API list prices, per local day, from ~/.claude/projects logs.
final class Costs {
    // $/MTok (input, cache read). Output is 5x input; cache writes are 1.25x (5 min) and 2x (1 h).
    // ponytail: hardcoded from platform.claude.com/docs/en/about-claude/pricing; add new models here.
    static let prices: [String: (input: Double, read: Double)] = [
        "claude-fable-5-2": (8, 0.2), "claude-fable-5-1": (10, 0.25), "claude-fable-5": (10, 1),
        "claude-opus-5-6": (4, 0.2), "claude-opus-5-5": (4, 0.2), "claude-opus-5": (5, 0.5),
        "claude-opus-4-8": (5, 0.5), "claude-opus-4-7": (5, 0.5), "claude-opus-4-6": (5, 0.5), "claude-opus-4-5": (5, 0.5),
        "claude-sonnet-5-6": (2, 0.1), "claude-sonnet-5-5": (2, 0.1), "claude-sonnet-5": (2, 0.2),
        "claude-sonnet-4-6": (3, 0.3), "claude-sonnet-4-5": (3, 0.3),
        "claude-haiku-5-5": (0.1, 0.01), "claude-haiku-4-5": (1, 0.1),
    ]

    private(set) var byDay: [Date: Double] = [:]
    private(set) var unpriced: Set<String> = []
    private var offsets: [String: Int] = [:]
    private var seen: Set<String> = []
    private let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Reads whatever was appended to this month's logs since the last call.
    func scan() {
        let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
        let month = Calendar.current.dateInterval(of: .month, for: Date())!.start
        let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
        guard let files = FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys) else { return }
        for case let url as URL in files where url.pathExtension == "jsonl" {
            guard let v = try? url.resourceValues(forKeys: Set(keys)),
                  let modified = v.contentModificationDate, modified >= month, let size = v.fileSize else { continue }
            var start = offsets[url.path] ?? 0
            if size < start { start = 0 }
            if size == start { continue }
            autoreleasepool {
                guard let h = try? FileHandle(forReadingFrom: url), (try? h.seek(toOffset: UInt64(start))) != nil,
                      let data = try? h.readToEnd(), let end = data.lastIndex(of: 10) else { return }
                for line in data[...end].split(separator: 10) { add(line) }
                offsets[url.path] = start + end + 1  // a half-written last line waits for the next scan
            }
        }
    }

    func add(_ line: Data) {
        guard line.withUnsafeBytes({ memmem($0.baseAddress!, $0.count, #""usage""#, 7) }) != nil,
              let d = try? JSONSerialization.jsonObject(with: line) as? [String: Any], d["type"] as? String == "assistant",
              let m = d["message"] as? [String: Any], let usage = m["usage"] as? [String: Any],
              let model = m["model"] as? String, model != "<synthetic>",
              // One message is logged once per content block, and again in resumed sessions.
              let id = m["id"] as? String, seen.insert(id).inserted,
              let date = (d["timestamp"] as? String).flatMap(iso.date) else { return }
        // Top-level totals leave out advisor calls, which run on another model.
        var parts = usage["iterations"] as? [[String: Any]] ?? []
        if parts.isEmpty { parts = [usage] }
        let fast = usage["speed"] as? String == "fast"
        let cost = parts.reduce(0) { $0 + price($1, model: $1["model"] as? String ?? model, fast: fast) }
        byDay[Calendar.current.startOfDay(for: date), default: 0] += cost
    }

    private func price(_ u: [String: Any], model: String, fast: Bool) -> Double {
        let name = model.replacingOccurrences(of: #"-\d{8}$"#, with: "", options: .regularExpression)
        guard let p = Self.prices[name] else { unpriced.insert(name); return 0 }
        func n(_ d: [String: Any]?, _ k: String) -> Double { (d?[k] as? NSNumber)?.doubleValue ?? 0 }
        let input = n(u, "input_tokens"), read = n(u, "cache_read_input_tokens"), write = n(u, "cache_creation_input_tokens")
        let hour = n(u["cache_creation"] as? [String: Any], "ephemeral_1h_input_tokens")
        let cost = (input + (write - hour) * 1.25 + hour * 2 + n(u, "output_tokens") * 5) * p.input + read * p.read
        let long = name == "claude-haiku-5-5" && input + read + write > 100_000
        return cost / 1e6 * (fast ? 2 : 1) * (long ? 5 : 1)
    }

    func today(_ now: Date = Date()) -> Double { byDay[Calendar.current.startOfDay(for: now)] ?? 0 }

    func month(_ now: Date = Date()) -> Double {
        byDay.filter { Calendar.current.isDate($0.key, equalTo: now, toGranularity: .month) }.values.reduce(0, +)
    }

    /// "Dec 1–15" on the 15th, "Dec 1" on the 1st.
    static func monthLabel(_ now: Date = Date()) -> String {
        let day = Calendar.current.component(.day, from: now)
        let f = DateFormatter()
        f.dateFormat = "MMM"
        return f.string(from: now) + (day == 1 ? " 1" : " 1–\(day)")
    }

    /// Run with `ClaudeUsage --check`.
    static func check() {
        let c = Costs()
        func log(_ id: String, _ time: String, _ usage: String, model: String = "claude-opus-5-6") {
            c.add(Data(#"{"type":"assistant","timestamp":"\#(time)","message":{"id":"\#(id)","model":"\#(model)","usage":\#(usage)}}"#.utf8))
        }
        func near(_ a: Double, _ b: Double) { precondition(abs(a - b) < 1e-9, "\(a) != \(b)") }
        let now = c.iso.date(from: "2026-12-15T12:00:00.000Z")!
        let million = #"{"input_tokens":1000000,"output_tokens":1000000}"#
        log("a", "2026-12-15T12:00:00.000Z", million)
        log("a", "2026-12-15T12:00:00.000Z", million)  // duplicate
        near(c.today(now), 24)
        log("b", "2026-12-03T12:00:00.000Z", #"{"cache_read_input_tokens":1000000,"cache_creation_input_tokens":2000000,"cache_creation":{"ephemeral_1h_input_tokens":1000000}}"#)
        near(c.month(now), 24 + 0.2 + 5 + 8)
        log("c", "2026-11-15T12:00:00.000Z", million)  // last month
        log("d", "2026-12-15T12:00:00.000Z", #"{"input_tokens":1,"iterations":[{"output_tokens":1000000},{"model":"claude-fable-5-2","input_tokens":1000000}]}"#)
        near(c.today(now), 24 + 20 + 8)
        near(c.month(now), 24 + 13.2 + 28)
        log("e", "2026-12-15T12:00:00.000Z", million, model: "claude-new-9")
        precondition(c.unpriced == ["claude-new-9"])
        precondition(monthLabel(now).hasSuffix(" 1–15"))

        let real = Costs()
        var t = Date()
        real.scan()
        print("ok; first scan \(Date().timeIntervalSince(t))s")
        t = Date()
        real.scan()
        print("rescan \(Date().timeIntervalSince(t))s; today \(real.today()), \(monthLabel()) \(real.month()), unpriced \(real.unpriced)")
    }
}
