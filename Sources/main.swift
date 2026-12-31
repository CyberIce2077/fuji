import AppKit
import IOKit.hid

let prefs = UserDefaults.standard

// What the keyboard should be doing, and getting it there. Every change goes to the keyboard at once.
final class Model {
    enum Link { case standby, online, offline, failed }

    var onUpdate: () -> Void = {}
    private(set) var link = Link.standby { didSet { if link != oldValue { onUpdate() } } }
    private(set) var firmware = "", problem = ""
    var look = Look() { didSet { if look != oldValue { changed() } } }
    var keymap = [UInt8](repeating: 0, count: 218) { didSet { if keymap != oldValue { changed() } } }
    private var loaded = false
    private var sent: [UInt8]? // what the keyboard was last given; nil when that isn't known
    private var busy = false
    private var keysDue = false // the lighting changed, so the key map has to be written again
    private let io = DispatchQueue(label: "keyboard") // off the main thread, so the picture never waits for it
    private let usb = IOHIDManagerCreate(kCFAllocatorDefault, 0)

    func start() {
        if let s = Agent.saved { load(s) }
        // Both fire when the keyboard comes and goes, the first one also now if it's there.
        IOHIDManagerSetDeviceMatchingMultiple(usb, Keyboard.matching)
        let me = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(usb, { me, _, _, _ in Unmanaged<Model>.fromOpaque(me!).takeUnretainedValue().connect() }, me)
        IOHIDManagerRegisterDeviceRemovalCallback(usb, { me, _, _, _ in Unmanaged<Model>.fromOpaque(me!).takeUnretainedValue().link = .offline }, me)
        IOHIDManagerScheduleWithRunLoop(usb, CFRunLoopGetMain(), CFRunLoopMode.commonModes.rawValue)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { if self.link == .standby { self.link = .offline } }
        // Don't lose a change made just before quitting.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            self.io.sync {}
            guard self.link == .online, let s = Agent.saved, s != self.sent || self.keysDue else { return }
            try? Agent.put(s, on: Keyboard())
        }
    }

    private func load(_ s: [UInt8]) {
        keymap = Array(s[7..<225])
        let kept = prefs.data(forKey: "look").flatMap { try? JSONDecoder().decode(Look.self, from: $0) }
        // The look has more to say than what the keyboard gets, such as which style a painted board is.
        if let kept, kept.bytes(keymap: keymap) == s { look = kept } else { look = Look(s) }
        loaded = true
    }

    private func connect() {
        let replugged = !firmware.isEmpty
        busy = true
        sent = nil
        link = .online
        io.async {
            if replugged { sleep(1) } // it needs a moment to start
            let r = Result {
                let kb = try Keyboard(), version = try kb.firmware(), full = kb.iso
                var first: [UInt8]?
                if Agent.saved == nil { let e = try kb.currentEffect(); first = [e] + (try kb.params(e)) + (try kb.keymap()) }
                return (version, full, first)
            }
            DispatchQueue.main.async {
                self.busy = false
                switch r {
                case .success(let (version, full, first)):
                    self.firmware = version
                    iso = full
                    if let first { self.load(first); self.sent = first } // nothing to write yet
                    self.onUpdate()
                    self.push()
                case .failure(let e): self.fail(e)
                }
            }
        }
    }

    private func changed() {
        onUpdate()
        guard loaded else { return }
        // The Mac's copy first: if the keyboard isn't there, it gets it when it comes back.
        prefs.set(try? JSONEncoder().encode(look), forKey: "look")
        prefs.set(Data(look.bytes(keymap: keymap)), forKey: Agent.savedKey)
        push()
    }

    // One write at a time. A slider moves faster than the keyboard takes changes, so when one is done only the newest goes next.
    // The key map follows once the lighting has settled: see Agent.putLights.
    private func push() {
        let s = look.bytes(keymap: keymap), old = sent, lights = s[..<7] + s[225...]
        guard loaded, !busy, link != .offline, s != old || keysDue else { return }
        let first = old.map { $0[..<7] + $0[225...] != lights } ?? true
        busy = true
        io.async {
            let r = Result { first ? try Agent.putLights(s, after: old, on: Keyboard()) : try Keyboard().setKeymap(Array(s[7..<225])) }
            DispatchQueue.main.async {
                self.busy = false
                if case .failure(let e) = r { return self.fail(e) }
                if self.link != .offline { self.link = .online }
                self.keysDue = first
                self.sent = s
                self.push()
            }
        }
    }

    private func fail(_ e: Error) {
        guard link != .offline else { return }
        sent = nil
        keysDue = false
        problem = "\(e)"
        link = .failed
    }

    var remaps: [Int] { physicalKeys.filter { keymap[2 * $0 + 1] == 0x20 } }

    func target(_ pos: Int) -> UInt8? { keymap[2 * pos + 1] == 0x20 ? keymap[2 * pos] : nil }

    func remap(_ keys: [Int], to usage: UInt8?) {
        var m = keymap
        for pos in keys { (m[2 * pos], m[2 * pos + 1]) = (usage ?? 0, usage == nil ? 0 : 0x20) }
        keymap = m
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let window = Window()

    func applicationDidFinishLaunching(_: Notification) {
        let menu = NSMenu(), appMenu = NSMenu(), edit = NSMenu(title: "Edit"), windowMenu = NSMenu(title: "Window")
        appMenu.addItem(withTitle: "Hide Fuji", action: #selector(NSApplication.hide), keyEquivalent: "h")
        appMenu.addItem(withTitle: "Quit Fuji", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        for (name, action, key) in [("Cut", #selector(NSText.cut), "x"), ("Copy", #selector(NSText.copy(_:)), "c"), ("Paste", #selector(NSText.paste), "v"), ("Select All", #selector(NSText.selectAll), "a")] {
            edit.addItem(withTitle: name, action: action, keyEquivalent: key)
        }
        windowMenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        windowMenu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize), keyEquivalent: "m")
        for sub in [appMenu, edit, windowMenu] { menu.addItem(withTitle: "", action: nil, keyEquivalent: "").submenu = sub }
        NSApp.mainMenu = menu
        window.show()
        NSApp.activate()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool { true }
}

if CommandLine.arguments.contains("--selftest") { selftest(); exit(0) }
if CommandLine.arguments.contains("--agent") { Agent.run() }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
