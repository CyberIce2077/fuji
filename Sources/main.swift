import AppKit
import SwiftUI

@MainActor final class Model: ObservableObject {
    @Published var firmware = ""
    @Published var status = ""
    @Published var effect: UInt8 = 1 { didSet { if effect != oldValue { loadParams() } } }
    @Published var brightness = 0.0 // raw, 0...brightnessRange
    @Published var brightnessRange = brightnessMax
    @Published var speed = 3.0
    @Published var color = Color.white
    @Published var rainbow = false
    @Published var direction: UInt8 = 0
    @Published var keymap = [UInt8](repeating: 0, count: 218)
    @Published var from = positions.firstIndex(of: "CapsLock")!
    @Published var to = usages["ControlLeft"]!
    @Published var autoOff = Agent.installed
    @Published var connected = false
    @Published var saved: [UInt8] = [] // last settings loaded or saved; empty until the keyboard has been read
    var pending: Task<Void, Never>?

    init() {
        // Don't lose a change made just before quitting.
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.save() }
        }
    }

    func connect() {
        do {
            let kb = try Keyboard()
            firmware = try kb.firmware()
            keymap = try kb.keymap()
            effect = try kb.currentEffect()
            loadParams()
            saved = settings
            connected = true
            status = ""
        } catch {
            connected = false
            status = "\(error)"
        }
    }

    func loadParams() {
        guard let p = try? Keyboard().params(effect) else { return }
        // Fn-key brightness can sit above the app scale; widen the slider rather than clamp it.
        brightnessRange = max(brightnessMax, Double(p[0]))
        brightness = Double(p[0])
        speed = Double(p[2] & 0x0f) + 1
        rainbow = p[2] & 0x80 != 0
        direction = p[2] & 0x30
        color = Color(red: Double(p[3]) / 255, green: Double(p[4]) / 255, blue: Double(p[5]) / 255)
    }

    var dirs: [(String, UInt8)] {
        switch effects.first(where: { $0.id == effect })?.dir {
        case .four: fourDirs
        case .clock: clockDirs
        default: []
        }
    }

    // What belongs on the keyboard, in the Agent.savedKey layout.
    var settings: [UInt8] {
        let c = NSColor(color).usingColorSpace(.sRGB) ?? .white
        let flags = UInt8(speed - 1) | (dirs.isEmpty ? 0 : direction) | (rainbow ? 0x80 : 0)
        // Picker colors can land outside sRGB (components < 0 or > 1), so clamp before converting.
        let byte = { (v: CGFloat) in UInt8((min(max(v, 0), 1) * 255).rounded()) }
        return [effect, UInt8(brightness.rounded()), 0xff, flags,
                byte(c.redComponent), byte(c.greenComponent), byte(c.blueComponent)] + keymap
    }

    // Sliders and the color picker change many times a second; write once they settle.
    func saveSoon() {
        pending?.cancel()
        pending = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { save() }
        }
    }

    func save() {
        guard !saved.isEmpty, settings != saved || !connected else { return }
        // Keep the Mac's copy first: if the keyboard is unplugged, the helper or Retry writes it later.
        saved = settings
        UserDefaults.standard.set(Data(saved), forKey: Agent.savedKey)
        do {
            try Agent.restore(Keyboard())
            connected = true
            status = "Saved to keyboard."
        } catch {
            connected = false
            status = "\(error)"
        }
    }

    func setAutoOff(_ on: Bool) {
        do {
            try Agent.setInstalled(on)
            autoOff = on
        } catch {
            autoOff = Agent.installed
            status = "\(error)"
        }
    }

    var remaps: [Int] { physicalKeys.filter { keymap[2 * $0 + 1] == 0x20 } }

    func remap(_ pos: Int, to usage: UInt8?) {
        keymap[2 * pos] = usage ?? 0
        keymap[2 * pos + 1] = usage == nil ? 0 : 0x20
    }
}

struct ContentView: View {
    @StateObject var model = Model()

    var body: some View {
        Form {
            Section("Lighting") {
                Picker("Effect", selection: $model.effect) {
                    ForEach(effects, id: \.id) { Text($0.name).tag($0.id) }
                }
                LabeledContent("Brightness") {
                    Slider(value: $model.brightness, in: 0...model.brightnessRange)
                }
                LabeledContent("Speed") {
                    Slider(value: $model.speed, in: 1...5, step: 1)
                }
                if !model.dirs.isEmpty {
                    Picker("Direction", selection: $model.direction) {
                        ForEach(model.dirs, id: \.1) { Text($0.0).tag($0.1) }
                    }
                }
                Toggle("Rainbow", isOn: $model.rainbow)
                ColorPicker("Color", selection: $model.color, supportsOpacity: false)
                    .disabled(model.rainbow)
            }
            .disabled(model.saved.isEmpty)
            Section("Key remaps") {
                ForEach(model.remaps, id: \.self) { pos in
                    let target = targets.first { $0.value == model.keymap[2 * pos] }?.key
                    LabeledContent(label(positions[pos])) {
                        Text(target.map(label) ?? "code \(model.keymap[2 * pos])")
                        Button("Remove", systemImage: "minus.circle") { model.remap(pos, to: nil) }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Picker("Key", selection: $model.from) {
                    ForEach(physicalKeys, id: \.self) { Text(label(positions[$0])).tag($0) }
                }
                LabeledContent("Acts as") {
                    Picker("Acts as", selection: $model.to) {
                        ForEach(targets, id: \.value) { Text(label($0.key)).tag($0.value) }
                    }
                    .labelsHidden().fixedSize()
                    Button("Add") { model.remap(model.from, to: model.to) }
                }
                if !model.remaps.isEmpty {
                    Button("Reset all keys") { for pos in model.remaps { model.remap(pos, to: nil) } }
                }
            }
            .disabled(model.saved.isEmpty)
            Section {
                Toggle("Lights off when the Mac sleeps, locks or shuts down",
                       isOn: Binding(get: { model.autoOff }, set: { model.setAutoOff($0) }))
            } footer: {
                Text("Runs a tiny background helper that starts at login. It also re-applies your settings when you log in, unlock or plug the keyboard in.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Text(!model.connected ? model.status : "Firmware \(model.firmware)\n\(model.status)")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer()
                if !model.connected {
                    Button("Retry") { model.saved.isEmpty ? model.connect() : model.save() }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .formStyle(.grouped)
        .scrollIndicators(.never)
        .frame(width: 440)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear { model.connect() }
        .onChange(of: model.settings) { model.saveSoon() }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

struct FujiApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate

    var body: some Scene {
        Window("Fuji", id: "main") { ContentView() }
            .windowResizability(.contentSize)
    }
}

if CommandLine.arguments.contains("--selftest") { selftest(); exit(0) }
if CommandLine.arguments.contains("--agent") { Agent.run() }
FujiApp.main()
