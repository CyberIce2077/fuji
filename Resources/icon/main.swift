import AppKit

// Draws the app icon: `make icon` writes AppIcon.icns and docs/icon.png. Mount Fuji as a keycap seen from the side, in
// the red it turns at dawn, with the sun behind it and the light under the key.
func shape(_ pts: [(CGFloat, CGFloat)]) -> NSBezierPath {
    let p = NSBezierPath()
    for (n, at) in pts.enumerated() { n == 0 ? p.move(to: NSPoint(x: at.0, y: at.1)) : p.line(to: NSPoint(x: at.0, y: at.1)) }
    p.close()
    return p
}

// On a 1024 canvas, from the bottom left. The top dips like a keycap's, or a crater; the sides run out like Fuji's.
func mountain() -> NSBezierPath {
    let p = NSBezierPath()
    p.move(to: NSPoint(x: 176, y: 286))
    p.curve(to: NSPoint(x: 420, y: 664), controlPoint1: NSPoint(x: 300, y: 372), controlPoint2: NSPoint(x: 370, y: 520))
    p.curve(to: NSPoint(x: 604, y: 664), controlPoint1: NSPoint(x: 470, y: 634), controlPoint2: NSPoint(x: 554, y: 634))
    p.curve(to: NSPoint(x: 848, y: 286), controlPoint1: NSPoint(x: 654, y: 520), controlPoint2: NSPoint(x: 724, y: 372))
    p.close()
    return p
}

func clipped(_ to: NSBezierPath, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    to.addClip()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

func icon(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let scale = NSAffineTransform()
    scale.scale(by: CGFloat(px) / 1024)
    scale.concat()
    // macOS's icon shape: an 824-point rounded square on a 1024 canvas.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824), edge = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    clipped(edge) {
        NSColor.black.setFill()
        tile.fill()
        // The sun, cut into slices that get thinner towards the horizon.
        clipped(NSBezierPath(ovalIn: NSRect(x: 292, y: 372, width: 440, height: 440))) {
            Eva.orange.setFill()
            NSRect(x: 292, y: 640, width: 440, height: 172).fill()
            for (y, h) in [(596, 32), (556, 26), (518, 20), (482, 14)] as [(CGFloat, CGFloat)] { NSRect(x: 292, y: y, width: 440, height: h).fill() }
        }
        let fuji = mountain()
        NSColor.black.setStroke() // keeps it apart from the sun
        fuji.lineWidth = 36
        fuji.stroke()
        clipped(fuji) {
            Eva.chip.setFill()
            tile.fill()
            color("8f0000").setFill() // the side away from the light
            shape([(604, 700), (560, 560), (610, 470), (572, 380), (640, 286), (900, 286), (900, 700)]).fill()
            Eva.text.setFill()
            shape([(380, 720), (644, 720), (690, 500), (632, 566), (596, 486), (548, 560), (508, 470), (462, 556), (418, 494), (386, 548), (330, 480)]).fill()
        }
        // The light under the key.
        Eva.orange.setFill()
        cut(NSRect(x: 176, y: 232, width: 672, height: 26), 13).fill()
        for y in [tile.maxY - 78, tile.minY] { drawHazard(NSRect(x: tile.minX, y: y + 8, width: tile.width, height: 62), Eva.orange) }
    }
    edge.lineWidth = 12
    Eva.orange.setStroke()
    edge.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
for size in [16, 32, 128, 256, 512] {
    try! icon(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try! icon(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
