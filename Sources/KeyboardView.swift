import AppKit

// The keyboard from above. On Lighting its keys glow as the real ones do, on Keys it shows what each one does.
final class KeyboardView: NSView {
    enum Mode { case lights, keys }

    var look = Look() { didSet { if look != oldValue { needsDisplay = true } } }
    var started = 0.0 // when the effect began, so the picture runs from the same point
    var targets: [Int: String] = [:] { didSet { if targets != oldValue { needsDisplay = true } } } // Keys: what the changed ones do
    var selected: Set<Int> = [] { didSet { if selected != oldValue { needsDisplay = true } } }
    var picks = true { didSet { if picks != oldValue { hovered = nil; window?.invalidateCursorRects(for: self) } } } // can keys be clicked?
    var onSelect: (Set<Int>) -> Void = { _ in }
    private let mode: Mode
    private var hovered: Int? { didSet { if hovered != oldValue { needsDisplay = true } } }
    private var anchor = NSPoint.zero, kept: Set<Int> = [], band: NSRect? // a drag from the anchor adds to what's kept
    private var timer: Timer?

    init(_ mode: Mode) {
        self.mode = mode
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Keyboard")
        heightAnchor.constraint(equalTo: widthAnchor, multiplier: (board.height + 0.5) / (board.width + 0.5)).isActive = true
        guard mode == .lights else { return }
        timer = Timer(timeInterval: 1 / 30, repeats: true) { [weak self] _ in
            guard let self, look.moves, !isHiddenOrHasHiddenAncestor, window?.occlusionState.contains(.visible) == true,
                  !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
            needsDisplay = true
        }
        RunLoop.main.add(timer!, forMode: .common) // also while a slider is being dragged
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }

    private var unit: CGFloat { bounds.width / (board.width + 0.5) }

    private func frame(_ i: Int) -> NSRect? {
        spots[i].map { NSRect(x: ($0.minX + 0.25) * unit, y: ($0.minY + 0.25) * unit, width: $0.width * unit, height: $0.height * unit).insetBy(dx: 2, dy: 2) }
    }

    // ISO's Enter is narrower at the bottom; every other key is a box with two cut corners.
    private func outline(_ i: Int, _ r: NSRect, _ c: CGFloat) -> NSBezierPath {
        guard iso, positions[i] == "Enter" else { return cut(r, c, flipped: true) }
        let step = r.minX + unit * 0.25, half = r.minY + unit - 4 + (r.height - 2 * unit + 4) // the top half ends where a key's row does
        let p = NSBezierPath()
        for (n, at) in [(r.minX + c, r.minY), (r.maxX, r.minY), (r.maxX, r.maxY - c), (r.maxX - c, r.maxY), (step, r.maxY), (step, half), (r.minX, half), (r.minX, r.minY + c)].enumerated() {
            n == 0 ? p.move(to: NSPoint(x: at.0, y: at.1)) : p.line(to: NSPoint(x: at.0, y: at.1))
        }
        p.close()
        return p
    }

    override func draw(_ dirty: NSRect) {
        let body = cut(bounds.insetBy(dx: 0.5, dy: 0.5), 12, flipped: true)
        NSColor.black.setFill()
        body.fill()
        let still = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let time = still ? 1.2 : Date().timeIntervalSinceReferenceDate - started
        let lights = mode == .lights ? Dictionary(uniqueKeysWithValues: spots.keys.map { ($0, look.light($0, time)) }) : [:]
        // The light under the keys first, so it shows in the gaps between them.
        for (i, (c, level)) in lights where level > 0.01 {
            c.withAlphaComponent(0.3 * level).setFill()
            NSBezierPath(rect: frame(i)!.insetBy(dx: -2, dy: -2)).fill()
        }
        for i in spots.keys { drawKey(i, lights[i]) }
        Eva.line.setStroke()
        body.stroke()
        if let band {
            Eva.orange.withAlphaComponent(0.1).setFill()
            band.fill(using: .sourceOver)
            Eva.orange.setStroke()
            NSBezierPath(rect: band.insetBy(dx: 0.5, dy: 0.5)).stroke()
        }
    }

    private func drawKey(_ i: Int, _ light: (NSColor, Double)?) {
        let r = frame(i)!, p = outline(i, r, 5), on = selected.contains(i) && picks, new = targets[i]
        var edge = Eva.line, ink = Eva.dim
        color("14110e").setFill()
        p.fill()
        if let (c, level) = light {
            c.withAlphaComponent(0.22 * level).setFill()
            p.fill()
            edge = Eva.line.blended(withFraction: min(1, level * 1.2), of: c) ?? c
            ink = Eva.line.blended(withFraction: min(1, 0.15 + level), of: c.blended(withFraction: 0.3, of: .white) ?? c) ?? c
        } else if new != nil {
            ink = Eva.orange
        }
        if on, light == nil { Eva.orange.withAlphaComponent(0.14).setFill(); p.fill() }
        p.lineWidth = on ? 2 : 1
        (on ? Eva.orange : hovered == i ? Eva.ember : edge).setStroke()
        p.stroke()
        let small = unit < 40
        if let new { // what it was in small above what it is now
            text(legend(positions[i]), 8, .medium, Eva.ember).draw(at: NSPoint(x: r.minX + 6, y: r.minY + 4))
            fit(new, 11, .bold, ink, in: NSRect(x: r.minX, y: r.minY + 10, width: r.width, height: r.height - 10))
        } else {
            fit(legend(positions[i]), small ? 9 : 11, .semibold, ink, in: r)
        }
    }

    private func fit(_ s: String, _ size: CGFloat, _ w: NSFont.Weight, _ c: NSColor, in r: NSRect) {
        var t = text(s, size, w, c)
        if t.size().width > r.width - 6 { t = text(s, max(7, size * (r.width - 6) / t.size().width), w, c) }
        t.draw(at: NSPoint(x: r.midX - t.size().width / 2, y: r.midY - t.size().height / 2))
    }

    // MARK: Picking keys

    private func key(at p: NSPoint) -> Int? { spots.keys.first { i in outline(i, frame(i)!, 5).contains(p) } }

    // Keys can be colored but not remapped when it's Fn.
    private func can(_ i: Int) -> Bool { picks && (mode == .lights || physicalKeys.contains(i)) }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(nil)
        guard picks else { return }
        anchor = convert(e.locationInWindow, from: nil)
        let adds = !e.modifierFlags.isDisjoint(with: [.shift, .command]) && mode == .lights, hit = key(at: anchor).flatMap { can($0) ? $0 : nil }
        kept = adds ? selected : []
        if let hit { onSelect(adds ? selected.symmetricDifference([hit]) : [hit]) } else if !adds, mode == .lights { onSelect([]) }
        if adds, hit != nil { kept = selected }
    }

    override func mouseDragged(with e: NSEvent) {
        guard picks, mode == .lights else { return }
        let p = convert(e.locationInWindow, from: nil)
        let box = NSRect(x: min(p.x, anchor.x), y: min(p.y, anchor.y), width: abs(p.x - anchor.x), height: abs(p.y - anchor.y))
        guard band != nil || max(box.width, box.height) > 4 else { return }
        band = box.intersection(bounds)
        onSelect(kept.union(spots.keys.filter { frame($0)!.intersects(box) }))
        needsDisplay = true
    }

    override func mouseUp(with e: NSEvent) { band = nil; needsDisplay = true }

    override func updateTrackingAreas() {
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
    }

    override func mouseMoved(with e: NSEvent) { hovered = key(at: convert(e.locationInWindow, from: nil)).flatMap { can($0) ? $0 : nil } }
    override func mouseExited(with e: NSEvent) { hovered = nil }
    override func resetCursorRects() { if picks { for i in spots.keys where can(i) { addCursorRect(frame(i)!, cursor: .pointingHand) } } }
}

// What's printed on a key.
func legend(_ code: String) -> String {
    let short = ["Escape": "Esc", "PrintScreen": "PrtSc", "ScrollLock": "ScrLk", "Pause": "Pause", "Backspace": "Back", "Insert": "Ins", "Delete": "Del",
                 "PageUp": "PgUp", "PageDown": "PgDn", "CapsLock": "Caps", "Space": "Space", "Custom_Fnkey": "Fn", "IntlBackslash": "\\", "K64": "\\",
                 "ArrowUp": "↑", "ArrowDown": "↓", "ArrowLeft": "←", "ArrowRight": "→", "Hash": "#"]
    if code == "K42" { return iso ? "#" : "\\" }
    for (prefix, s) in [("Shift", "Shift"), ("Control", "Ctrl"), ("Alt", "⌥"), ("Meta", "⌘")] where code.hasPrefix(prefix) { return s }
    return short[code] ?? keyName(code)
}
