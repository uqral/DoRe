// DoRe — kilit ekranında kulübesinde yaşayan Cavalier King Charles köpeği (menü çubuğu uygulaması).
// Derleme: ./build.sh

import AppKit

let args = CommandLine.arguments
if let i = args.firstIndex(of: "--demo"), i + 1 < args.count {
    runDemo(args[i + 1], renderer: args.contains("layers") ? .layers : .metal)
    exit(0)
}

if let i = args.firstIndex(of: "--icon"), i + 1 < args.count {
    // uygulama simgesi: gece mavisi zeminde gülümseyen DoRe
    let dir = args[i + 1]
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                       ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
        let s = CGFloat(px)
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        let r = CGRect(x: s * 0.1, y: s * 0.1, width: s * 0.8, height: s * 0.8)
        let bg = CGPath(roundedRect: r, cornerWidth: s * 0.18, cornerHeight: s * 0.18, transform: nil)
        ctx.addPath(bg); ctx.clip()
        let g = CGGradient(colorsSpace: rgb, colors: [CGColor(red: 0.10, green: 0.16, blue: 0.36, alpha: 1),
                                                      CGColor(red: 0.33, green: 0.45, blue: 0.75, alpha: 1)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: r.minY), end: CGPoint(x: 0, y: r.maxY), options: [])
        ctx.setFillColor(snowWhite)
        ctx.fillEllipse(in: CGRect(x: r.minX - s * 0.1, y: r.minY - s * 0.12, width: r.width + s * 0.2, height: s * 0.26))
        if let photo = RealArt.shared?.icon {
            // gerçekçi DoRe: oturmuş, kameraya gülümsüyor
            let d = r.width * 0.9
            ctx.interpolationQuality = .high
            ctx.draw(photo, in: CGRect(x: r.midX - d * 0.5, y: r.minY + s * 0.005, width: d, height: d))
        } else {
            // köpeğin tuvalindeki x 22…80, y 4…64 bölgesi simgeye sığsın
            let k = r.width * 0.92 / 60
            ctx.translateBy(x: r.midX - 51 * k, y: r.minY + s * 0.04 - 4 * k)
            ctx.scaleBy(x: k, y: k)
            ctx.setLineJoin(.round); ctx.setLineCap(.round)
            DogArt.drawFront(ctx, blink: false, tongue: true, tilt: true, wag: 0)
        }
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/icon_\(name).png"))
    }
    exit(0)
}
if let i = args.firstIndex(of: "--dogsheet"), i + 1 < args.count {
    let rep = NSBitmapImageRep(cgImage: DogArt.contactSheet())
    try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[i + 1]))
    exit(0)
}

// DoRe zaten açıksa ikinci kopya açılmaz: açık olan menüsünü gösterir (SingleInstance.swift)
SingleInstance.ensure()

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
