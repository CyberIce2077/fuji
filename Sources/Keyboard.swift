// Talks to the Dark Project 87 Fuji (Dpone 87, JUCHEN 1a2c:1513 ISO / 1514 ANSI).
// Settings live in the keyboard; nothing stays running.
//
// Protocol (from Dark Project's web configurator, "DponeSeries"): every message is a
// 520-byte feature report without report ID: [addr:4][len:2 LE][cmd][index][payload:512].
// Commands >= 0x80 are reads; the reply echoes the header and puts data at byte 8.

import Foundation
import IOKit.hid

struct Failure: Error, CustomStringConvertible { let description: String }

enum Cmd: UInt8 {
    case selectEffect = 4, effectParams = 5, writeColors = 7, writeKeymap = 9
    case version = 129, readEffect = 132, readParams = 133, readKeymap = 137
}

func packet(_ cmd: Cmd, index: UInt8 = 0, length: Int, payload: [UInt8] = []) -> [UInt8] {
    var p = [UInt8](repeating: 0, count: 520)
    p[4] = UInt8(length & 0xff)
    p[5] = UInt8(length >> 8)
    p[6] = cmd.rawValue
    p[7] = index
    p.replaceSubrange(8..<8 + payload.count, with: payload)
    return p
}

final class Keyboard {
    let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
    let device: IOHIDDevice
    // The window and the helper are two processes; O_EXLOCK makes one wait until the other is done with the
    // keyboard, and its modification time is when it was last changed.
    // So never hold two of these at once.
    private let lock = open(NSTemporaryDirectory() + "fuji.lock", O_CREAT | O_RDWR | O_EXLOCK, 0o600)

    static let matching = [0x1513, 0x1514].map {
        [kIOHIDVendorIDKey: 0x1a2c, kIOHIDProductIDKey: $0,
         kIOHIDPrimaryUsagePageKey: 0xff00, kIOHIDPrimaryUsageKey: 2] as CFDictionary
    } as CFArray

    init() throws {
        IOHIDManagerSetDeviceMatchingMultiple(manager, Self.matching)
        guard let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else {
            throw Failure(description: "Keyboard not found. Is the Dark Project 87 Fuji plugged in?")
        }
        let r = IOHIDDeviceOpen(device, 0)
        guard r == kIOReturnSuccess else { throw Failure(description: "Can't open the keyboard (0x\(String(r, radix: 16))).") }
        self.device = device
    }

    deinit { close(lock) }

    var iso: Bool { IOHIDDeviceGetProperty(device, kIOHIDProductIDKey as CFString) as? Int != 0x1514 }

    // The official app sends two or three commands when you press Save, then nothing. More than that in a row hangs the
    // keyboard until it's replugged: a second change 60 ms after the first did it three times. So after a change it gets
    // half a second of rest (400 ms was always enough), whichever process comes next.
    private static let rest = 0.5
    private var picking = false // an effect was just selected, so its colors may follow at once

    func write(_ p: [UInt8]) throws {
        let cmd = Cmd(rawValue: p[6])
        if !(picking && cmd == .writeColors) {
            var file = stat()
            fstat(lock, &file)
            let wait = Self.rest - Date().timeIntervalSince1970 + Double(file.st_mtimespec.tv_sec) + Double(file.st_mtimespec.tv_nsec) / 1e9
            if wait > 0 { usleep(UInt32(min(wait, Self.rest) * 1_000_000)) }
        }
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, p, p.count)
        guard r == kIOReturnSuccess else { throw Failure(description: "Write failed (0x\(String(UInt32(bitPattern: r), radix: 16))).") }
        usleep(50_000) // the official app waits 50 ms between reports
        picking = cmd == .selectEffect
        if [.selectEffect, .writeColors, .writeKeymap].contains(cmd) { futimes(lock, nil) }
    }

    func read(_ cmd: Cmd, index: UInt8 = 0, length: Int) throws -> [UInt8] {
        try write(packet(cmd, index: index, length: length))
        var buf = [UInt8](repeating: 0, count: 520)
        var n = buf.count
        let r = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &buf, &n)
        guard r == kIOReturnSuccess, n >= 8 + length, buf[6] == cmd.rawValue else {
            throw Failure(description: "Read \(cmd) failed (0x\(String(r, radix: 16))).")
        }
        return Array(buf[8..<8 + length])
    }

    func firmware() throws -> String {
        String(decoding: try read(.version, index: 1, length: 83).prefix { $0 != 0 }, as: UTF8.self)
    }

    // Only right for effects 0-2: for the others the keyboard keeps reporting the last of those it showed.
    func currentEffect() throws -> UInt8 { try read(.readEffect, length: 1)[0] }

    // [brightness, 0xff, flags, r, g, b]; flags = speed(0-4) | direction | 0x80 rainbow.
    func params(_ effect: UInt8) throws -> [UInt8] { Array(try read(.readParams, index: effect, length: 12)[0..<6]) }

    func setLighting(_ effect: UInt8, _ params: [UInt8]) throws {
        // Effect 10 has no settings; the official app doesn't write any for it either.
        if effect != 10 { try write(packet(.effectParams, index: effect, length: 9, payload: params)) }
        try write(packet(.selectEffect, length: 1, payload: [effect]))
    }

    // 2 bytes per position: [usage, 0x20 = key | 0x30 = macro]; [0, 0] = stock.
    func keymap() throws -> [UInt8] { try read(.readKeymap, length: 218) }
    func setKeymap(_ map: [UInt8]) throws {
        try write(packet(.writeKeymap, length: 218, payload: map))
    }

    // 4 bytes per position: [r, g, b, 0x70], shown while effect 10 is selected. There's a command to read them (0x87),
    // but it was seen answering with the factory colors while the keys showed others.
    func setColors(_ map: [UInt8]) throws {
        try write(packet(.writeColors, length: 432, payload: map))
    }
}

// MARK: - Tables from the web app's Dpone 87 definitions

// 100% on the official app's scale. The keyboard's own Fn keys were seen storing 212, so raise this if 100% looks dim.
let brightnessMax = 127.0

// Keymap positions. K42 is ISO # (ANSI \), K64 is ISO \ next to left Shift.
let positions = ["Escape", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "PrintScreen", "ScrollLock", "Pause",
    "Backquote", "Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7", "Digit8", "Digit9", "Digit0", "Minus", "Equal", "Backspace",
    "Insert", "Home", "PageUp", "NumLock", "NumpadDivide", "NumpadMultiply", "NumpadMinus", "Tab", "KeyQ", "KeyW", "KeyE", "KeyR", "KeyT", "KeyY",
    "KeyU", "KeyI", "KeyO", "KeyP", "BracketLeft", "BracketRight", "Enter", "Delete", "End", "PageDown", "Numpad7", "Numpad8", "Numpad9", "Numplus",
    "CapsLock", "KeyA", "KeyS", "KeyD", "KeyF", "KeyG", "KeyH", "KeyJ", "KeyK", "KeyL", "Semicolon", "Quote", "K42", "Numpad4", "Numpad5", "Numpad6",
    "ABNT", "ShiftLeft", "K64", "KeyZ", "KeyX", "KeyC", "KeyV", "KeyB", "KeyN", "KeyM", "Comma", "Period", "Slash", "K87", "ShiftRight", "ArrowUp",
    "Numpad1", "Numpad2", "Numpad3", "NumpadEnter", "ControlLeft", "MetaLeft", "AltLeft", "", "Space", "", "AltRight", "Custom_Fnkey", "Menu",
    "ControlRight", "ArrowLeft", "ArrowDown", "ArrowRight", "Numpad0", "NumpadDecimal"]

// Keys that physically exist on the TKL (the layout table also covers full-size boards).
let physicalKeys = positions.indices.filter {
    let p = positions[$0]
    return !p.isEmpty && !p.hasPrefix("Num") && !["ABNT", "K87", "Custom_Fnkey"].contains(p)
}

let usages: [String: UInt8] = {
    var u: [String: UInt8] = ["Enter": 40, "Escape": 41, "Backspace": 42, "Tab": 43, "Space": 44, "Minus": 45, "Equal": 46,
        "BracketLeft": 47, "BracketRight": 48, "Backslash": 49, "Hash": 50, "Semicolon": 51, "Quote": 52, "Backquote": 53,
        "Comma": 54, "Period": 55, "Slash": 56, "CapsLock": 57, "PrintScreen": 70, "ScrollLock": 71, "Pause": 72, "Insert": 73,
        "Home": 74, "PageUp": 75, "Delete": 76, "End": 77, "PageDown": 78, "ArrowRight": 79, "ArrowLeft": 80, "ArrowDown": 81,
        "ArrowUp": 82, "NumLock": 83, "IntlBackslash": 100, "Menu": 101, "ControlLeft": 224, "ShiftLeft": 225, "AltLeft": 226,
        "MetaLeft": 227, "ControlRight": 228, "ShiftRight": 229, "AltRight": 230, "MetaRight": 231]
    for (i, c) in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".enumerated() { u["Key\(c)"] = UInt8(4 + i) }
    for i in 1...9 { u["Digit\(i)"] = UInt8(29 + i) }
    u["Digit0"] = 39
    for i in 1...12 { u["F\(i)"] = UInt8(57 + i) }
    return u
}()
let targets = usages.sorted { $0.value < $1.value }

// "KeyA" -> "A", "ControlLeft" -> "Left Control", "MetaLeft" -> "Left ⌘".
func keyName(_ code: String) -> String {
    let special = ["K42": "# (ISO)", "K64": "\\ (ISO)", "Hash": "# (ISO)", "IntlBackslash": "\\ (ISO)", "Backquote": "`",
                   "Minus": "-", "Equal": "=", "BracketLeft": "[", "BracketRight": "]", "Backslash": "\\", "Semicolon": ";",
                   "Quote": "'", "Comma": ",", "Period": ".", "Slash": "/"]
    if let s = special[code] { return s }
    var c = code
    for p in ["Key", "Digit", "Arrow"] where c.hasPrefix(p) && c.count > p.count { c = String(c.dropFirst(p.count)) + (p == "Arrow" ? " Arrow" : "") }
    c = c.replacingOccurrences(of: "Meta", with: "⌘").replacingOccurrences(of: "Alt", with: "⌥").replacingOccurrences(of: "Control", with: "Control ")
    for side in ["Left", "Right"] where c.hasSuffix(side) && !c.hasSuffix(" Arrow") && c != side {
        c = side + " " + c.dropLast(side.count).trimmingCharacters(in: .whitespaces)
    }
    return c
}

func selftest() {
    let p = packet(.effectParams, index: 1, length: 9, payload: [127, 0xff, 2, 0xff, 0x88, 0])
    precondition(p.count == 520 && p[0..<14] == [0, 0, 0, 0, 9, 0, 5, 1, 127, 0xff, 2, 0xff, 0x88, 0])
    precondition(packet(.writeKeymap, length: 218)[4...5] == [218, 0])
    precondition(positions.count * 2 == 218 && positions[58] == "CapsLock" && usages["KeyA"] == 4 && usages["F12"] == 69)
    precondition(physicalKeys.count == 87)
    precondition(keyName("KeyA") == "A" && keyName("ControlLeft") == "Left Control" && keyName("MetaRight") == "Right ⌘"
        && keyName("ArrowUp") == "Up Arrow" && keyName("PageUp") == "PageUp")
    lookSelftest()
    print("ok")
}
