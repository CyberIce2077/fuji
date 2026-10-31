// fuji: writes lighting and key remaps straight into the Dark Project 87 Fuji
// (Dpone 87, JUCHEN 1a2c:1513/1514). Settings live in the keyboard; nothing stays running.
//
// Protocol (from Dark Project's web configurator, "DponeSeries"): every message is a
// 520-byte feature report without report ID: [addr:4][len:2 LE][cmd][index][payload:512].
// Commands >= 0x80 are reads; the reply echoes the header and puts data at byte 8.

import Foundation
import IOKit.hid

struct Failure: Error, CustomStringConvertible { let description: String }

enum Cmd: UInt8 {
    case selectEffect = 4, effectParams = 5, writeKeymap = 9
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
    let device: IOHIDDevice

    init() throws {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        IOHIDManagerSetDeviceMatchingMultiple(manager, [0x1513, 0x1514].map {
            [kIOHIDVendorIDKey: 0x1a2c, kIOHIDProductIDKey: $0,
             kIOHIDPrimaryUsagePageKey: 0xff00, kIOHIDPrimaryUsageKey: 2] as CFDictionary
        } as CFArray)
        guard let device = (IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>)?.first else {
            throw Failure(description: "Dark Project 87 Fuji not found (looking for 1a2c:1513/1514)")
        }
        let r = IOHIDDeviceOpen(device, 0)
        guard r == kIOReturnSuccess else { throw Failure(description: "can't open keyboard: 0x\(String(r, radix: 16))") }
        self.device = device
    }

    func write(_ p: [UInt8]) throws {
        let r = IOHIDDeviceSetReport(device, kIOHIDReportTypeFeature, 0, p, p.count)
        guard r == kIOReturnSuccess else { throw Failure(description: "write failed: 0x\(String(r, radix: 16))") }
        usleep(50_000) // the official app waits 50 ms between reports
    }

    func read(_ cmd: Cmd, index: UInt8 = 0, length: Int) throws -> [UInt8] {
        try write(packet(cmd, index: index, length: length))
        var buf = [UInt8](repeating: 0, count: 520)
        var n = buf.count
        let r = IOHIDDeviceGetReport(device, kIOHIDReportTypeFeature, 0, &buf, &n)
        guard r == kIOReturnSuccess, n >= 8 + length, buf[6] == cmd.rawValue else {
            throw Failure(description: "read \(cmd) failed: 0x\(String(r, radix: 16))")
        }
        return Array(buf[8..<8 + length])
    }
}

// MARK: - Lighting

enum Dir { case none, four, clock }

let effects: [(name: String, id: UInt8, dir: Dir)] = [
    ("wave", 0, .four), ("solid", 1, .none), ("breathing", 2, .none), ("reactive", 3, .none),
    ("winnower", 4, .clock), ("cycle", 5, .none), ("plum", 6, .none), ("shoot", 7, .none),
    ("spiral", 8, .clock),
]
let fourDirs: [String: UInt8] = ["right": 0x00, "up": 0x10, "left": 0x20, "down": 0x30]
let clockDirs: [String: UInt8] = ["cw": 0x00, "ccw": 0x10]
// Official app's scale. The keyboard's own Fn keys were seen storing 212, so raise this if 100% looks dim.
let brightnessMax = 127.0

// Effect params payload: [brightness, 0xff, flags, r, g, b]; flags = speed(0-4) | direction | 0x80 rainbow.
func light(_ kb: Keyboard, _ args: [String]) throws {
    guard let name = args.first, let effect = effects.first(where: { $0.name == name.lowercased() }) else {
        throw Failure(description: "effects: " + effects.map(\.name).joined(separator: ", "))
    }
    var p = Array(try kb.read(.readParams, index: effect.id, length: 12)[0..<6])
    p[1] = 0xff
    var it = args.dropFirst().makeIterator()
    while let flag = it.next() {
        if flag == "--rainbow" { p[2] |= 0x80; continue }
        if flag == "--single" { p[2] &= 0x7f; continue }
        guard let v = it.next() else { throw Failure(description: "\(flag) needs a value") }
        switch flag {
        case "-b", "--brightness":
            guard let b = Double(v), (0...100).contains(b) else { throw Failure(description: "brightness is 0-100") }
            p[0] = UInt8((b / 100 * brightnessMax).rounded(.up))
        case "-s", "--speed":
            guard let s = UInt8(v), (1...5).contains(s) else { throw Failure(description: "speed is 1-5") }
            p[2] = p[2] & 0xf0 | (s - 1)
        case "-c", "--color":
            guard v.count == 6, let rgb = UInt32(v, radix: 16) else { throw Failure(description: "color is RRGGBB") }
            p[3] = UInt8(rgb >> 16 & 0xff); p[4] = UInt8(rgb >> 8 & 0xff); p[5] = UInt8(rgb & 0xff)
            p[2] &= 0x7f
        case "-d", "--direction":
            let dirs = effect.dir == .four ? fourDirs : effect.dir == .clock ? clockDirs : [:]
            guard let d = dirs[v.lowercased()] else {
                throw Failure(description: dirs.isEmpty ? "\(effect.name) has no direction" : "directions: " + dirs.keys.sorted().joined(separator: ", "))
            }
            p[2] = p[2] & 0xcf | d
        default: throw Failure(description: "unknown option \(flag)")
        }
    }
    try kb.write(packet(.effectParams, index: effect.id, length: 9, payload: p))
    try kb.write(packet(.selectEffect, length: 1, payload: [effect.id]))
}

// MARK: - Key remapping

// Key positions in the keymap (2 bytes each: [hid, 0x20 = key, 0x30 = macro]), from the web app's Dpone 87 layout.
// K42 is ISO # (ANSI \), K64 is ISO \ next to left Shift.
let positions = ["Escape", "F1", "F2", "F3", "F4", "F5", "F6", "F7", "F8", "F9", "F10", "F11", "F12", "PrintScreen", "ScrollLock", "Pause",
    "Backquote", "Digit1", "Digit2", "Digit3", "Digit4", "Digit5", "Digit6", "Digit7", "Digit8", "Digit9", "Digit0", "Minus", "Equal", "Backspace",
    "Insert", "Home", "PageUp", "NumLock", "NumpadDivide", "NumpadMultiply", "NumpadMinus", "Tab", "KeyQ", "KeyW", "KeyE", "KeyR", "KeyT", "KeyY",
    "KeyU", "KeyI", "KeyO", "KeyP", "BracketLeft", "BracketRight", "Enter", "Delete", "End", "PageDown", "Numpad7", "Numpad8", "Numpad9", "Numplus",
    "CapsLock", "KeyA", "KeyS", "KeyD", "KeyF", "KeyG", "KeyH", "KeyJ", "KeyK", "KeyL", "Semicolon", "Quote", "K42", "Numpad4", "Numpad5", "Numpad6",
    "ABNT", "ShiftLeft", "K64", "KeyZ", "KeyX", "KeyC", "KeyV", "KeyB", "KeyN", "KeyM", "Comma", "Period", "Slash", "K87", "ShiftRight", "ArrowUp",
    "Numpad1", "Numpad2", "Numpad3", "NumpadEnter", "ControlLeft", "MetaLeft", "AltLeft", "", "Space", "", "AltRight", "Custom_Fnkey", "Menu",
    "ControlRight", "ArrowLeft", "ArrowDown", "ArrowRight", "Numpad0", "NumpadDecimal"]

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

// "a" -> KeyA, "1" -> Digit1, otherwise case-insensitive match against `names`.
func resolve(_ s: String, in names: [String]) -> String? {
    let full = s.count == 1 ? (s.first!.isLetter ? "Key" : s.first!.isNumber ? "Digit" : "") + s.uppercased() : s
    return names.first { $0.caseInsensitiveCompare(full) == .orderedSame }
}

func remap(_ kb: Keyboard, _ args: [String]) throws {
    var map = try kb.read(.readKeymap, length: 218)
    switch args.count {
    case 0:
        for i in 0..<positions.count where map[2 * i + 1] == 0x20 {
            let to = usages.first { $0.value == map[2 * i] }?.key ?? "hid \(map[2 * i])"
            print("\(positions[i]) -> \(to)")
        }
        return
    case 1 where args[0] == "reset":
        map = [UInt8](repeating: 0, count: 218)
    case 2:
        let aliases = ["Hash": "K42", "Backslash": "K42", "IntlBackslash": "K64"]
        guard let from = resolve(args[0], in: positions.filter { !$0.isEmpty && $0 != "Custom_Fnkey" })
                ?? resolve(args[0], in: Array(aliases.keys)).flatMap({ aliases[$0] }),
              let i = positions.firstIndex(of: from) else { throw Failure(description: "unknown key \(args[0])") }
        if args[1] == "default" {
            map[2 * i] = 0; map[2 * i + 1] = 0
        } else {
            guard let to = resolve(args[1], in: Array(usages.keys)) else { throw Failure(description: "unknown target \(args[1])") }
            map[2 * i] = usages[to]!; map[2 * i + 1] = 0x20
        }
    default:
        throw Failure(description: "usage: fuji remap [<key> <target>|<key> default|reset]")
    }
    try kb.write(packet(.writeKeymap, length: 218, payload: map))
}

// MARK: - Info

func info(_ kb: Keyboard) throws {
    let v = try kb.read(.version, index: 1, length: 83)
    print("firmware:", String(decoding: v.prefix { $0 != 0 }, as: UTF8.self))
    let id = try kb.read(.readEffect, length: 1)[0]
    let p = try kb.read(.readParams, index: id, length: 12)
    let name = effects.first { $0.id == id }?.name ?? "custom (\(id))"
    print("lighting: \(name), brightness \(p[0]), speed \(p[2] & 0x0f + 1),",
          p[2] & 0x80 != 0 ? "rainbow" : String(format: "color %02x%02x%02x", p[3], p[4], p[5]))
}

func selftest() {
    let p = packet(.effectParams, index: 1, length: 9, payload: [127, 0xff, 2, 0xff, 0x88, 0])
    precondition(p.count == 520 && p[0..<14] == [0, 0, 0, 0, 9, 0, 5, 1, 127, 0xff, 2, 0xff, 0x88, 0])
    precondition(packet(.writeKeymap, length: 218)[4...5] == [218, 0])
    precondition(positions.count * 2 == 218 && positions[58] == "CapsLock" && usages["KeyA"] == 4 && usages["F12"] == 69)
    precondition(resolve("a", in: Array(usages.keys)) == "KeyA" && resolve("capslock", in: positions) == "CapsLock")
    print("ok")
}

let usage = """
    usage: fuji info
           fuji light <effect> [-b 0-100] [-s 1-5] [-c RRGGBB | --rainbow] [-d direction]
           fuji remap                      list remapped keys
           fuji remap <key> <target>       e.g. fuji remap CapsLock ControlLeft
           fuji remap <key> default
           fuji remap reset
    effects: \(effects.map(\.name).joined(separator: ", "))
    """

let args = Array(CommandLine.arguments.dropFirst())
do {
    switch args.first {
    case "info": try info(Keyboard())
    case "light": try light(Keyboard(), Array(args.dropFirst()))
    case "remap": try remap(Keyboard(), Array(args.dropFirst()))
    case "selftest": selftest()
    default: print(usage)
    }
} catch {
    FileHandle.standardError.write("fuji: \(error)\n".data(using: .utf8)!)
    exit(1)
}
