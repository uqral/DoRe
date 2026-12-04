// DoRe — çevrimdışı görsel test: DoRe --demo <klasör>
// Kilit ekranı sahnesini (kulübe, köpek, top) sahte bir ekranda oynatıp karelerini PNG olarak kaydeder.

import AppKit
import QuartzCore

func runDemo(_ dir: String, renderer: RendererKind) {
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    Settings.renderer = .layers
    let snow = Snow(analytic: false)
    snow.desktop = CGRect(x: 0, y: 0, width: 1200, height: 420)
    snow.snowing = false
    snow.snowStop = -1e9
    snow.density = 0
    snow.autoDog = false
    snow.lockMode = true
    snow.floors = [Floor(minX: 0, maxX: 1200, y: 410)]
    snow.setUpKennel()
    let view = OverlayView(frame: NSRect(origin: .zero, size: snow.desktop.size), origin: .zero, snow: snow, scale: 1)
    var frameNo = 0

    func snapshot(_ name: String) {
        let W = snow.desktop.width, H = snow.desktop.height
        let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // kilit ekranı arka planı gibi koyu bir degrade
        let g = CGGradient(colorsSpace: rgb, colors: [CGColor(red: 0.10, green: 0.14, blue: 0.28, alpha: 1),
                                                      CGColor(red: 0.30, green: 0.36, blue: 0.52, alpha: 1)] as CFArray,
                           locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: H), options: [])
        frameNo += 10
        CATransaction.begin(); CATransaction.setDisableActions(true)
        view.update(frameNo: frameNo)
        CATransaction.commit()
        view.root.render(in: ctx)
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
    }

    let dt: CGFloat = 1.0 / 60
    func run(_ seconds: Double) {
        for _ in 0..<Int(seconds * 60) { snow.time += Double(dt); snow.step(dt) }
    }
    func runUntil(_ limit: Double, _ cond: () -> Bool) {
        var t = 0.0
        while t < limit && !cond() { run(1.0 / 30); t += 1.0 / 30 }
    }
    func act(_ a: DogAct) { if let d = snow.dog { snow.setAct(d, a) } }

    run(2.5); snapshot("01_kulubede_uyuyor")
    runUntil(10) { snow.dog?.act == .peek }
    run(0.6); snapshot("02_kapidan_bakiyor")
    runUntil(5) { snow.dog?.act != .peek }
    run(0.8); snapshot("03_disari_cikti")
    act(.lie); snow.dog?.actDur = 30
    run(2.5); snapshot("04_disarida_uyuyor")
    act(.play); snow.dog?.actDur = 30
    run(1.2); snapshot("05_topla_oynuyor")
    run(1.0); snapshot("06_topla_oynuyor_2")
    // kullanıcı topu atar
    snow.mouse = CGPoint(x: 250, y: 300)
    snow.throwBall(at: CGPoint(x: 400, y: 330), velocity: CGVector(dx: 520, dy: -650))
    run(0.5); snapshot("07_top_atildi")
    runUntil(8) { snow.dog?.hasBall == true }
    snapshot("08_topu_yakaladi")
    runUntil(8) { snow.dog.map { $0.act == .sit && $0.hasBall } ?? false }
    run(0.5); snapshot("09_topu_getirdi")
    // okşama
    runUntil(5) { snow.dog?.surface != nil && snow.dog?.hasBall == false }
    for _ in 0..<40 { snow.petDog(moved: 9); run(1.0 / 30) }
    snapshot("10_okşama")
    // kulübeye döner
    act(.home); snow.dog?.speed = 280
    runUntil(10) { snow.dog?.act == .enter }
    run(0.25); snapshot("11_kulubeye_giriyor")
    run(2.5); snapshot("12_yine_uyuyor")
    print("demo: \(dir)")
}
