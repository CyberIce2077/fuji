import AppKit
import IOKit.hid

// Optional background mode, started at login by a LaunchAgent: lights off on lock, display sleep,
// system sleep and shutdown; back on, with the last saved settings, at login, unlock, wake and whenever
// the keyboard is plugged in (e.g. through a dock). The keyboard has no
// idle/sleep setting of its own, so "off" is brightness 0 (or every key black).
enum Agent {
    static let label = "io.github.cyberice2077.fuji.agent"
    // [effect, 6 params, 218 keymap], plus 432 key colors with effect 10. Written on every change in the window.
    // This, not the keyboard, is what's true: the keyboard can lose its settings, and misreports its effect and colors.
    static let savedKey = "savedSettings"
    static var plist: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/\(label).plist")
    }
    static var installed: Bool { FileManager.default.fileExists(atPath: plist.path) }
    static var locked = false
    static let hotplug = IOHIDManagerCreate(kCFAllocatorDefault, 0)

    static var saved: [UInt8]? {
        guard let d = UserDefaults.standard.data(forKey: savedKey), d.count == 225 || d.count == 657 else { return nil }
        return [UInt8](d)
    }

    static var dark = false // already off, so the display going to sleep after the lock doesn't write it all again

    static func off() {
        guard !dark, let kb = try? Keyboard() else { return }
        // Never changed in Fuji: remember what the keyboard shows now, to have something to go back to.
        if saved == nil, let e = try? kb.currentEffect(), let p = try? kb.params(e), let m = try? kb.keymap() {
            UserDefaults.standard.set(Data([e] + p + m), forKey: savedKey)
        }
        guard let s = saved else { return }
        do {
            if s.count > 225 { try kb.setColors([UInt8](repeating: 0, count: 432)) } else { try kb.setLighting(s[0], [0] + s[2..<7]) }
            dark = true
        } catch {}
        try? kb.setKeymap(Array(s[7..<225])) // see putLights: the password is typed next
    }

    @discardableResult static func on() -> Bool {
        guard !locked, let s = saved else { return true }
        guard (try? put(s, on: Keyboard())) != nil else { return false }
        dark = false
        return true
    }

    // Puts lighting and key map on the keyboard.
    static func put(_ s: [UInt8], on kb: Keyboard) throws {
        try putLights(s, on: kb)
        try kb.setKeymap(Array(s[7..<225]))
    }

    // Only the lighting, and only what differs from what it was last given. The key map must be written after it, changed or
    // not: a lighting change damages the one the keyboard works with (Spiral Wave kills T and Y), while it keeps reporting
    // the map as it should be.
    static func putLights(_ s: [UInt8], after old: [UInt8]? = nil, on kb: Keyboard) throws {
        let painted = s[0] == 10
        // While painted, the lighting's own color and brightness don't count.
        if old == nil || (painted ? old![0] != 10 : Array(old![..<7]) != Array(s[..<7])) { try kb.setLighting(s[0], Array(s[1..<7])) }
        if painted, old == nil || old![0] != 10 || old![225...] != s[225...] { try kb.setColors(Array(s[225...])) }
    }

    // USB can take a moment to come back after wake, so try again shortly after.
    static func onSoon() {
        if !on() { DispatchQueue.main.asyncAfter(deadline: .now() + 3) { on() } }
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
            Agent.dark = false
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
