// Draws Fuji's app icon and writes Resources/AppIcon.icns.
// Run from the repo root: swift Resources/icon.swift [preview.png]
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

func polygon(_ ctx: CGContext, _ pts: [(CGFloat, CGFloat)]) {
    ctx.beginPath()
    ctx.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
    for p in pts.dropFirst() { ctx.addLine(to: CGPoint(x: p.0, y: p.1)) }
    ctx.closePath()
}

func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: nil)!
}

func vertical(_ ctx: CGContext, _ colors: [CGColor], from: CGFloat, to: CGFloat) {
    ctx.drawLinearGradient(gradient(colors), start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}

let rainbow = [0xFF3B6B, 0xFFB13B, 0x5BFF8F, 0x3BD8FF, 0x6B5BFF, 0xFF3BD8].map { color($0) }

// Canvas follows Apple's macOS grid: 1024 points, an 824-point rounded square with room for the shadow.
func draw(_ ctx: CGContext) {
    let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.28))
    ctx.addPath(shape)
    ctx.setFillColor(color(0x120F2E))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(shape)
    ctx.clip()
    vertical(ctx, [color(0x2A1D5C), color(0x0B0A1C)], from: 924, to: 100)

    // RGB underglow spilling out from under the keycap.
    ctx.saveGState()
    ctx.setAlpha(0.55)
    ctx.drawRadialGradient(gradient([color(0xB14BFF), color(0x3BD8FF, 0.35), color(0x3BD8FF, 0)]),
                           startCenter: CGPoint(x: 512, y: 270), startRadius: 0,
                           endCenter: CGPoint(x: 512, y: 270), endRadius: 420, options: [])
    ctx.restoreGState()

    // Keycap: body, then the dished top face set back towards the top.
    let body = CGPath(roundedRect: CGRect(x: 242, y: 250, width: 540, height: 520), cornerWidth: 96, cornerHeight: 96, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 40, color: color(0x000000, 0.5))
    ctx.addPath(body)
    ctx.setFillColor(color(0x1E2030))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(body)
    ctx.clip()
    vertical(ctx, [color(0x3A3D55), color(0x17182A)], from: 770, to: 250)
    ctx.restoreGState()

    let faceRect = CGRect(x: 302, y: 340, width: 420, height: 400)
    let face = CGPath(roundedRect: faceRect, cornerWidth: 70, cornerHeight: 70, transform: nil)
    ctx.saveGState()
    ctx.addPath(face)
    ctx.clip()
    vertical(ctx, [color(0x2C2558), color(0x4B2F78)], from: 740, to: 340)

    // Sun behind the mountain.
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: 548, y: 560, width: 120, height: 120))
    ctx.clip()
    vertical(ctx, [color(0xFFB13B), color(0xFF3B6B)], from: 680, to: 560)
    ctx.restoreGState()

    // Mt. Fuji: flat-topped cone with a jagged snow cap.
    let peakL: (CGFloat, CGFloat) = (478, 640), peakR: (CGFloat, CGFloat) = (546, 640)
    ctx.saveGState()
    polygon(ctx, [(282, 340), (282, 395), peakL, peakR, (742, 395), (742, 340)])
    ctx.clip()
    vertical(ctx, [color(0x4F7BE0), color(0x1F2F78)], from: 640, to: 340)
    ctx.restoreGState()
    polygon(ctx, [peakL, peakR, (590, 572), (566, 582), (548, 556), (530, 584), (512, 560), (492, 586), (472, 562), (434, 572)])
    ctx.setFillColor(color(0xF4F8FF))
    ctx.fillPath()
    ctx.restoreGState()

    // Thin rim light on the face edge.
    ctx.addPath(face)
    ctx.setStrokeColor(color(0xFFFFFF, 0.12))
    ctx.setLineWidth(4)
    ctx.strokePath()

    // RGB strip along the base of the keycap.
    ctx.saveGState()
    let strip = CGPath(roundedRect: CGRect(x: 282, y: 262, width: 460, height: 14), cornerWidth: 7, cornerHeight: 7, transform: nil)
    ctx.setShadow(offset: .zero, blur: 24, color: color(0x8A5BFF, 0.9))
    ctx.addPath(strip)
    ctx.setFillColor(color(0x8A5BFF))
    ctx.fillPath()
    ctx.addPath(strip)
    ctx.clip()
    ctx.drawLinearGradient(gradient(rainbow), start: CGPoint(x: 282, y: 0), end: CGPoint(x: 742, y: 0), options: [])
    ctx.restoreGState()
    ctx.restoreGState()

    // Hairline edge so the tile reads on light and dark backgrounds.
    ctx.addPath(shape)
    ctx.setStrokeColor(color(0xFFFFFF, 0.08))
    ctx.setLineWidth(2)
    ctx.strokePath()
}

func render(_ px: Int) -> Data {
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0,
                        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    ctx.interpolationQuality = .high
    draw(ctx)
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using: .png, properties: [:])!
}

let set = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: set)
try! FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    try! render(pt).write(to: set.appendingPathComponent("icon_\(pt)x\(pt).png"))
    try! render(pt * 2).write(to: set.appendingPathComponent("icon_\(pt)x\(pt)@2x.png"))
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"]
try! p.run()
p.waitUntilExit()
try! render(1024).write(to: URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "/dev/null"))
