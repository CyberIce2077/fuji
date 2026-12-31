import AppKit

// The look, see docs/DESIGN.md (the pieces come from Icebox Fans & Lights): black, orange structure, a colored fill only for a state,
// kanji next to English (never instead of it), KEY:VALUE readouts and hazard stripes.
enum Eva {
    static let orange = color("ff9a1f")               // structure, keys, what's selected
    static let ember = color("b0702a")                // kanji and quiet labels: orange, dimmed but still readable
    static let line = color("583916")                 // rules, outlines, hazard stripes, empty meter segments
    static let green = color("5be08a")                // fine
    static let greenRule = color("548d67")            // the thin rules around a page title
    static let red = color("e8302a")                  // hot, error, offline
    static let chip = color("d70000")                 // the logo
    static let text = color("e9e6e0")
    static let dim = color("9a958c")
    static let panel = color("0b0907")
}

func color(_ hex: String) -> NSColor {
    let v = Int(hex, radix: 16) ?? 0
    return NSColor(srgbRed: CGFloat(v >> 16 & 0xff) / 255, green: CGFloat(v >> 8 & 0xff) / 255, blue: CGFloat(v & 0xff) / 255, alpha: 1)
}

func hex(_ c: NSColor) -> String {
    let c = c.usingColorSpace(.sRGB) ?? c
    return String(format: "%02x%02x%02x", Int(round(c.redComponent * 255)), Int(round(c.greenComponent * 255)), Int(round(c.blueComponent * 255)))
}

func mono(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont { .monospacedSystemFont(ofSize: size, weight: weight) }

func text(_ s: String, _ size: CGFloat = 12, _ weight: NSFont.Weight = .regular, _ c: NSColor = Eva.text) -> NSAttributedString {
    NSAttributedString(string: s, attributes: [.font: mono(size, weight), .foregroundColor: c])
}

func + (a: NSAttributedString, b: NSAttributedString) -> NSAttributedString {
    let s = NSMutableAttributedString(attributedString: a)
    s.append(b)
    return s
}

// KEY:VALUE pairs, orange keys and quiet values, two spaces apart.
func pairs(_ list: [(String, String)], size: CGFloat = 11) -> NSAttributedString {
    list.enumerated().reduce(NSAttributedString()) { $0 + text(($1.offset > 0 ? "  " : "") + $1.element.0 + ":", size, .medium, Eva.orange) + text($1.element.1, size, .regular, Eva.dim) }
}

func label(_ s: String, size: CGFloat = 12, weight: NSFont.Weight = .regular, color: NSColor = Eva.text) -> NSTextField {
    let l = NSTextField(labelWithString: s)
    l.font = mono(size, weight)
    l.textColor = color
    return l
}

func note(_ s: String) -> NSTextField {
    let l = NSTextField(wrappingLabelWithString: s)
    l.font = mono(11)
    l.textColor = Eva.dim
    l.isSelectable = false
    return l
}

func stack(_ views: [NSView], vertical: Bool = true, spacing: CGFloat = 8, align: NSLayoutConstraint.Attribute? = nil) -> NSStackView {
    let s = NSStackView(views: views)
    s.orientation = vertical ? .vertical : .horizontal
    s.spacing = spacing
    s.alignment = align ?? (vertical ? .leading : .centerY)
    return s
}

// Make every arranged view as wide as its vertical stack.
func stretch(_ s: NSStackView) {
    for v in s.arrangedSubviews { v.widthAnchor.constraint(equalTo: s.widthAnchor).isActive = true }
}

func pin(_ v: NSView, in parent: NSView, inset: CGFloat = 0) {
    v.translatesAutoresizingMaskIntoConstraints = false
    parent.addSubview(v)
    NSLayoutConstraint.activate([
        v.topAnchor.constraint(equalTo: parent.topAnchor, constant: inset),
        v.bottomAnchor.constraint(equalTo: parent.bottomAnchor, constant: -inset),
        v.leadingAnchor.constraint(equalTo: parent.leadingAnchor, constant: inset),
        v.trailingAnchor.constraint(equalTo: parent.trailingAnchor, constant: -inset),
    ])
}

// A thin rule: dim orange between sections, green around a page title.
func rule(_ c: NSColor = Eva.line) -> NSView {
    let v = NSBox()
    v.boxType = .custom
    v.borderWidth = 0
    v.fillColor = c
    v.heightAnchor.constraint(equalToConstant: 1).isActive = true
    return v
}

// A section's name inside a panel.
func heading(_ kanji: String, _ name: String) -> NSTextField {
    let l = label("")
    l.attributedStringValue = text(kanji + " ", 11, .semibold, Eva.ember) + text(name, 11, .bold, Eva.orange)
    l.setAccessibilityLabel(name.capitalized)
    return l
}

// A box with its top-left and bottom-right corners cut at 45°.
func cut(_ r: NSRect, _ c: CGFloat, flipped: Bool = false) -> NSBezierPath {
    let (top, bottom) = flipped ? (r.minY, r.maxY) : (r.maxY, r.minY), d = flipped ? -c : c
    let p = NSBezierPath()
    p.move(to: NSPoint(x: r.minX + c, y: top))
    p.line(to: NSPoint(x: r.maxX, y: top))
    p.line(to: NSPoint(x: r.maxX, y: bottom + d))
    p.line(to: NSPoint(x: r.maxX - c, y: bottom))
    p.line(to: NSPoint(x: r.minX, y: bottom))
    p.line(to: NSPoint(x: r.minX, y: top - d))
    p.close()
    return p
}

// The one surface pages are built on.
final class Panel: NSView {
    init(_ content: NSView, inset: CGFloat = 16) {
        super.init(frame: .zero)
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: topAnchor, constant: inset),
            content.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -inset),
            content.leadingAnchor.constraint(equalTo: leadingAnchor, constant: inset),
            content.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -inset),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ r: NSRect) {
        let p = cut(bounds.insetBy(dx: 0.5, dy: 0.5), 12)
        Eva.panel.setFill()
        p.fill()
        Eva.line.setStroke()
        p.stroke()
    }
}

func drawHazard(_ r: NSRect, _ c: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    NSBezierPath(rect: r).addClip()
    c.setFill()
    for x in stride(from: r.minX - r.height, to: r.maxX, by: r.height * 1.5) {
        let p = NSBezierPath()
        p.move(to: NSPoint(x: x, y: r.minY))
        p.line(to: NSPoint(x: x + r.height * 0.7, y: r.minY))
        p.line(to: NSPoint(x: x + r.height * 1.7, y: r.maxY))
        p.line(to: NSPoint(x: x + r.height, y: r.maxY))
        p.close()
        p.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
}

final class Hazard: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 8) }
    override func draw(_ r: NSRect) { drawHazard(bounds, Eva.line) }
}

// The logo: a red chip that says 富士, Fuji, between hazard stripes.
final class Logo: NSView {
    override var intrinsicContentSize: NSSize { NSSize(width: 74, height: 44) }

    override func draw(_ r: NSRect) { Logo.draw(in: bounds) }

    static func draw(in b: NSRect) {
        let band = b.height * 0.23
        drawHazard(NSRect(x: b.minX, y: b.maxY - band, width: b.width, height: band), Eva.orange)
        drawHazard(NSRect(x: b.minX, y: b.minY, width: b.width, height: band), Eva.orange)
        let chip = NSRect(x: b.minX, y: b.minY + band + 2, width: b.width, height: b.height - 2 * band - 4)
        Eva.chip.setFill()
        chip.fill()
        let t = text("富士", chip.height * 0.82, .black, .black), s = t.size()
        t.draw(at: NSPoint(x: chip.midX - s.width / 2, y: chip.midY - s.height / 2))
        Eva.green.setFill()
        let eye = chip.height * 0.22
        for x in [chip.minX + eye, chip.maxX - 2 * eye] { NSRect(x: x, y: chip.midY - eye / 2, width: eye, height: eye).fill() }
    }
}

// A state: black text on its color.
final class Badge: NSView {
    private var fill = Eva.line, words = NSAttributedString()

    func show(_ kanji: String, _ name: String, _ c: NSColor) {
        fill = c
        words = text("\(kanji) \(name)", 11, .bold, .black)
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityValue(name.capitalized)
        invalidateIntrinsicContentSize()
        needsDisplay = true
    }

    override var intrinsicContentSize: NSSize { NSSize(width: ceil(words.size().width) + 14, height: 20) }

    override func draw(_ r: NSRect) {
        fill.setFill()
        bounds.fill()
        words.draw(at: NSPoint(x: 7, y: bounds.midY - words.size().height / 2))
    }
}

// A slanted segment bar, ▰▰▰▱▱.
func drawMeter(_ r: NSRect, _ percent: Int, _ c: NSColor, segments: Int = 20) {
    let step = r.width / CGFloat(segments), slant = min(r.height * 0.5, step * 0.35)
    let lit = percent <= 0 ? 0 : max(1, Int((Double(percent) / 100 * Double(segments)).rounded()))
    for i in 0..<segments {
        let x = r.minX + CGFloat(i) * step, w = step - 2
        let p = NSBezierPath()
        p.move(to: NSPoint(x: x, y: r.minY))
        p.line(to: NSPoint(x: x + w - slant, y: r.minY))
        p.line(to: NSPoint(x: x + w, y: r.maxY))
        p.line(to: NSPoint(x: x + slant, y: r.maxY))
        p.close()
        (i < lit ? c : Eva.line.withAlphaComponent(0.55)).setFill()
        p.fill()
    }
}

// A choice or a switch: orange outline and text when it's on, dim when it isn't.
class Chip: NSButton {
    var on = false {
        didSet {
            needsDisplay = true
            setAccessibilityValue(on ? 1 : 0)
        }
    }
    private let kanji: String, leading: Bool
    var name: String {
        didSet {
            guard name != oldValue else { return }
            title = name
            setAccessibilityLabel(name.capitalized)
            invalidateIntrinsicContentSize()
            needsDisplay = true
        }
    }

    init(_ kanji: String, _ name: String, height: CGFloat = 30, leading: Bool = false, role: NSAccessibility.Role = .radioButton, target: AnyObject, action: Selector) {
        self.kanji = kanji
        self.name = name
        self.leading = leading
        super.init(frame: .zero)
        title = name
        isBordered = false
        self.target = target
        self.action = action
        setAccessibilityLabel(name.capitalized)
        setAccessibilityRole(role)
        heightAnchor.constraint(equalToConstant: height).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize { NSSize(width: ceil(words.size().width) + 22, height: NSView.noIntrinsicMetric) }

    private var words: NSAttributedString {
        let k = kanji.isEmpty ? NSAttributedString() : text(kanji + " ", 12, .semibold, on ? Eva.orange : Eva.ember)
        return k + text(name, 12, on ? .bold : .medium, on ? Eva.orange : Eva.dim)
    }

    override func draw(_ r: NSRect) {
        let p = cut(bounds.insetBy(dx: 0.5, dy: 0.5), 6, flipped: isFlipped)
        Eva.orange.withAlphaComponent(isHighlighted ? 0.24 : on ? 0.12 : 0).setFill()
        p.fill()
        (on ? Eva.orange : Eva.line).setStroke()
        p.stroke()
        let w = words, s = w.size()
        w.draw(at: NSPoint(x: leading ? 11 : bounds.midX - s.width / 2, y: bounds.midY - s.height / 2))
    }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }

    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { bounds.fill() }
}

// NSSlider with its keyboard and VoiceOver support, drawn as a segment bar.
final class MeterSlider: NSSlider {
    final class Cell: NSSliderCell {
        override func drawBar(inside r: NSRect, flipped: Bool) {
            let bar = NSRect(x: r.minX, y: r.midY - 5, width: r.width, height: 10)
            let share = maxValue > minValue ? (doubleValue - minValue) / (maxValue - minValue) : 0
            drawMeter(bar, Int(share * 100), isEnabled ? Eva.orange : Eva.ember, segments: max(10, Int(r.width / 11)))
        }

        override func drawKnob(_ r: NSRect) {
            guard isEnabled else { return }
            Eva.text.setFill()
            NSRect(x: r.midX - 1.5, y: r.midY - 9, width: 3, height: 18).fill()
        }
    }

    override class var cellClass: AnyClass? {
        get { Cell.self }
        set {}
    }

    override var isEnabled: Bool { didSet { if isEnabled != oldValue { window?.invalidateCursorRects(for: self) } } }
    override func resetCursorRects() { if isEnabled { addCursorRect(bounds, cursor: .pointingHand) } }
}

final class Menu: NSPopUpButton {
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

// A page title between two green rules, with whatever belongs next to it on the right.
func pageHeader(_ kanji: String, _ name: String, _ detail: String, trailing: NSView? = nil) -> NSView {
    let title = label("")
    title.attributedStringValue = text(kanji + " ", 22, .heavy, Eva.orange) + text(name, 22, .heavy, Eva.orange)
    title.setAccessibilityLabel(name.capitalized)
    let row = stack([title, label(detail, size: 11, color: Eva.dim), NSView()] + (trailing.map { [$0] } ?? []), vertical: false, spacing: 14)
    row.distribution = .fill
    let s = stack([rule(Eva.greenRule), row, rule(Eva.greenRule)], spacing: 8)
    stretch(s)
    return s
}

// A square preset color.
final class Swatch: NSControl {
    let hex: String
    var selected = false { didSet { needsDisplay = true } }

    init(_ hex: String, name: String, target: AnyObject, action: Selector) {
        self.hex = hex
        super.init(frame: .zero)
        self.target = target
        self.action = action
        toolTip = name
        setAccessibilityElement(true)
        setAccessibilityLabel(name)
        setAccessibilityRole(.button)
        heightAnchor.constraint(equalToConstant: 28).isActive = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ r: NSRect) {
        let dot = NSBezierPath(rect: bounds.insetBy(dx: 3, dy: 4))
        color(hex).withAlphaComponent(isEnabled ? 1 : 0.4).setFill()
        dot.fill()
        NSColor.white.withAlphaComponent(0.12).setStroke()
        dot.stroke()
        guard selected else { return }
        let ring = NSBezierPath(rect: bounds.insetBy(dx: 1, dy: 1))
        ring.lineWidth = 2
        Eva.text.setStroke()
        ring.stroke()
    }

    override func mouseDown(with e: NSEvent) { if isEnabled { sendAction(action, to: target) } }
    override func accessibilityPerformPress() -> Bool { sendAction(action, to: target) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
}

// The app's own color picker: how strong and how light on the square, the hue on the strip below, or type the hex.
final class Picker: NSView, NSTextFieldDelegate {
    var onPick: (String) -> Void = { _ in }
    private var h: CGFloat = 0, s: CGFloat = 0, v: CGFloat = 1
    private var held: NSRect?
    private let field = NSTextField(string: "")

    override init(frame: NSRect) {
        super.init(frame: frame)
        field.font = mono(13, .bold)
        field.textColor = Eva.text
        field.backgroundColor = .black
        field.isBezeled = false
        field.isBordered = true
        field.focusRingType = .exterior
        field.target = self
        field.action = #selector(typed)
        field.setAccessibilityLabel("Color as hex")
        let row = stack([label("HEX", size: 11, weight: .bold, color: Eva.orange), field], vertical: false)
        row.translatesAutoresizingMaskIntoConstraints = false
        addSubview(row)
        NSLayoutConstraint.activate([heightAnchor.constraint(equalToConstant: 184), field.widthAnchor.constraint(equalToConstant: 90),
                                     row.leadingAnchor.constraint(equalTo: leadingAnchor), row.bottomAnchor.constraint(equalTo: bottomAnchor)])
    }

    required init?(coder: NSCoder) { fatalError() }

    // The hue of a grey is anyone's guess, so it stays where the strip was.
    func show(_ c: String) {
        if field.currentEditor() == nil { field.stringValue = "#" + c.uppercased() }
        guard c != hex(current) else { return }
        let n = color(c)
        if n.saturationComponent > 0, n.brightnessComponent > 0 { h = n.hueComponent }
        if n.brightnessComponent > 0 { s = n.saturationComponent }
        v = n.brightnessComponent
        needsDisplay = true
    }

    private var current: NSColor { NSColor(colorSpace: .sRGB, hue: h, saturation: s, brightness: v, alpha: 1) }
    private var strip: NSRect { NSRect(x: 0, y: 34, width: bounds.width, height: 16) }
    private var square: NSRect { NSRect(x: 0, y: 60, width: bounds.width, height: bounds.height - 60) }

    override func draw(_ r: NSRect) {
        NSGradient(colors: [.white, NSColor(colorSpace: .sRGB, hue: h, saturation: 1, brightness: 1, alpha: 1)], atLocations: [0, 1], colorSpace: .sRGB)!.draw(in: square, angle: 0)
        NSGradient(colors: [.black, NSColor.black.withAlphaComponent(0)], atLocations: [0, 1], colorSpace: .sRGB)!.draw(in: square, angle: 90)
        NSGradient(colors: (0...6).map { NSColor(colorSpace: .sRGB, hue: CGFloat($0) / 6, saturation: 1, brightness: 1, alpha: 1) }, atLocations: (0...6).map { CGFloat($0) / 6 }, colorSpace: .sRGB)!
            .draw(in: strip, angle: 0)
        Eva.line.setStroke()
        [square, strip].forEach { NSBezierPath(rect: $0.insetBy(dx: 0.5, dy: 0.5)).stroke() }
        mark(NSRect(x: square.minX + s * square.width - 6, y: square.minY + v * square.height - 6, width: 12, height: 12))
        mark(NSRect(x: strip.minX + h * strip.width - 3, y: strip.minY - 2, width: 6, height: strip.height + 4))
    }

    private func mark(_ r: NSRect) {
        for (inset, c) in [(CGFloat(0), NSColor.black), (1.5, .white)] {
            let p = NSBezierPath(rect: r.insetBy(dx: inset, dy: inset))
            p.lineWidth = 1.5
            c.setStroke()
            p.stroke()
        }
    }

    // A drag keeps changing what it started on, even outside its edges.
    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(nil)
        let p = convert(e.locationInWindow, from: nil)
        held = [square, strip].first { $0.insetBy(dx: 0, dy: -4).contains(p) }
        mouseDragged(with: e)
    }

    override func mouseDragged(with e: NSEvent) {
        guard let held else { return }
        let p = convert(e.locationInWindow, from: nil)
        let x = min(max((p.x - held.minX) / held.width, 0), 1), y = min(max((p.y - held.minY) / held.height, 0), 1)
        if held == strip { h = min(x, 0.9999) } else { (s, v) = (x, y) }
        needsDisplay = true
        field.stringValue = "#" + hex(current).uppercased()
        onPick(hex(current))
    }

    override func mouseUp(with e: NSEvent) { held = nil }

    @objc private func typed() {
        let c = field.stringValue.trimmingCharacters(in: CharacterSet(charactersIn: "# ")).lowercased()
        window?.makeFirstResponder(nil)
        guard c.count == 6, c.allSatisfy(\.isHexDigit) else { return field.stringValue = "#" + hex(current).uppercased() }
        show(c)
        onPick(c)
    }

    override func resetCursorRects() { [square, strip].forEach { addCursorRect($0, cursor: .pointingHand) } }
}

// Faint scanlines over everything, like a CRT. Never takes a click.
final class Scanlines: NSView {
    override func hitTest(_: NSPoint) -> NSView? { nil }

    override func draw(_ r: NSRect) {
        NSColor.black.withAlphaComponent(0.15).setFill()
        for y in stride(from: (r.minY / 3).rounded(.down) * 3, to: r.maxY, by: 3) { NSRect(x: r.minX, y: y, width: r.width, height: 1).fill(using: .sourceOver) }
    }
}

final class Fill: NSView {
    private let fill: NSColor, edge: Bool

    init(_ fill: NSColor, edge: Bool = false) {
        self.fill = fill
        self.edge = edge
        super.init(frame: .zero)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(_ r: NSRect) {
        fill.setFill()
        bounds.fill()
        guard edge else { return }
        Eva.line.setFill()
        NSRect(x: bounds.maxX - 1, y: 0, width: 1, height: bounds.height).fill()
    }
}
