// Draws Peek's app icon and menu bar icon into Peek/Assets.xcassets.
// Run from the repo root:  swift Tools/MakeIcons.swift
// Design "D, Desktop fan" (picked 2026-12-02): three windows fanned out on orange.
import AppKit

let assets = URL(fileURLWithPath: "Peek/Assets.xcassets")

func png(pixels: Int, draw: (CGContext, CGFloat) -> Void) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext
    // Draw in a top-left coordinate space.
    ctx.translateBy(x: 0, y: CGFloat(pixels))
    ctx.scaleBy(x: 1, y: -1)
    draw(ctx, CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: alpha
    )
}

// MARK: App icon, on Apple's 1024 grid (824 body with a 100 margin).

let orange = 0xFF7A45 as UInt32

func drawAppIcon(_ ctx: CGContext, _ size: CGFloat) {
    let s = size / 1024
    ctx.scaleBy(x: s, y: s)

    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    // Soft drop shadow under the body, like Apple's own icons.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 28, color: color(0x000000, 0.28))
    ctx.addPath(bodyPath)
    ctx.setFillColor(color(orange))
    ctx.fillPath()
    ctx.restoreGState()

    // A gentle top-to-bottom shade of the same orange.
    ctx.saveGState()
    ctx.addPath(bodyPath)
    ctx.clip()
    let gradient = CGGradient(
        colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
        colors: [color(0xFF9358), color(0xFF6A3A)] as CFArray, locations: [0, 1]
    )!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    ctx.restoreGState()

    // Three windows fanned out, back to front.
    let window = CGSize(width: 400, height: 300)
    let step: CGFloat = 96
    let origin = CGPoint(x: 512 - (window.width + 2 * step) / 2, y: 512 - (window.height + 2 * step) / 2)
    for (i, alpha) in [0.35, 0.62, 1.0].enumerated() {
        let rect = CGRect(
            origin: CGPoint(x: origin.x + CGFloat(i) * step, y: origin.y + CGFloat(i) * step), size: window
        )
        let path = CGPath(roundedRect: rect, cornerWidth: 40, cornerHeight: 40, transform: nil)
        ctx.saveGState()
        if i == 2 { ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 30, color: color(0x8A2E0A, 0.35)) }
        ctx.addPath(path)
        ctx.setFillColor(color(0xFFFFFF, alpha))
        ctx.fillPath()
        ctx.restoreGState()
        if i == 2 {
            // Title-bar dots on the front window.
            for d in 0..<3 {
                let center = CGPoint(x: rect.minX + 44 + CGFloat(d) * 40, y: rect.minY + 40)
                ctx.setFillColor(color(orange, d == 0 ? 1 : 0.55))
                ctx.fillEllipse(in: CGRect(x: center.x - 13, y: center.y - 13, width: 26, height: 26))
            }
        }
    }
}

let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
var images: [[String: String]] = []
for points in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let name = "icon_\(points)x\(points)@\(scale)x.png"
        try png(pixels: points * scale, draw: drawAppIcon).write(to: iconSet.appendingPathComponent(name))
        images.append(["idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)", "filename": name])
    }
}
try JSONSerialization.data(
    withJSONObject: ["images": images, "info": ["author": "xcode", "version": 1]],
    options: [.prettyPrinted, .sortedKeys]
).write(to: iconSet.appendingPathComponent("Contents.json"))

// MARK: Menu bar icon: one color (macOS tints it), 18×18 points.

func drawMenuBarIcon(_ ctx: CGContext, _ size: CGFloat) {
    let s = size / 18
    ctx.scaleBy(x: s, y: s)
    let window = CGSize(width: 10, height: 7.5)
    let line: CGFloat = 1.4
    for i in 0..<3 {
        let rect = CGRect(x: 1 + CGFloat(i) * 3, y: 1.75 + CGFloat(i) * 3, width: window.width, height: window.height)
        let path = CGPath(roundedRect: rect, cornerWidth: 1.8, cornerHeight: 1.8, transform: nil)
        // Knock out what's behind, so the windows read as stacked.
        ctx.saveGState()
        ctx.setBlendMode(.clear)
        ctx.addPath(CGPath(
            roundedRect: rect.insetBy(dx: -line * 0.75, dy: -line * 0.75),
            cornerWidth: 2.4, cornerHeight: 2.4, transform: nil
        ))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(path)
        ctx.setFillColor(.black)
        ctx.setStrokeColor(.black)
        if i == 2 {
            ctx.fillPath()
        } else {
            ctx.setLineWidth(line)
            ctx.addPath(path)
            ctx.strokePath()
        }
    }
}

let menuSet = assets.appendingPathComponent("MenuBarIcon.imageset")
try FileManager.default.createDirectory(at: menuSet, withIntermediateDirectories: true)
var menuImages: [[String: String]] = []
for scale in [1, 2] {
    let name = "menubar@\(scale)x.png"
    try png(pixels: 18 * scale, draw: drawMenuBarIcon).write(to: menuSet.appendingPathComponent(name))
    menuImages.append(["idiom": "mac", "scale": "\(scale)x", "filename": name])
}
try JSONSerialization.data(
    withJSONObject: [
        "images": menuImages, "info": ["author": "xcode", "version": 1],
        "properties": ["template-rendering-intent": "template"],
    ],
    options: [.prettyPrinted, .sortedKeys]
).write(to: menuSet.appendingPathComponent("Contents.json"))

print("Wrote AppIcon and MenuBarIcon.")
