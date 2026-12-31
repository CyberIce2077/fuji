import AppKit
import IOKit.hid

// Optional background mode, started at login by a LaunchAgent: lights off on lock, display sleep,
// system sleep and shutdown; back on, with the last saved settings, at login, unlock, wake and whenever
// the keyboard is plugged in (e.g. through a dock). The keyboard has no
// idle/sleep setting of its own, so "off" is brightness 0, with the lit settings parked in UserDefaults.
enum Agent {
    static let label = "io.github.cyberice2077.fuji.agent"
    static let parkedKey = "parkedLighting" // [effect, brightness, 0xff, flags, r, g, b]
    static let savedKey = "savedSettings" // [effect, 6 params, 218 keymap], written on every change in the window
    static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var installed: Bool { FileManager.default.fileExists(atPath: plist.path) }
    static var locked = false
    static let hotplug = IOHIDManagerCreate(kCFAllocatorDefault, 0)

    static func off() {
        guard UserDefaults.standard.data(forKey: parkedKey) == nil, let kb = try? Keyboard(),
              let effect = try? kb.currentEffect(), var p = try? kb.params(effect) else { return }
        UserDefaults.standard.set(Data([effect] + p), forKey: parkedKey)
        p[0] = 0
        try? kb.setLighting(effect, p)
    }

    static func on() {
        guard !locked, let kb = try? Keyboard() else { return }
        if let d = UserDefaults.standard.data(forKey: parkedKey), d.count == 7 {
            let b = [UInt8](d)
            guard (try? kb.setLighting(b[0], Array(b[1...]))) != nil else { return }
            UserDefaults.standard.removeObject(forKey: parkedKey)
        }
        try? restore(kb)
    }

    // The keyboard has been seen dropping back to factory rainbow after losing power (reboot, undocking),
    // so rewrite the last saved settings whenever the keyboard no longer matches them.
    static func restore(_ kb: Keyboard) throws {
        guard let d = UserDefaults.standard.data(forKey: savedKey), d.count == 225 else { return }
        let e = try kb.currentEffect(), p = try kb.params(e), m = try kb.keymap()
        let s = [UInt8](d)
        if [e] + p != Array(s[..<7]) { try kb.setLighting(s[0], Array(s[1..<7])) }
        if m != Array(s[7...]) { try kb.setKeymap(Array(s[7...])) }
    }

    // USB can take a moment to come back after wake, so try again shortly after.
    static func onSoon() {
        on()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { on() }
    }

    // The helper shares Fuji's bundle, so macOS thinks Fuji is already open and sends clicks on its icon
    // here, turning the helper into a windowless Dock app. Pass them on to a real instance and hide again.
    final class Delegate: NSObject, NSApplicationDelegate {
        func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
            let mine = NSRunningApplication.current
            let window = NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier!)
                .first { $0 != mine }
            let config = NSWorkspace.OpenConfiguration()
            config.createsNewApplicationInstance = true
            if let window {
                sender.yieldActivation(to: window)
                window.activate(from: mine)
            } else {
                NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config)
            }
            sender.setActivationPolicy(.prohibited)
            return false
        }
    }
    static let delegate = Delegate()

    static func run() -> Never {
        let ws = NSWorkspace.shared.notificationCenter
        for n in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.willPowerOffNotification] {
            ws.addObserver(forName: n, object: nil, queue: .main) { _ in off() }
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in onSoon() }
        ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in onSoon() }
        let dn = DistributedNotificationCenter.default()
        dn.addObserver(forName: .init("com.apple.screenIsLocked"), object: nil, queue: .main) { _ in locked = true; off() }
        dn.addObserver(forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main) { _ in locked = false; onSoon() }
        // Fires when the keyboard is plugged in, and once at login if it already is.
        IOHIDManagerSetDeviceMatchingMultiple(hotplug, Keyboard.matching)
        IOHIDManagerRegisterDeviceMatchingCallback(hotplug, { _, _, _, _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { Agent.onSoon() } // let it boot first
        }, nil)
        IOHIDManagerScheduleWithRunLoop(hotplug, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        NSApplication.shared.delegate = delegate // weak, so kept in a static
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
