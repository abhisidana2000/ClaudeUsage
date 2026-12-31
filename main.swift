import AppKit
import SwiftUI

struct CostView: View {
    var today = "…", month = "…", monthLabel = Costs.monthLabel()

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 24) {
                amount("Today", today)
                amount(monthLabel, month)
            }
            Text("Claude Code at API prices").font(.system(size: 11)).foregroundStyle(.primary.opacity(0.7))
        }
        .padding(.horizontal, 16).padding(.vertical, 8)
        .fixedSize()
    }

    func amount(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.system(size: 12, weight: .medium)).foregroundStyle(.primary.opacity(0.7))
            Text(value).font(.system(size: 20, weight: .semibold)).monospacedDigit().foregroundStyle(.primary)
        }
        .accessibilityElement(children: .combine)
    }
}

final class App: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    func applicationDidFinishLaunching(_ n: Notification) {
        item.button?.title = "…"
        let menu = NSMenu()
        // A custom view, because macOS greys out plain items that have no action.
        let costItem = NSMenuItem()
        costItem.view = costView
        costView.frame.size = costView.fittingSize
        menu.addItem(costItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Refresh", action: #selector(refreshAll), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        refreshAll()
        // The usage endpoint returns 429 if polled every minute; fetch every 5 min, tick the countdown every minute.
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.render() }
        Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.refreshCosts() }
    }

    var left: Int?
    var reset: Date?

    let costView = NSHostingView(rootView: CostView())
    let costs = Costs()
    let costQueue = DispatchQueue(label: "costs", qos: .utility)

    func refreshCosts() {
        costQueue.async {
            self.costs.scan()
            // "+" marks a total that leaves out a model missing from the price table.
            let plus = self.costs.unpriced.isEmpty ? "" : "+"
            func usd(_ v: Double) -> String { v.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US"))) + plus }
            let view = CostView(today: usd(self.costs.today()), month: usd(self.costs.month()))
            DispatchQueue.main.async {
                self.costView.rootView = view
                self.costView.frame.size = self.costView.fittingSize
            }
        }
    }

    // Claude Code keeps its OAuth token in the login keychain.
    func token() -> String? {
        let p = Process(), pipe = Pipe()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        p.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
        p.standardOutput = pipe
        try? p.run(); p.waitUntilExit()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        return (json?["claudeAiOauth"] as? [String: Any])?["accessToken"] as? String
    }

    @objc func refreshAll() {
        refresh()
        refreshCosts()
    }

    func refresh() {
        guard let tok = token() else { return render() }
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        // ponytail: hardcoded version; the default CFNetwork user agent gets 429s.
        req.setValue("claude-code/2.1.330", forHTTPHeaderField: "User-Agent")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let w = json?["five_hour"] as? [String: Any]
            // On failure (e.g. 429) keep the last good value.
            if let used = w?["utilization"] as? Double {
                let r = (w?["resets_at"] as? String)?.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression)
                DispatchQueue.main.async {
                    self.left = Int((100 - used).rounded())
                    self.reset = r.flatMap { ISO8601DateFormatter().date(from: $0) }
                }
            }
            DispatchQueue.main.async { self.render() }
        }.resume()
    }

    func render() {
        guard let left else { item.button?.title = "–"; return }
        var s = "\(left)%"
        if let reset {
            let m = Int(reset.timeIntervalSinceNow / 60)
            // Past the reset the cached % is stale; the next fetch will correct it.
            if m >= 0 { s += m >= 60 ? " · \(m / 60)h\(m % 60)m" : " · \(m)m" }
        }
        var attrs: [NSAttributedString.Key: Any] = [.font: NSFont.menuBarFont(ofSize: 0)]
        if left < 20 { attrs[.foregroundColor] = NSColor.systemRed }
        item.button?.attributedTitle = NSAttributedString(string: s, attributes: attrs)
    }
}

if CommandLine.arguments.contains("--check") { Costs.check(); exit(0) }

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
