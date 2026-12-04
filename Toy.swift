// DoRe — oyuncaklar: tenis topu, halat, frizbi, kauçuk kemik. Fareyle tutulup fırlatılır, köpek peşinden koşup
// getirir. Kimse atmazsa kendi kendine oynar: topu burnuyla iter, halatı ağzında sallayıp savurur, frizbiyi havaya
// atıp yakalar, kemiği yatıp kemirir. Ayrıca oyuncakları tutmak ve köpeğe dokunmak için görünmez küçük paneller.

import AppKit

enum ToyKind: Int, CaseIterable {
    case ball, rope, frisbee, bone

    /// Görsel ve ekrandaki boyutu (pt). Gerçekçi görseller yoksa çizimler.
    static let art: [ToyKind: (CGImage, CGSize)] = {
        var a: [ToyKind: (CGImage, CGSize)] = [:]
        a[.ball] = (RealArt.shared?.ball ?? Toy.drawnBall, CGSize(width: 17, height: 17))
        a[.rope] = RealArt.shared?.object("rope") ?? (Toy.drawnRope, CGSize(width: 56, height: 17))
        a[.frisbee] = RealArt.shared?.object("frisbee") ?? (Toy.drawnFrisbee, CGSize(width: 40, height: 15))
        a[.bone] = RealArt.shared?.object("bone") ?? (Toy.drawnBone, CGSize(width: 40, height: 16))
        return a
    }()

    var image: CGImage { ToyKind.art[self]!.0 }
    var size: CGSize { ToyKind.art[self]!.1 }
    /// zemine değen yarı yükseklik
    var half: CGFloat { self == .ball ? 7.5 : size.height / 2 - 1 }
    /// sekme oranı ve zemindeki sürtünme (topu yuvarlanır, halat hemen durur)
    var bounce: CGFloat { [0.55, 0.15, 0.3, 0.42][rawValue] }
    var friction: CGFloat { [0.9, 7, 4, 2.6][rawValue] }
    /// ağızla kapma mesafesi
    var reach: CGFloat { max(18, size.width * 0.42) }
}

final class Toy {
    let kind: ToyKind
    var x: CGFloat, y: CGFloat          // merkez (Quartz global)
    var vx: CGFloat = 0, vy: CGFloat = 0
    var angle: CGFloat = 0
    var spin: CGFloat = 0               // havada dönüş hızı (rad/s)
    var held = false                    // kullanıcının elinde
    var inMouth = false                 // köpeğin ağzında
    var surface: Surface?               // üstünde durduğu / yuvarlandığı yüzey
    var rel: CGFloat = 0
    var fresh = false                   // kullanıcı attı: köpek getirsin
    var tossed = false                  // köpek kendisi attı: peşinden koşup yakalasın
    var idle: CGFloat = 0
    var alpha: CGFloat = 1
    var fading = false
    var restX: CGFloat = 0              // kaybolursa yeniden belirdiği yer (kulübenin yanı)
    var home = 0                        // hangi ekranın kulübesinin oyuncağı
    var free: Bool { !held && !inMouth && !fading }
    var moving: Bool { held || (free && (surface == nil || abs(vx) > 4)) }
    init(_ kind: ToyKind, x: CGFloat, y: CGFloat) { self.kind = kind; self.x = x; self.y = y }

    // MARK: Çizimler (gerçekçi görseller yoksa)

    static func draw(_ size: CGSize, _ body: (CGContext) -> Void) -> CGImage {
        let px: CGFloat = 4
        let ctx = CGContext(data: nil, width: Int(size.width * px), height: Int(size.height * px), bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        ctx.setLineJoin(.round); ctx.setLineCap(.round)
        body(ctx)
        return ctx.makeImage()!
    }

    static let drawnBall: CGImage = draw(CGSize(width: 17, height: 17)) { ctx in
        let r: CGFloat = 7.5, c: CGFloat = 8.5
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
        ctx.setStrokeColor(CGColor(red: 1, green: 1, blue: 0.97, alpha: 0.95))
        ctx.setLineWidth(1.1)
        ctx.addArc(center: CGPoint(x: c - r * 1.25, y: c), radius: r * 0.95, startAngle: -0.9, endAngle: 0.9, clockwise: false)
        ctx.strokePath()
        ctx.addArc(center: CGPoint(x: c + r * 1.25, y: c), radius: r * 0.95, startAngle: .pi - 0.9, endAngle: .pi + 0.9, clockwise: false)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static let drawnRope: CGImage = draw(CGSize(width: 56, height: 17)) { ctx in
        let cols = [CGColor(red: 0.85, green: 0.20, blue: 0.20, alpha: 1), CGColor(red: 0.96, green: 0.92, blue: 0.82, alpha: 1),
                    CGColor(red: 0.15, green: 0.52, blue: 0.35, alpha: 1)]
        ctx.setLineWidth(5.5)
        for i in 0..<9 {
            ctx.setStrokeColor(cols[i % 3])
            let x = 9 + CGFloat(i) * 4.3
            ctx.move(to: CGPoint(x: x, y: 6)); ctx.addLine(to: CGPoint(x: x + 4.3, y: 11)); ctx.strokePath()
        }
        for x in [CGFloat(9), 47] {
            ctx.setFillColor(cols[1]); ctx.fillEllipse(in: CGRect(x: x - 6, y: 2.5, width: 12, height: 12))
            ctx.setStrokeColor(CGColor(red: 0.5, green: 0.4, blue: 0.3, alpha: 0.8)); ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: CGRect(x: x - 6, y: 2.5, width: 12, height: 12))
        }
        ctx.setStrokeColor(cols[1]); ctx.setLineWidth(1.2)
        for k in 0..<4 {
            let dy = CGFloat(k) * 2.2 + 5
            ctx.move(to: CGPoint(x: 3, y: 8.5)); ctx.addLine(to: CGPoint(x: 0.5, y: dy)); ctx.strokePath()
            ctx.move(to: CGPoint(x: 53, y: 8.5)); ctx.addLine(to: CGPoint(x: 55.5, y: dy)); ctx.strokePath()
        }
    }

    static let drawnFrisbee: CGImage = draw(CGSize(width: 40, height: 15)) { ctx in
        ctx.setFillColor(CGColor(red: 0.78, green: 0.30, blue: 0.02, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 1, y: 1.5, width: 38, height: 11))
        ctx.setFillColor(CGColor(red: 1.0, green: 0.52, blue: 0.10, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 1, y: 3.5, width: 38, height: 10.5))
        ctx.setStrokeColor(CGColor(red: 1, green: 0.75, blue: 0.45, alpha: 0.9)); ctx.setLineWidth(1)
        ctx.strokeEllipse(in: CGRect(x: 7, y: 6, width: 26, height: 6))
    }

    static let drawnBone: CGImage = draw(CGSize(width: 40, height: 16)) { ctx in
        let red = CGColor(red: 0.86, green: 0.16, blue: 0.18, alpha: 1)
        ctx.setFillColor(red)
        ctx.fill(CGRect(x: 7, y: 5, width: 26, height: 6))
        for (x, y) in [(5, 4.5), (5, 11.5), (35, 4.5), (35, 11.5)] as [(CGFloat, CGFloat)] {
            ctx.fillEllipse(in: CGRect(x: x - 4.5, y: y - 4.5, width: 9, height: 9))
        }
        ctx.setFillColor(CGColor(red: 1, green: 0.55, blue: 0.55, alpha: 0.6))
        ctx.fill(CGRect(x: 9, y: 9, width: 22, height: 1.3))
    }
}

extension Snow {
    func toy(_ k: ToyKind) -> Toy? { toys.first { $0.kind == k } }

    /// Kullanıcının attığı, köpeğin henüz getirmediği oyuncak.
    var freshToy: Toy? { toys.first { $0.fresh && $0.free } }

    /// Oyuncağı verilen yerden verilen hızla bırakır.
    func throwToy(_ t: Toy, at p: CGPoint, velocity v: CGVector) {
        if let d = dog, d.toy === t { d.toy = nil }
        t.x = p.x; t.y = p.y
        t.vx = v.dx; t.vy = v.dy
        t.spin = t.kind == .ball ? 0 : clamp(v.dx / (t.kind.size.width * 0.35), -16, 16)
        t.held = false; t.inMouth = false; t.surface = nil
        t.fresh = hypot(v.dx, v.dy) > 60 || t.y < (floors.first?.y ?? t.y) - 40      // bırakılıp düşmesi de sayılır
        t.tossed = false; t.fading = false; t.alpha = 1; t.idle = 0
        if !toys.contains(where: { $0 === t }) { toys.append(t) }
    }

    /// Köpek oyuncağı ağzından fırlatır (halatı savurur, frizbiyi atar).
    func toss(_ d: Dog, _ t: Toy, vx: CGFloat, vy: CGFloat) {
        d.toy = nil
        t.inMouth = false
        t.surface = nil
        t.vx = vx; t.vy = vy
        t.spin = t.kind == .frisbee ? 0 : clamp(vx / 18, -14, 14)
        t.tossed = true
        t.fresh = false
    }

    func stepToys(_ dt: CGFloat) {
        var i = 0
        while i < toys.count {
            let t = toys[i]
            stepToy(t, dt)
            if t.fading && t.alpha <= 0 { toys.remove(at: i) } else { i += 1 }
        }
    }

    func stepToy(_ t: Toy, _ dt: CGFloat) {
        if t.fading {
            t.alpha -= dt * 2
            return
        }
        if t.held { t.idle = 0; return }
        let k = t.kind
        if t.inMouth {
            guard let d = dog, d.toy === t else { t.inMouth = false; return }
            let m = mouthPoint(d)
            t.x = m.x; t.y = m.y; t.vx = 0; t.vy = 0
            // ağızda yatay durur, başla birlikte eğilir; sallarken savrulur
            t.angle = d.faceCam ? 0 : d.pitch * d.dir
            t.idle = 0
            return
        }
        let half = k.half
        if let s = t.surface {
            guard let g = ground(s) else { t.surface = nil; return }
            t.vx *= max(0, 1 - k.friction * dt)
            if abs(t.vx) < 3 { t.vx = 0 }
            t.rel += t.vx * dt
            if t.rel < 0 || t.rel > g.w {
                t.surface = nil                     // kenardan düşer
                t.x = g.x0 + t.rel
                t.vy = 0
            } else {
                t.x = g.x0 + t.rel
                t.y = groundY(g, t.rel, sink: 0.6) - half
                if k == .ball {
                    t.angle += t.vx / half * dt
                } else {
                    // yere yatık düşer: en yakın yatay duruşa döner
                    var a = t.angle.truncatingRemainder(dividingBy: .pi)
                    if a > .pi / 2 { a -= .pi } else if a < -.pi / 2 { a += .pi }
                    t.angle = a * max(0, 1 - dt * 12)
                }
            }
        } else {
            let prevY = t.y
            var g = gravity
            if k == .frisbee {
                // frizbi süzülür: hızlıyken taşıma kuvveti yerçekimini azaltır
                g *= 1 - 0.74 * min(1, abs(t.vx) / 650)
                t.vx *= 1 - 0.45 * dt
                let tilt = clamp(atan2(t.vy, abs(t.vx) + 1) * 0.35, -0.35, 0.35) * sgn(t.vx == 0 ? 1 : t.vx)
                t.angle += (tilt - t.angle) * min(1, dt * 6)
            } else {
                t.vx *= 1 - 0.12 * dt
                t.angle += (k == .ball ? t.vx / half * 0.6 : t.spin) * dt
            }
            t.vy += g * dt
            t.x += t.vx * dt
            t.y += t.vy * dt
            // ekranın yan kenarlarından seker
            let hw = max(half, k.size.width / 2 * 0.8)
            if t.x < desktop.minX + hw { t.x = desktop.minX + hw; t.vx = abs(t.vx) * 0.6 }
            if t.x > desktop.maxX - hw { t.x = desktop.maxX - hw; t.vx = -abs(t.vx) * 0.6 }
            if t.y < desktop.minY + half && t.vy < 0 { t.y = desktop.minY + half; t.vy = abs(t.vy) * 0.5 }
            if t.vy > 0, let (s, sy) = surfaceHit(x: t.x, prevY: prevY + half, y: t.y + half, sink: 0.6), let gr = ground(s) {
                t.y = sy - half
                if t.vy > 200 && k.bounce > 0.2 {
                    t.vy = -t.vy * k.bounce
                    t.vx *= 0.85
                    t.spin *= 0.5
                } else {
                    t.surface = s
                    t.rel = t.x - gr.x0
                    t.vy = 0
                    t.spin = 0
                    if k != .ball { t.vx *= 0.5 }
                }
            }
            if t.y > desktop.maxY + 60 { t.fading = true; t.fresh = false }
        }
        if dog == nil && !t.moving { t.idle += dt } else { t.idle = 0 }
        if t.idle > 90 { t.fading = true }
    }

    /// Oyuncaklar kulübenin yanında hazır bekler: top ve kemik mama kabının solunda, halat kulübenin sağında,
    /// frizbi biraz daha uzakta.
    func restSpot(_ k: ToyKind, floor fi: Int) -> CGFloat? {
        guard let ken = kennel(onFloor: fi), ken.floor < floors.count else { return nil }
        let f = floors[ken.floor]
        let bowl = bowls.first { $0.floor == fi }
        let left = (bowl?.x ?? ken.x - Kennel.size.width / 2) - Bowl.size.width / 2
        var x: CGFloat
        switch k {
        case .ball: x = left - 34
        case .bone: x = left - 92
        case .frisbee: x = left - 160
        case .rope:
            x = ken.x + Kennel.size.width / 2 + 48
            if x > f.maxX - 40 { x = left - 225 }
        }
        return clamp(x, f.minX + 40, f.maxX - 40)
    }

    @discardableResult
    func spawnToy(_ k: ToyKind, floor fi: Int) -> Toy? {
        guard fi < floors.count, let x = restSpot(k, floor: fi) else { return nil }
        let f = floors[fi]
        let t = Toy(k, x: x, y: f.y - k.half)
        t.surface = .floor(fi)
        t.rel = x - f.minX
        t.restX = x
        t.home = fi
        t.alpha = 0                         // yavaşça belirir
        toys.append(t)
        return t
    }

    /// Ekrandan düşüp kaybolan oyuncak birkaç saniye sonra yerinde yeniden belirir.
    func keepToys(_ dt: CGFloat) {
        guard hasKennel else { return }
        for t in toys where !t.fading && t.alpha < 1 { t.alpha = min(1, t.alpha + dt * 1.5) }
        // her ekranın kulübesinin yanında her oyuncaktan bir tane
        for ken in kennels {
            for k in ToyKind.allCases where !toys.contains(where: { $0.kind == k && $0.home == ken.floor }) {
                let key = ken.floor * 8 + k.rawValue
                if let at = toyRespawn[key] {
                    if time >= at { spawnToy(k, floor: ken.floor); toyRespawn[key] = nil }
                } else {
                    toyRespawn[key] = time + 6
                }
            }
        }
    }

    /// Bu yüzeyde (ya da yakınında) duran, oynanabilecek oyuncaklar.
    func playableToys(for d: Dog) -> [Toy] {
        toys.filter { t in
            guard t.free, !t.fresh, t.alpha > 0.9 else { return false }
            if let s = t.surface { return s == d.surface && abs(t.x - d.x) < 900 }
            return false
        }
    }

    /// Önizlemede oyuncak masaüstü katmanında mı (pencerelerin arkasında) yoksa köpekle birlikte üstte mi çizilir.
    func toyLow(_ t: Toy) -> Bool {
        guard t.free, case .floor? = t.surface else { return false }
        return true
    }
}

// MARK: - Oyuncakları tutmak için görünmez küçük pencere

/// Sahne katmanı tıklamaları geçirir; imlecin yakınındaki oyuncağın üstünde duran bu küçük panel fareyi yakalar.
final class ToyPanel: NSPanel {
    let view: ToyView
    init(snow: Snow) {
        view = ToyView(snow: snow)
        super.init(contentRect: NSRect(x: 0, y: 0, width: 34, height: 34),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
        ignoresMouseEvents = false
        isReleasedWhenClosed = false
        becomesKeyOnlyIfNeeded = true
        contentView = view
    }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    /// Panelin boyutu: oyuncağın biraz genişi.
    static func size(_ k: ToyKind) -> NSSize {
        NSSize(width: max(34, (k.size.width + 10).rounded()), height: max(30, (k.size.height + 14).rounded()))
    }

    func target(_ t: Toy?) {
        guard view.toy !== t else { return }
        view.toy = t
        guard let t else { return }
        let s = ToyPanel.size(t.kind)
        if frame.size != s {
            setContentSize(s)
            view.frame = NSRect(origin: .zero, size: s)
            view.hit.frame = view.bounds.insetBy(dx: 3, dy: 3)
            view.hit.cornerRadius = min(view.hit.frame.height, view.hit.frame.width) / 2
        }
    }
}

final class ToyView: NSView {
    unowned let snow: Snow
    weak var toy: Toy?
    let hit = CALayer()
    var samples: [Sample] = []
    var mainH: CGFloat { NSScreen.screens.first?.frame.height ?? 0 }
    init(snow: Snow) {
        self.snow = snow
        super.init(frame: NSRect(x: 0, y: 0, width: 34, height: 34))
        wantsLayer = true
        // tamamen saydam pencereler tıklamayı geçirir: neredeyse görünmez bir alan çiz
        hit.frame = bounds.insetBy(dx: 4, dy: 4)
        hit.cornerRadius = hit.frame.width / 2
        hit.backgroundColor = CGColor(gray: 0, alpha: 0.01)
        layer?.addSublayer(hit)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                                       owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseEntered(with event: NSEvent) { NSCursor.openHand.set() }
    override func mouseExited(with event: NSEvent) { if toy?.held != true { NSCursor.arrow.set() } }

    func quartzMouse() -> CGPoint {
        let p = NSEvent.mouseLocation
        return CGPoint(x: p.x, y: mainH - p.y)
    }
    override func mouseDown(with event: NSEvent) {
        guard let t = toy, t.free || t.inMouth else { return }
        // köpeğin ağzından da alınabilir
        if t.inMouth, let d = snow.dog, d.toy === t { d.toy = nil; t.inMouth = false }
        t.held = true
        t.surface = nil
        t.fresh = false
        samples = []
        NSCursor.closedHand.set()
        track()
    }
    override func mouseDragged(with event: NSEvent) { track() }
    func track() {
        guard let t = toy, t.held else { return }
        let p = quartzMouse()
        let now = CACurrentMediaTime()
        let lastX = t.x
        t.x = p.x; t.y = p.y
        if t.kind == .ball { t.angle += (p.x - lastX) / t.kind.half } else { t.angle = clamp((p.x - lastX) * 0.03, -0.5, 0.5) }
        samples.append(Sample(t: now, x: p.x, y: p.y))
        if samples.count > 30 { samples.removeFirst(samples.count - 30) }
    }
    override func mouseUp(with event: NSEvent) {
        guard let t = toy, t.held else { return }
        track()
        let now = CACurrentMediaTime()
        var v = snow.fit(samples, from: now - 0.09, to: now) ?? .zero
        if samples.last.map({ now - $0.t > 0.12 }) ?? true { v = .zero }      // durup bıraktı
        let m = hypot(v.dx, v.dy)
        if m > 3200 { v = CGVector(dx: v.dx / m * 3200, dy: v.dy / m * 3200) }
        NSCursor.openHand.set()
        snow.throwToy(t, at: CGPoint(x: t.x, y: t.y), velocity: v)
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
