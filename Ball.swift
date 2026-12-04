// DoRe — fareyle tutulup fırlatılan tenis topu; köpek peşinden koşup getirir.

import AppKit

final class Ball {
    var x: CGFloat, y: CGFloat          // merkez (Quartz global)
    var vx: CGFloat = 0, vy: CGFloat = 0
    static let r: CGFloat = 7.5
    var angle: CGFloat = 0
    var held = false                    // kullanıcının elinde
    var inMouth = false                 // köpeğin ağzında
    var surface: Surface?               // üstünde durduğu / yuvarlandığı yüzey
    var rel: CGFloat = 0
    var fresh = true                    // kullanıcı attı: köpek getirsin
    var idle: CGFloat = 0
    var alpha: CGFloat = 1
    var fading = false
    var free: Bool { !held && !inMouth && !fading }
    var moving: Bool { held || (free && (surface == nil || abs(vx) > 4)) }
    init(x: CGFloat, y: CGFloat) { self.x = x; self.y = y }

    static let image: CGImage = RealArt.shared?.ball ?? drawnImage

    static let drawnImage: CGImage = {
        let px: CGFloat = 4
        let d = (r + 1) * 2
        let n = Int(d * px)
        let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        let c = d / 2
        let disc = CGRect(x: c - r, y: c - r, width: r * 2, height: r * 2)
        ctx.setFillColor(CGColor(red: 0.20, green: 0.24, blue: 0.08, alpha: 0.9))
        ctx.fillEllipse(in: disc.insetBy(dx: -0.8, dy: -0.8))
        ctx.saveGState()
        ctx.addEllipse(in: disc); ctx.clip()
        let grad = CGGradient(colorsSpace: rgb, colors: [CGColor(red: 0.93, green: 0.98, blue: 0.45, alpha: 1),
                                                         CGColor(red: 0.70, green: 0.84, blue: 0.10, alpha: 1)] as CFArray,
                              locations: [0, 1])!
        ctx.drawRadialGradient(grad, startCenter: CGPoint(x: c - 2.5, y: c + 2.5), startRadius: 0,
                               endCenter: CGPoint(x: c, y: c), endRadius: r, options: [.drawsAfterEndLocation])
        // keçe dikiş çizgileri
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 0.97, alpha: 0.95))
        ctx.setLineWidth(1.1)
        ctx.addArc(center: CGPoint(x: c - r * 1.25, y: c), radius: r * 0.95, startAngle: -0.9, endAngle: 0.9, clockwise: false)
        ctx.strokePath()
        ctx.addArc(center: CGPoint(x: c + r * 1.25, y: c), radius: r * 0.95, startAngle: .pi - 0.9, endAngle: .pi + 0.9, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
        return ctx.makeImage()!
    }()
}

extension Snow {
    /// Topu verilen yerden verilen hızla bırakır; köpek yoksa topun peşinden biri gelir.
    func throwBall(at p: CGPoint, velocity v: CGVector) {
        if let d = dog, d.hasBall { d.hasBall = false }
        let b = ball ?? Ball(x: p.x, y: p.y)
        b.x = p.x; b.y = p.y
        b.vx = v.dx; b.vy = v.dy
        b.held = false; b.inMouth = false; b.surface = nil
        b.fresh = true; b.fading = false; b.alpha = 1; b.idle = 0
        ball = b
        if dog == nil && kennel == nil {
            startDog(force: true)
            nextDog = time + 60
        }
    }

    func stepBall(_ dt: CGFloat) {
        guard let b = ball else { return }
        if b.fading {
            b.alpha -= dt * 2
            if b.alpha <= 0 { ball = nil }
            return
        }
        if b.held { b.idle = 0; return }
        if b.inMouth {
            guard let d = dog, d.hasBall else { b.inMouth = false; return }
            let m = mouthPoint(d)
            b.x = m.x; b.y = m.y; b.vx = 0; b.vy = 0
            b.idle = 0
            return
        }
        let r = Ball.r
        if let s = b.surface {
            guard let g = ground(s) else { b.surface = nil; return }
            // karda çabuk durur, çıplak zeminde daha uzun yuvarlanır
            let friction: CGFloat = g.cap != nil ? 2.6 : 0.9
            b.vx *= max(0, 1 - friction * dt)
            if abs(b.vx) < 3 { b.vx = 0 }
            b.rel += b.vx * dt
            if b.rel < 0 || b.rel > g.w {
                b.surface = nil                     // kenardan düşer
                b.x = g.x0 + b.rel
                b.vy = 0
            } else {
                b.x = g.x0 + b.rel
                b.y = groundY(g, b.rel, sink: 0.6) - r
                b.angle += b.vx / r * dt
            }
        } else {
            let prevY = b.y
            b.vy += gravity * dt
            b.vx *= 1 - 0.12 * dt
            b.x += b.vx * dt
            b.y += b.vy * dt
            b.angle += b.vx / r * dt * 0.6
            // ekranın yan kenarlarından seker
            if b.x < desktop.minX + r { b.x = desktop.minX + r; b.vx = abs(b.vx) * 0.6 }
            if b.x > desktop.maxX - r { b.x = desktop.maxX - r; b.vx = -abs(b.vx) * 0.6 }
            if b.y < desktop.minY + r && b.vy < 0 { b.y = desktop.minY + r; b.vy = abs(b.vy) * 0.5 }
            if b.vy > 0, let (s, sy) = surfaceHit(x: b.x, prevY: prevY + r, y: b.y + r, sink: 0.6), let g = ground(s) {
                b.y = sy - r
                let soft = g.cap != nil
                if b.vy > 200 {
                    // seker; karda daha az
                    if soft, let cap = g.cap, let w = g.win {
                        burstSnow(cap, w, at: b.x - g.x0, strength: Float(clamp(b.vy / 6000, 0.05, 0.25)), span: 5)
                    }
                    b.vy = -b.vy * (soft ? 0.36 : 0.55)
                    b.vx *= soft ? 0.7 : 0.85
                } else {
                    b.surface = s
                    b.rel = b.x - g.x0
                    b.vy = 0
                }
            }
            if b.y > desktop.maxY + 60 { b.fading = true }
        }
        if dog == nil && !b.moving { b.idle += dt } else { b.idle = 0 }
        if b.idle > 90 { b.fading = true }
    }
}

// MARK: - Topu tutmak için görünmez küçük pencere

/// Kar katmanı tıklamaları geçirir; topun hemen altında duran bu küçük panel fareyi yakalar.
final class BallPanel: NSPanel {
    let view: BallView
    init(snow: Snow) {
        view = BallView(snow: snow)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 34, height: 34),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        contentView = view
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class BallView: NSView {
    unowned let snow: Snow
    var samples: [Sample] = []
    var mainH: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    init(snow: Snow) {
        self.snow = snow
        super.init(frame: NSRect(x: 0, y: 0, width: 34, height: 34))
        wantsLayer = true
        // tamamen saydam pencereler tıklamayı geçirir: neredeyse görünmez bir daire çiz
        let dot = CALayer()
        dot.frame = bounds.insetBy(dx: 4, dy: 4)
        dot.cornerRadius = dot.frame.width / 2
        dot.backgroundColor = CGColor(gray: 0, alpha: 0.01)
        layer?.addSublayer(dot)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { NSCursor.openHand.set() }
    override func mouseExited(with event: NSEvent) { if snow.ball?.held != true { NSCursor.arrow.set() } }

    func quartzMouse() -> CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: mainH - p.y)
    }
    override func mouseDown(with event: NSEvent) {
        guard let b = snow.ball, b.free else { return }
        b.held = true
        b.surface = nil
        samples = []
        NSCursor.closedHand.set()
        track()
    }
    override func mouseDragged(with event: NSEvent) { track() }
    func track() {
        guard let b = snow.ball, b.held else { return }
        let p = quartzMouse()
        let now = CACurrentMediaTime()
        let last = (b.x, b.y)
        b.x = p.x; b.y = p.y
        b.angle += (p.x - last.0) / Ball.r
        samples.append(Sample(t: now, x: p.x, y: p.y))
        if samples.count > 30 { samples.removeFirst(samples.count - 30) }
    }
    override func mouseUp(with event: NSEvent) {
        guard let b = snow.ball, b.held else { return }
        track()
        let now = CACurrentMediaTime()
        var v = snow.fit(samples, from: now - 0.09, to: now) ?? .zero
        if samples.last.map({ now - $0.t > 0.12 }) ?? true { v = .zero }      // durup bıraktı
        let m = hypot(v.dx, v.dy)
        if m > 3200 { v = CGVector(dx: v.dx / m * 3200, dy: v.dy / m * 3200) }
        NSCursor.openHand.set()
        snow.throwBall(at: CGPoint(x: b.x, y: b.y), velocity: v)
    }
}

// MARK: - Köpeğe dokunmak için görünmez küçük pencere

/// Köpeğin gövdesini kaplar: imleç üstünde gezinince köpek sevilir, tıklayınca sevinçle zıplar.
final class DogPanel: NSPanel {
    static let size = NSSize(width: (66 * DogArt.scale).rounded(), height: (54 * DogArt.scale).rounded())
    init(snow: Snow) {
        super.init(contentRect: NSRect(origin: .zero, size: DogPanel.size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        ignoresMouseEvents = false
        acceptsMouseMovedEvents = true
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        contentView = DogTouchView(snow: snow)
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class DogTouchView: NSView {
    unowned let snow: Snow
    var last: NSPoint?
    init(snow: Snow) {
        self.snow = snow
        super.init(frame: NSRect(origin: .zero, size: DogPanel.size))
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: 0, alpha: 0.01)     // tamamen saydam olursa tıklama geçer
        layer?.cornerRadius = 20
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways,
                                                              .inVisibleRect, .cursorUpdate],
                                       owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseEntered(with event: NSEvent) {
        NSCursor.pointingHand.set()
        last = NSEvent.mouseLocation
        snow.petDog(moved: 0)
    }
    override func mouseMoved(with event: NSEvent) {
        let p = NSEvent.mouseLocation
        let moved = last.map { hypot(p.x - $0.x, p.y - $0.y) } ?? 0
        last = p
        snow.petDog(moved: moved)
    }
    override func mouseExited(with event: NSEvent) { last = nil; NSCursor.arrow.set() }
    override func mouseDown(with event: NSEvent) { snow.pokeDog() }
}
