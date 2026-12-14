// Focus Guard: a menu-bar agent that hands focus back to you when a window started by a Claude Code session takes it.
//
// How it decides: on every app activation it walks the new app's parent processes. If one of them is a Claude Code
// CLI process (an executable named exactly `claude`), the app was started by a session (a test, a game run, a
// Playwright Electron window). Unless you clicked it in the last second, focus goes straight back to the app you were
// in before. Apps you open yourself (Dock, Finder, Spotlight, `open`) have launchd as their parent, so they're never touched.
//
// Build: ./build.sh  ·  Start at login: ./install-login.sh  ·  Log: ~/Library/Logs/FocusGuard.log  ·  Pause: menu-bar item, or `touch ~/.focus-guard-paused`
import AppKit
import ApplicationServices
import Darwin

let logURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/FocusGuard.log")
let pauseFile = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".focus-guard-paused").path

func log(_ s: String) {
    let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
    if let h = try? FileHandle(forWritingTo: logURL) { h.seekToEndOfFile(); h.write(line.data(using: .utf8)!); try? h.close() }
    else { try? line.write(to: logURL, atomically: true, encoding: .utf8) }
}

func parentPid(_ pid: pid_t) -> pid_t? {
    var info = kinfo_proc(); var size = MemoryLayout<kinfo_proc>.stride
    var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
    guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
    let p = info.kp_eproc.e_ppid
    return p > 1 ? p : nil
}

func execName(_ pid: pid_t) -> String {
    var buf = [CChar](repeating: 0, count: 4096)
    guard proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 else { return "" }
    return (String(cString: buf) as NSString).lastPathComponent
}

/// True when some ancestor of `pid` is a Claude Code CLI process.
func startedByClaudeSession(_ pid: pid_t) -> Bool {
    var p: pid_t? = parentPid(pid); var hops = 0
    while let cur = p, hops < 40 {
        if execName(cur) == "claude" { return true }
        p = parentPid(cur); hops += 1
    }
    return false
}

final class Guard: NSObject, NSApplicationDelegate {
    var item: NSStatusItem!
    var lastUserApp: NSRunningApplication?
    var lastClick = Date.distantPast
    var bounced: [String] = []
    var count = 0
    var verdicts: [pid_t: Bool] = [:]
    var on: Bool {
        get { !UserDefaults.standard.bool(forKey: "off") }
        set { UserDefaults.standard.set(!newValue, forKey: "off"); refresh() }
    }
    var paused: Bool { !on || FileManager.default.fileExists(atPath: pauseFile) }

    func applicationDidFinishLaunching(_ n: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        lastUserApp = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(activated(_:)),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didTerminateApplicationNotification,
            object: nil, queue: .main) { [weak self] n in
            if let a = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { self?.verdicts[a.processIdentifier] = nil }
        }
        NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.lastClick = Date() }
        // Ask once for Accessibility: it is the reliable way to hand focus back on macOS 14+.
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        log("started; accessibility=\(AXIsProcessTrusted())")
        refresh()
    }

    @objc func activated(_ n: Notification) {
        guard let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication else { return }
        let pid = app.processIdentifier
        if pid == getpid() { return }
        let fromSession = verdicts[pid] ?? { let v = startedByClaudeSession(pid); verdicts[pid] = v; return v }()
        if !fromSession { lastUserApp = app; return }
        let name = app.localizedName ?? app.executableURL?.lastPathComponent ?? "pid \(pid)"
        if paused { log("let through (paused): \(name)"); return }
        if Date().timeIntervalSince(lastClick) < 1.0 { log("let through (you clicked): \(name)"); return }
        guard let back = lastUserApp, !back.isTerminated else { return }
        handBack(to: back)
        count += 1
        bounced.insert("\(name) → \(back.localizedName ?? "?")", at: 0); bounced = Array(bounced.prefix(8))
        log("bounced \(name) (pid \(pid)) → \(back.localizedName ?? "?")")
        refresh()
    }

    func handBack(to app: NSRunningApplication) {
        if AXIsProcessTrusted() {
            let el = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetAttributeValue(el, kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        }
        app.activate(options: [])
        // A window shown a moment later can steal again: check once more.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            if let f = NSWorkspace.shared.frontmostApplication, f != app, self.verdicts[f.processIdentifier] == true,
               Date().timeIntervalSince(self.lastClick) > 1.0, !self.paused {
                if AXIsProcessTrusted() {
                    AXUIElementSetAttributeValue(AXUIElementCreateApplication(app.processIdentifier),
                        kAXFrontmostAttribute as CFString, kCFBooleanTrue)
                }
                app.activate(options: [])
            }
        }
    }

    func refresh() {
        item.button?.title = paused ? "◌" : "◉"
        item.button?.toolTip = "Focus Guard"
        let m = NSMenu()
        m.addItem(withTitle: paused ? "Focus Guard: paused, test windows can take focus" : "Focus Guard: on, test windows stay out of your way", action: nil, keyEquivalent: "")
        let t = NSMenuItem(title: on ? "Pause (let test windows take focus)" : "Turn back on", action: #selector(toggle), keyEquivalent: "")
        t.target = self; m.addItem(t)
        if FileManager.default.fileExists(atPath: pauseFile) { m.addItem(withTitle: "Paused by ~/.focus-guard-paused", action: nil, keyEquivalent: "") }
        if !AXIsProcessTrusted() {
            let a = NSMenuItem(title: "Allow Accessibility (more reliable)…", action: #selector(openAX), keyEquivalent: ""); a.target = self; m.addItem(a)
        }
        m.addItem(.separator())
        m.addItem(withTitle: "Sent back today: \(count)", action: nil, keyEquivalent: "")
        for b in bounced { m.addItem(withTitle: "  " + b, action: nil, keyEquivalent: "") }
        m.addItem(.separator())
        let lg = NSMenuItem(title: "Open log", action: #selector(openLog), keyEquivalent: ""); lg.target = self; m.addItem(lg)
        let q = NSMenuItem(title: "Quit Focus Guard", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"); m.addItem(q)
        item.menu = m
    }
    @objc func toggle() { on.toggle() }
    @objc func openLog() { NSWorkspace.shared.open(logURL) }
    @objc func openAX() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
}

let app = NSApplication.shared
let delegate = Guard()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
