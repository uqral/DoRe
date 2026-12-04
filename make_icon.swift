// Uygulama simgesini üretir: swift make_icon.swift <çıktı.iconset klasörü>
import AppKit

let out = CommandLine.arguments[1]
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let rect = NSRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
    let bg = NSBezierPath(roundedRect: rect, xRadius: s * 0.18, yRadius: s * 0.18)
    NSGradient(colors: [NSColor(red: 0.10, green: 0.22, blue: 0.48, alpha: 1),
                        NSColor(red: 0.36, green: 0.62, blue: 0.92, alpha: 1)])!.draw(in: bg, angle: 90)
    // altta kar yığını
    NSGraphicsContext.saveGraphicsState()
    bg.addClip()
    let pile = NSBezierPath()
    pile.move(to: NSPoint(x: rect.minX, y: rect.minY))
    pile.line(to: NSPoint(x: rect.minX, y: rect.minY + s * 0.16))
    pile.curve(to: NSPoint(x: rect.maxX, y: rect.minY + s * 0.2),
               controlPoint1: NSPoint(x: rect.minX + s * 0.25, y: rect.minY + s * 0.30),
               controlPoint2: NSPoint(x: rect.minX + s * 0.5, y: rect.minY + s * 0.08))
    pile.line(to: NSPoint(x: rect.maxX, y: rect.minY))
    pile.close()
    NSColor.white.setFill()
    pile.fill()
    NSGraphicsContext.restoreGraphicsState()
    // kar tanesi
    let cfg = NSImage.SymbolConfiguration(pointSize: s * 0.42, weight: .semibold)
    if let flake = NSImage(systemSymbolName: "snowflake", accessibilityDescription: nil)?.withSymbolConfiguration(cfg) {
        let tinted = NSImage(size: flake.size, flipped: false) { r in
            flake.draw(in: r)
            NSColor.white.set()
            r.fill(using: .sourceAtop)
            return true
        }
        let fs = tinted.size
        tinted.draw(in: NSRect(x: (s - fs.width) / 2, y: s * 0.56 - fs.height / 2, width: fs.width, height: fs.height))
    }
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: URL(fileURLWithPath: "\(out)/icon_\(name).png"))
}
