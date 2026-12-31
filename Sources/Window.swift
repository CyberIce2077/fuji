import AppKit

final class Window: NSObject {
    private let model = Model()
    private lazy var lighting = LightingPage(model)
    private lazy var keys = KeysPage(model)
    private lazy var nav = [("照明", "LIGHTING"), ("配列", "KEYS")].map { Chip($0.0, $0.1, height: 36, leading: true, target: self, action: #selector(navigate)) }
    private lazy var content = [lighting.view, keys.view]
    private let link = Badge(), detail = note("")

    private lazy var window: NSWindow = {
        let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1080, height: 740),
                         styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: true)
        w.title = "Fuji"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = .black
        w.colorSpace = .sRGB // or an animated view can flicker between two shades after a move to another display
        w.contentView = makeContent()
        return w
    }()

    func show() {
        model.onUpdate = { [weak self] in self?.refresh() }
        select(min(max(prefs.integer(forKey: "page"), 0), nav.count - 1))
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil) // or the hex field, the only text field, starts out being edited
        if !window.setFrameUsingName("Window") { window.center() }
        window.setFrameAutosaveName("Window")
        model.start()
        refresh()
    }

    private func refresh() {
        // Only what needs attention gets a badge.
        link.isHidden = model.link == .online || model.link == .standby
        if model.link == .failed { link.show("警告", "FAILED", Eva.red) } else { link.show("切断", "UNPLUGGED", Eva.red) }
        detail.stringValue = switch model.link {
        case .offline: "Your changes are kept for when the keyboard is back."
        case .failed: model.problem + " Unplug the keyboard and plug it back in."
        default: model.firmware.isEmpty ? "" : "Firmware " + (model.firmware.split(separator: "_").first { $0.hasPrefix("V") }.map(String.init) ?? model.firmware)
        }
        detail.toolTip = model.firmware
        lighting.refresh()
        keys.refresh()
    }

    @objc private func navigate(_ sender: Chip) { select(nav.firstIndex(of: sender)!) }

    private func select(_ i: Int) {
        prefs.set(i, forKey: "page")
        for (n, b) in nav.enumerated() { b.on = n == i }
        for (n, v) in content.enumerated() { v.isHidden = n != i }
    }

    private func makeContent() -> NSView {
        let root = Fill(.black), sidebar = Fill(Eva.panel, edge: true), pages = NSView()
        let brand = stack([Logo(), label("FUJI", size: 15, weight: .heavy), label("DARK PROJECT 87", size: 10, weight: .medium, color: Eva.ember)], spacing: 2)
        brand.setCustomSpacing(10, after: brand.arrangedSubviews[0])
        let navStack = stack(nav, spacing: 8)
        stretch(navStack)
        let hazard = Hazard(), side = stack([brand, navStack, NSView(), link, detail, hazard], spacing: 24)
        side.setCustomSpacing(8, after: link)
        side.setCustomSpacing(12, after: detail)
        side.setHuggingPriority(.defaultLow, for: .vertical)
        side.edgeInsets = NSEdgeInsets(top: 46, left: 14, bottom: 16, right: 14)
        for v in [navStack, detail, hazard] { v.widthAnchor.constraint(equalTo: side.widthAnchor, constant: -28).isActive = true }
        pin(side, in: sidebar)
        content.forEach { pin($0, in: pages) }
        let scan = Scanlines()
        for v in [sidebar, pages, scan] {
            v.translatesAutoresizingMaskIntoConstraints = false
            root.addSubview(v)
        }
        pin(scan, in: root)
        NSLayoutConstraint.activate([
            root.widthAnchor.constraint(equalToConstant: 1080),
            root.heightAnchor.constraint(equalToConstant: 740),
            sidebar.topAnchor.constraint(equalTo: root.topAnchor),
            sidebar.bottomAnchor.constraint(equalTo: root.bottomAnchor),
            sidebar.leadingAnchor.constraint(equalTo: root.leadingAnchor),
            sidebar.widthAnchor.constraint(equalToConstant: 176),
            pages.topAnchor.constraint(equalTo: root.topAnchor, constant: 34),
            pages.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20),
            pages.leadingAnchor.constraint(equalTo: sidebar.trailingAnchor, constant: 20),
            pages.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -20),
        ])
        return root
    }
}

// A page: its title, the keyboard in a panel, and the controls in panels side by side under it.
private func makePage(_ header: NSView, _ keyboard: KeyboardView, _ panels: [(NSView, CGFloat?)]) -> NSView {
    let boxes = panels.map { content, width in
        let p = Panel(content)
        if let width { p.widthAnchor.constraint(equalToConstant: width).isActive = true }
        return p
    }
    let row = stack(boxes, vertical: false, spacing: 14, align: .top)
    row.distribution = .fill
    for b in boxes { b.heightAnchor.constraint(equalTo: row.heightAnchor).isActive = true }
    let page = stack([header, keyboard, row], spacing: 14)
    stretch(page)
    return page
}

private func chips(_ list: [Chip]) -> NSStackView {
    let row = stack(list, vertical: false, spacing: 6)
    row.distribution = .fillEqually
    return row
}

final class LightingPage: NSObject {
    private(set) lazy var view = makeContent()
    private let model: Model
    private let keyboard = KeyboardView(.lights)
    private let help = label("", size: 11, color: Eva.dim)
    private var selection: Set<Int> = [] // Custom: the keys a color goes to; none is all of them
    private var tab = 0
    private lazy var tabs = ["MAIN", "SECOND"].map { Chip("", $0, height: 26, target: self, action: #selector(pickTab)) }
    private lazy var swatches = [("a6ddf8", "Frost"), ("55aee6", "Glacier"), ("2f8fd8", "Ice blue"), ("1a4fa0", "Deep sea"),
                                 ("00e5ff", "Cyan"), ("7b61ff", "Aurora"), ("ff4fd8", "Magenta"), ("ff2d55", "Red"),
                                 ("ff8a00", "Orange"), ("ffd60a", "Amber"), ("30d158", "Green"), ("ffffff", "White")]
        .map { Swatch($0.0, name: $0.1, target: self, action: #selector(pickSwatch)) }
    private let picker = Picker()
    private let colorNote = label("", size: 11, color: Eva.dim)
    private lazy var kinds = (effects + styles).map { ($0.name, Chip("", $0.name.uppercased(), height: 26, target: self, action: #selector(pickEffect))) }
    private let speed = MeterSlider(value: 3, minValue: 1, maxValue: 5, target: nil, action: nil), speedValue = label("", size: 13, weight: .bold)
    private let brightness = MeterSlider(value: 100, minValue: 0, maxValue: 100, target: nil, action: nil), brightnessValue = label("", size: 13, weight: .bold)
    private lazy var ways = (0..<4).map { _ in Chip("", "", height: 26, target: self, action: #selector(pickWay)) }
    private lazy var groups = [("ALL", Set<Int>()), ("LETTERS", letters), ("ARROWS", arrows)].map { ($0.1, Chip("", $0.0, height: 26, target: self, action: #selector(pickGroup))) }
    private lazy var rainbow = Chip("", "RAINBOW", height: 26, role: .checkBox, target: self, action: #selector(pickRainbow))
    private lazy var sleep = Chip("消灯", "OFF WITH THE MAC", height: 30, role: .checkBox, target: self, action: #selector(pickSleep))
    private let sleepNote = note("")
    private let wayTitle = heading("方向", "DIRECTION"), groupTitle = heading("範囲", "KEYS")
    private lazy var wayRow = chips(ways)
    private lazy var groupRow = chips(groups.map(\.1))
    private var speedRow: NSView?

    init(_ model: Model) { self.model = model }

    func refresh() {
        let look = model.look, custom = look.effect == "Custom"
        if !custom { selection = [] }
        if !look.mixes { tab = 0 }
        keyboard.look = look
        keyboard.started = model.started
        keyboard.picks = custom
        keyboard.selected = selection
        help.stringValue = custom ? "Click a key, or drag a box over several. Shift adds to them." : "Pick CUSTOM to color single keys."
        for (name, chip) in kinds { chip.on = name == look.effect }
        rainbow.isHidden = look.painted || look.effect == "Color Cycle"
        rainbow.on = look.rainbow
        tabs[1].isHidden = !look.mixes
        tabs[0].isHidden = !look.mixes
        for (n, t) in tabs.enumerated() { t.on = n == tab }
        (tabs[0].name, tabs[1].name) = look.effect == "Duo" ? ("LETTERS", "THE REST") : ("MAIN", "SECOND")
        colorNote.stringValue = look.ownColors ? (rainbow.isHidden ? "Its own colors" : "") : !custom ? "" : selection.isEmpty ? "All keys" : selection.count == 1 ? "\(legend(positions[selection.first!])) key" : "\(selection.count) keys"
        swatches.forEach { $0.selected = $0.hex == shown && !look.ownColors }
        picker.show(shown)
        speedRow?.isHidden = !look.moves
        speed.integerValue = look.speed
        speedValue.stringValue = "\(look.speed)"
        brightness.integerValue = look.brightness
        brightnessValue.stringValue = "\(look.brightness)%"
        let dirs = look.dirs
        for (n, chip) in ways.enumerated() {
            chip.isHidden = n >= dirs.count
            guard n < dirs.count else { continue }
            chip.name = dirs[n].0
            chip.setAccessibilityLabel(dirs[n].1)
            chip.toolTip = dirs[n].1
            chip.on = look.direction == dirs[n].2 || n == 0 && !dirs.contains { $0.2 == look.direction }
        }
        for v in [wayTitle, wayRow] { v.isHidden = dirs.isEmpty }
        for v in [groupTitle, groupRow] { v.isHidden = !custom }
        for (set, chip) in groups { chip.on = set == selection }
        sleep.on = Agent.installed
    }

    private var shown: String {
        let look = model.look
        return tab == 1 ? look.second : selection.min().flatMap { look.keys[$0] } ?? look.main
    }

    private func apply(_ c: String) {
        var look = model.look
        if tab == 1 {
            look.second = c
        } else if look.effect == "Custom", !selection.isEmpty {
            for i in selection { look.keys[i] = c }
        } else {
            look.main = c
            if look.effect == "Custom" { look.keys = [:] }
        }
        if !look.painted, look.effect != "Color Cycle" { look.rainbow = false } // or the color wouldn't show
        model.look = look
    }

    @objc private func pickSwatch(_ s: Swatch) { apply(s.hex) }
    @objc private func pickTab(_ c: Chip) { tab = tabs.firstIndex(of: c)!; refresh() }
    @objc private func pickEffect(_ c: Chip) { model.look.effect = kinds.first { $0.1 === c }!.0 }
    @objc private func pickWay(_ c: Chip) { model.look.direction = model.look.dirs[ways.firstIndex(of: c)!].2 }
    @objc private func pickGroup(_ c: Chip) { selection = groups.first { $0.1 === c }!.0; refresh() }
    @objc private func pickRainbow() { model.look.rainbow.toggle() }
    @objc private func speedChanged() { model.look.speed = speed.integerValue }
    @objc private func brightnessChanged() { model.look.brightness = brightness.integerValue }

    @objc private func pickSleep() {
        do {
            try Agent.setInstalled(!Agent.installed)
            sleepNote.stringValue = sleepHelp
        } catch { sleepNote.stringValue = "\(error)" }
        refresh()
    }

    private let sleepHelp = "Lights off when the Mac sleeps, locks or shuts down. Also puts your settings back at login, unlock and when you plug the keyboard in."

    private func makeContent() -> NSView {
        keyboard.onSelect = { [weak self] in self?.selection = $0; self?.refresh() }
        picker.onPick = { [weak self] in self?.apply($0) }
        sleepNote.stringValue = sleepHelp

        let presets = stack(swatches, vertical: false, spacing: 0)
        presets.distribution = .fillEqually
        let title = stack([heading("色彩", "COLOR"), NSView(), colorNote] + tabs + [rainbow], vertical: false)
        title.distribution = .fill
        title.heightAnchor.constraint(equalToConstant: 26).isActive = true
        let colorBox = stack([title, presets, picker], spacing: 10)
        stretch(colorBox)

        let all = kinds.map(\.1)
        let effectBox = stack([heading("効果", "EFFECT")] + stride(from: 0, to: 9, by: 3).map { chips(Array(all[$0..<$0 + 3])) } + [rule(), heading("配色", "STYLE")]
            + stride(from: 9, to: 13, by: 2).map { chips(Array(all[$0..<$0 + 2])) }, spacing: 8)
        stretch(effectBox)

        let levels = [("輝度", "BRIGHTNESS", brightness, brightnessValue, #selector(brightnessChanged)), ("速度", "SPEED", speed, speedValue, #selector(speedChanged))].map { kanji, name, slider, value, action in
            slider.target = self
            slider.action = action
            slider.setAccessibilityLabel(name.capitalized)
            let top = stack([heading(kanji, name), NSView(), value], vertical: false)
            top.distribution = .fill
            let box = stack([top, slider], spacing: 2)
            stretch(box)
            return box
        }
        speedRow = levels[1]
        let levelBox = stack(levels + [wayTitle, wayRow, groupTitle, groupRow, rule(), sleep, sleepNote], spacing: 8)
        stretch(levelBox)

        return makePage(pageHeader("照明", "LIGHTING", "", trailing: help), keyboard, [(colorBox, 246), (effectBox, nil), (levelBox, 236)])
    }
}

final class KeysPage: NSObject {
    private(set) lazy var view = makeContent()
    private let model: Model
    private let keyboard = KeyboardView(.keys)
    private var key = positions.firstIndex(of: "CapsLock")!
    private let keyMenu = Menu(frame: .zero, pullsDown: false), targetMenu = Menu(frame: .zero, pullsDown: false)
    private let state = label("", size: 11, color: Eva.dim), list = note("")
    private lazy var usual = ["ControlLeft", "Escape", "MetaLeft", "AltLeft", "Backspace", "Delete"].map { code in
        (usages[code]!, Chip("", keyName(code).uppercased(), height: 26, target: self, action: #selector(usualPicked)))
    }
    private lazy var back = Chip("", "RESET KEY", height: 26, role: .button, target: self, action: #selector(reset))
    private lazy var all = Chip("", "RESET ALL", height: 26, role: .button, target: self, action: #selector(resetAll))

    init(_ model: Model) { self.model = model }

    private func name(_ usage: UInt8) -> String { targets.first { $0.value == usage }.map { keyName($0.key) } ?? "Code \(usage)" }

    func refresh() {
        let now = model.target(key), remaps = model.remaps
        keyboard.selected = [key]
        keyboard.targets = Dictionary(uniqueKeysWithValues: remaps.map { i in
            let usage = model.target(i)!
            return (i, targets.first { $0.value == usage }.map { legend($0.key) } ?? "\(usage)")
        })
        keyMenu.selectItem(withTag: key)
        targetMenu.selectItem(withTag: now.map(Int.init) ?? 0)
        state.stringValue = now == nil ? "Does what's printed on it" : "Changed"
        for (usage, chip) in usual { chip.on = usage == now }
        back.isHidden = now == nil
        all.isHidden = remaps.isEmpty
        list.attributedStringValue = remaps.isEmpty ? text("None. Pick a key and what it acts as.", 11, .regular, Eva.dim) : pairs(remaps.map { (keyName(positions[$0]).uppercased(), name(model.target($0)!)) })
    }

    @objc private func keyPicked() { key = keyMenu.selectedTag(); refresh() }
    @objc private func targetPicked() { model.remap([key], to: targetMenu.selectedTag() == 0 ? nil : UInt8(targetMenu.selectedTag())) }
    @objc private func usualPicked(_ c: Chip) { model.remap([key], to: usual.first { $0.1 === c }!.0) }
    @objc private func reset() { model.remap([key], to: nil) }
    @objc private func resetAll() { model.remap(model.remaps, to: nil) }

    private func makeContent() -> NSView {
        keyboard.onSelect = { [weak self] in if let i = $0.first { self?.key = i; self?.refresh() } }
        for i in physicalKeys { keyMenu.menu!.addItem(withTitle: keyName(positions[i]).uppercased(), action: nil, keyEquivalent: "").tag = i }
        targetMenu.menu!.addItem(withTitle: "ITSELF", action: nil, keyEquivalent: "").tag = 0
        for t in targets { targetMenu.menu!.addItem(withTitle: keyName(t.key).uppercased(), action: nil, keyEquivalent: "").tag = Int(t.value) }
        for (menu, action, name) in [(keyMenu, #selector(keyPicked), "Key"), (targetMenu, #selector(targetPicked), "Acts as")] {
            menu.isBordered = false
            menu.font = mono(20, .heavy)
            menu.target = self
            menu.action = action
            menu.setAccessibilityLabel(name)
        }
        let one = stack([heading("鍵", "KEY"), keyMenu, state, back], spacing: 6)
        let to = stack([heading("動作", "ACTS AS"), targetMenu, rule()] + stride(from: 0, to: usual.count, by: 2).map { chips(usual[$0..<$0 + 2].map(\.1)) }, spacing: 8)
        stretch(to)
        let changed = stack([heading("変更", "CHANGED KEYS"), list, all], spacing: 10)
        keyMenu.widthAnchor.constraint(equalTo: one.widthAnchor).isActive = true
        one.setCustomSpacing(14, after: state)
        list.widthAnchor.constraint(equalTo: changed.widthAnchor).isActive = true
        return makePage(pageHeader("配列", "KEYS", "Click a key, then choose what it acts as."), keyboard, [(one, 236), (to, 300), (changed, nil)])
    }
}
