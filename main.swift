import AppKit

final class App: NSObject, NSApplicationDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    func applicationDidFinishLaunching(_ n: Notification) {
        item.button?.title = "…"
        let menu = NSMenu()
        menu.addItem(withTitle: "Refresh", action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = menu
        refresh()
        // The usage endpoint returns 429 if polled every minute; fetch every 5 min, tick the countdown every minute.
        Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in self?.refresh() }
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.render() }
    }

    var left: Int?
    var reset: Date?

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

    @objc func refresh() {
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

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
