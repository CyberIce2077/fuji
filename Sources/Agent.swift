import AppKit

// Optional background mode, started at login by a LaunchAgent: lights off on lock, display sleep,
// system sleep and shutdown; back on at unlock/wake and at the next login. The keyboard has no
// idle/sleep setting of its own, so "off" is brightness 0, with the lit settings parked in UserDefaults.
enum Agent {
    static let label = "io.github.cyberice2077.fuji.agent"
    static let parkedKey = "parkedLighting" // [effect, brightness, 0xff, flags, r, g, b]
    static let savedKey = "savedSettings" // [effect, 6 params, 218 keymap], written on Save to Keyboard
    static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var installed: Bool { FileManager.default.fileExists(atPath: plist.path) }
    static var locked = false

    static func off() {
        guard UserDefaults.standard.data(forKey: parkedKey) == nil, let kb = try? Keyboard(),
              let effect = try? kb.currentEffect(), var p = try? kb.params(effect) else { return }
        UserDefaults.standard.set(Data([effect] + p), forKey: parkedKey)
        p[0] = 0
        try? kb.setLighting(effect, p)
    }

    static func on(restoring: Bool = false) {
        guard !locked, let kb = try? Keyboard() else { return }
        if let d = UserDefaults.standard.data(forKey: parkedKey), d.count == 7 {
            let b = [UInt8](d)
            guard (try? kb.setLighting(b[0], Array(b[1...]))) != nil else { return }
            UserDefaults.standard.removeObject(forKey: parkedKey)
        }
        if restoring { restore(kb) }
    }

    // The keyboard has been seen dropping back to factory rainbow after a reboot,
    // so rewrite the last saved settings whenever the keyboard no longer matches them.
    static func restore(_ kb: Keyboard) {
        guard let d = UserDefaults.standard.data(forKey: savedKey), d.count == 225,
              let e = try? kb.currentEffect(), let p = try? kb.params(e), let m = try? kb.keymap() else { return }
        let s = [UInt8](d)
        guard [e] + p + m != s else { return }
        try? kb.setLighting(s[0], Array(s[1..<7]))
        try? kb.setKeymap(Array(s[7...]))
    }

    // USB can take a moment to come back after wake, so try again shortly after.
    static func onSoon(restoring: Bool = false) {
        on(restoring: restoring)
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { on(restoring: restoring) }
    }

    static func run() -> Never {
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.willPowerOffNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { _ in off() }
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in onSoon(restoring: true) }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in onSoon() }
        let dn = DistributedNotificationCenter.default()
        dn.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in locked = true; off() }
        dn.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in locked = false; onSoon() }
        onSoon(restoring: true) // login: undo the shutdown lights-off, and any reset during the reboot
        NSApplication.shared.setActivationPolicy(.prohibited)
        NSApplication.shared.run()
        exit(0)
    }

    static func setInstalled(_ enable: Bool) throws {
        let domain = "gui/\(getuid())"
        if enable {
            let dict: [String: Any] = ["Label": label, "ProgramArguments": [Bundle.main.executablePath!, "--agent"],
                                       "RunAtLoad": true, "KeepAlive": true]
            try FileManager.default.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
            try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0).write(to: plist)
            try launchctl("bootstrap", domain, plist.path)
        } else {
            try? launchctl("bootout", "\(domain)/\(label)")
            try FileManager.default.removeItem(at: plist)
        }
    }

    static func launchctl(_ args: String...) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/launchctl")
        p.arguments = args
        try p.run()
        p.waitUntilExit()
        guard p.terminationStatus == 0 else { throw Failure(description: "launchctl \(args[0]) failed (\(p.terminationStatus)).") }
    }
}
