import AppKit

enum Dir { case none, four, clock }

// The keyboard plays 0-8 by itself. 10 shows a color per key, which the styles below are painted with.
let effects: [(name: String, id: UInt8, dir: Dir)] = [
    ("Wave", 0, .four), ("Solid", 1, .none), ("Breathing", 2, .none), ("Reactive", 3, .none),
    ("Winnower", 4, .clock), ("Color Cycle", 5, .none), ("Plum Flower", 6, .none), ("Shoot", 7, .none),
    ("Spiral Wave", 8, .clock),
]
let styles: [(name: String, id: UInt8, dir: Dir)] = [
    ("Gradient", 10, .four), ("Duo", 10, .none), ("Spectrum", 10, .four), ("Custom", 10, .none),
]
let fourDirs: [(String, String, UInt8)] = [("→", "Right", 0x00), ("↑", "Up", 0x10), ("←", "Left", 0x20), ("↓", "Down", 0x30)]
let clockDirs: [(String, String, UInt8)] = [("↻", "Clockwise", 0x00), ("↺", "Counter-clockwise", 0x10)]

// How the keyboard is lit.
struct Look: Codable, Equatable {
    var effect = "Solid", brightness = 100, speed = 3, rainbow = false, direction: UInt8 = 0
    var main = "ffffff", second = "ff2d55"
    var keys: [Int: String] = [:] // Custom: the keys that aren't the main color, by position

    init() {}

    // From Agent.savedKey's layout, for settings that came from the keyboard or an older Fuji.
    init(_ s: [UInt8]) {
        effect = effects.first { $0.id == s[0] }?.name ?? "Custom"
        brightness = min(100, Int((Double(s[1]) / brightnessMax * 100).rounded()))
        speed = min(5, Int(s[3] & 0x0f) + 1)
        rainbow = s[3] & 0x80 != 0
        direction = s[3] & 0x30
        main = String(format: "%02x%02x%02x", s[4], s[5], s[6])
        guard s.count == 657 else { return }
        brightness = 100
        for i in 0..<108 { keys[i] = String(format: "%02x%02x%02x", s[225 + 4 * i], s[226 + 4 * i], s[227 + 4 * i]) }
    }

    var kind: (name: String, id: UInt8, dir: Dir) { (effects + styles).first { $0.name == effect } ?? effects[1] }
    var painted: Bool { kind.id == 10 }
    var mixes: Bool { effect == "Gradient" || effect == "Duo" }                           // uses the second color
    var moves: Bool { !painted && effect != "Solid" }
    var ownColors: Bool { effect == "Spectrum" || effect == "Color Cycle" || !painted && rainbow }
    var dirs: [(String, String, UInt8)] { kind.dir == .four ? fourDirs : kind.dir == .clock ? clockDirs : [] }

    // In Agent.savedKey's layout, with the key map in the middle.
    func bytes(keymap: [UInt8]) -> [UInt8] {
        let way = dirs.contains { $0.2 == direction } ? direction : 0
        let level = Double(brightness) / 100, id = kind.id
        var out: [UInt8] = [id, UInt8((level * brightnessMax).rounded()), 0xff, UInt8(speed - 1) | way | (rainbow ? 0x80 : 0)] + rgb(color(main)) + keymap
        guard id == 10 else { return out }
        for i in 0..<108 {
            // Every key goes in its own color; dimming is ours, since effect 10 has no brightness.
            out += (spots[i] == nil ? [0, 0, 0] : rgb(paint(i)).map { UInt8((Double($0) * level).rounded()) }) + [0x70]
        }
        return out
    }

    // A painted key's color, at full brightness.
    func paint(_ i: Int) -> NSColor {
        let at = place(i)
        switch effect {
        case "Gradient": return color(main).blended(withFraction: along(at), of: color(second)) ?? color(main)
        case "Spectrum": return hue(along(at) * 0.85) // stops short of red coming round again
        case "Duo": return color(letters.contains(i) ? main : second)
        default: return color(keys[i] ?? main)
        }
    }

    // How far a key is along the direction the effect runs in, 0 to 1.
    private func along(_ p: CGPoint) -> Double {
        switch direction {
        case 0x10: 1 - p.y
        case 0x20: 1 - p.x
        case 0x30: p.y
        default: p.x
        }
    }

    // What a key looks like at a time, for the picture. The keyboard's own effects are drawn after their names and can't
    // be in step with it: it doesn't tell where it is.
    func light(_ i: Int, _ time: Double) -> (NSColor, Double) {
        let full = Double(brightness) / 100
        if painted { return (paint(i), full) }
        let p = place(i), t = time * [0.35, 0.6, 1, 1.5, 2.2][speed - 1]
        let x = (p.x - 0.5) * 2.9, y = p.y - 0.5, far = (x * x + y * y).squareRoot() / 1.5, turn = atan2(y, x) / (2 * .pi) * (direction == 0x10 ? -1 : 1)
        func fall(_ v: Double) -> Double { let f = v - floor(v); return max(0, 1 - f / 0.6) } // a bright head and a fading tail
        var tint = p.x, level = 1.0
        switch effect {
        case "Wave": tint = along(p) - t / 3; level = rainbow ? 1 : 0.5 + 0.5 * sin(2 * .pi * tint)
        case "Breathing": level = 0.5 - 0.5 * cos(2 * .pi * t / 4)
        case "Reactive": level = noise(i, Int(floor(t + noise(i, 7)))) > 0.93 ? fall(t + noise(i, 7)) : 0
        case "Winnower": tint = turn - t / 4; level = rainbow ? 1 : fall(2 * tint)
        case "Color Cycle": return (hue(t / 8), full)
        case "Plum Flower": tint = far - t / 3; level = rainbow ? 1 : fall(tint)
        case "Shoot": tint = p.x - t / 2 + noise(Int(p.y * 5), 3); level = fall(-tint)
        case "Spiral Wave": tint = turn + far - t / 3; level = rainbow ? 1 : fall(tint)
        default: break
        }
        return (rainbow ? hue(tint) : color(main), full * level)
    }
}

func hue(_ h: Double) -> NSColor { NSColor(colorSpace: .sRGB, hue: h - floor(h), saturation: 1, brightness: 1, alpha: 1) }

func rgb(_ c: NSColor) -> [UInt8] {
    let c = c.usingColorSpace(.sRGB) ?? c
    return [c.redComponent, c.greenComponent, c.blueComponent].map { UInt8((min(max($0, 0), 1) * 255).rounded()) }
}

// The same 0 to 1 every time for the same key and moment.
private func noise(_ a: Int, _ b: Int) -> Double { let v = sin(Double(a) * 12.9898 + Double(b) * 78.233) * 43758.5453; return v - floor(v) }

// MARK: - Where the keys are

let board = CGSize(width: 18.25, height: 6.25) // in keys

var iso = true { didSet { if iso != oldValue { spots = layout() } } }

// Each key's place by its position in the key map, from the top left. The ones a TKL doesn't have are missing.
private(set) var spots = layout()

private func layout() -> [Int: CGRect] {
    var out: [Int: CGRect] = [:]
    func row(_ y: CGFloat, _ x: CGFloat, _ keys: [(String, CGFloat)]) { // an empty name is a gap
        var x = x
        for (code, w) in keys {
            if !code.isEmpty { out[positions.firstIndex(of: code)!] = CGRect(x: x, y: y, width: w, height: 1) }
            x += w
        }
    }
    func ones(_ s: String) -> [(String, CGFloat)] { s.split(separator: " ").map { (String($0), 1) } }
    func letters(_ s: String) -> [(String, CGFloat)] { s.map { ("Key\($0)", 1) } }
    row(0, 0, [("Escape", 1), ("", 1)] + ones("F1 F2 F3 F4") + [("", 0.5)] + ones("F5 F6 F7 F8") + [("", 0.5)] + ones("F9 F10 F11 F12"))
    row(1.25, 0, ones("Backquote") + (1...9).map { ("Digit\($0)", 1) } + ones("Digit0 Minus Equal") + [("Backspace", 2)])
    row(2.25, 0, [("Tab", 1.5)] + letters("QWERTYUIOP") + ones("BracketLeft BracketRight") + (iso ? [] : [("K42", 1.5)]))
    row(3.25, 0, [("CapsLock", 1.75)] + letters("ASDFGHJKL") + ones("Semicolon Quote") + (iso ? [("K42", 1)] : [("Enter", 2.25)]))
    row(4.25, 0, (iso ? [("ShiftLeft", 1.25), ("K64", 1)] : [("ShiftLeft", 2.25)]) + letters("ZXCVBNM") + ones("Comma Period Slash") + [("ShiftRight", 2.75)])
    row(5.25, 0, ["ControlLeft", "MetaLeft", "AltLeft"].map { ($0, 1.25) } + [("Space", 6.25)] + ["AltRight", "Custom_Fnkey", "Menu", "ControlRight"].map { ($0, 1.25) })
    for (y, keys) in [(0, "PrintScreen ScrollLock Pause"), (1.25, "Insert Home PageUp"), (2.25, "Delete End PageDown"), (5.25, "ArrowLeft ArrowDown ArrowRight")] { row(y, 15.25, ones(keys)) }
    row(4.25, 16.25, ones("ArrowUp"))
    if iso { out[positions.firstIndex(of: "Enter")!] = CGRect(x: 13.5, y: 2.25, width: 1.5, height: 2) } // the lower half is narrower: see KeyboardView
    return out
}

private func place(_ i: Int) -> CGPoint { spots[i].map { CGPoint(x: $0.midX / board.width, y: $0.midY / board.height) } ?? .zero }

let letters = Set(positions.indices.filter { positions[$0].count == 4 && positions[$0].hasPrefix("Key") })
let arrows = Set(positions.indices.filter { positions[$0].hasPrefix("Arrow") })

func lookSelftest() {
    var l = Look()
    l.brightness = 62
    let map = [UInt8](repeating: 0, count: 218)
    precondition(l.bytes(keymap: map) == [1, 79, 0xff, 2, 255, 255, 255] + map && Look(l.bytes(keymap: map)).brightness == 62)
    (l.effect, l.brightness, l.main, l.second) = ("Gradient", 50, "ff0000", "0000ff")
    let b = l.bytes(keymap: map), esc = 225, right = 225 + 4 * positions.firstIndex(of: "ArrowRight")!
    precondition(b.count == 657 && b[0] == 10 && b[esc] > 120 && b[esc + 2] < 8 && b[right] < 8 && b[right + 2] > 120 && b[esc + 3] == 0x70)
    precondition(Look(b).bytes(keymap: map)[225...] == b[225...]) // a painted board survives being read back
    for full in [false, true] {
        iso = full
        precondition(Set(spots.keys).subtracting([positions.firstIndex(of: "Custom_Fnkey")!]).isSubset(of: Set(physicalKeys)) && spots.count == (full ? 88 : 87))
        precondition(!spots.contains { a in spots.contains { $0.key != a.key && $0.value.insetBy(dx: 0.01, dy: 0.01).intersects(a.value) } } || full)
    }
}
