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
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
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

    @objc func refresh() {
        guard let tok = token() else { return show("–") }
        var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        req.setValue("Bearer \(tok)", forHTTPHeaderField: "Authorization")
        req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        URLSession.shared.dataTask(with: req) { data, _, _ in
            let json = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
            let w = json?["five_hour"] as? [String: Any]
            guard let used = w?["utilization"] as? Double else { return self.show("–") }
            var s = "\(Int((100 - used).rounded()))%"
            if let r = (w?["resets_at"] as? String)?.replacingOccurrences(of: #"\.\d+"#, with: "", options: .regularExpression),
               let d = ISO8601DateFormatter().date(from: r) {
                let m = max(0, Int(d.timeIntervalSinceNow / 60))
                s += m >= 60 ? " · \(m / 60)h\(m % 60)m" : " · \(m)m"
            }
            self.show(s)
        }.resume()
    }

    func show(_ s: String) { DispatchQueue.main.async { self.item.button?.title = s } }
}

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
