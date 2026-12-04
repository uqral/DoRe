// DoRe — Cavalier King Charles çizimleri (fotoğrafındaki gibi: zencefil rengi kıvırcık kulaklar, beyaz geniş alın
// çizgisi, beyaz göğüs, kocaman dil, yeşil-kırmızı göğüs tasması). Tüm pozlar açılışta bir kez çizilir.

import AppKit

final class DogArt {
    static let shared = DogArt()
    static let canvas = CGSize(width: 100, height: 70)
    /// Ekrandaki büyüklük: tuvalin bir birimi kaç pt. Gerçekçi atlas kendi ölçeğiyle gelir (o çözünürlükte çizilmiştir).
    static let scale: CGFloat = RealArt.shared.map { CGFloat($0.info.scale ?? 1) } ?? 1.0
    static let feetFromBottom: CGFloat = 7
    static var size: CGSize { CGSize(width: canvas.width * scale, height: canvas.height * scale) }
    static var feetFromTop: CGFloat { (canvas.height - feetFromBottom) * scale }

    let frames: [CGImage]
    let atlas: CGImage              // tüm kareler yan yana: katmana bir kez verilir, kare değişince yalnızca contentsRect değişir
    let rects: [CGRect]
    let mouth: [CGPoint]          // her karede ağzın yeri (tuval koordinatı, y yukarı)
    let run: [Int], walk: [Int], bow: [Int], dig: [Int], lie: [Int]
    let eat: [Int]                  // mama kabından yer (başı aşağıda)
    let chew: [Int]                 // yatıp kemiği kemirir
    let chewHasBone: Bool           // kemirme karelerinde kemik resmin içinde: kemik katmanı gizlenir
    let jump: Int
    let frontMap: [Int]             // (göz kapalı, dil, baş eğik, kuyruk) birleşimlerinin 16'sı → kare
    let realistic: Bool

    /// Kameraya bakan oturuş karesi.
    func front(blink: Bool, tongue: Bool, tilt: Bool, wag: Int) -> Int {
        frontMap[(blink ? 8 : 0) + (tongue ? 4 : 0) + (tilt ? 2 : 0) + (wag & 1)]
    }

    private init() {
        if let r = RealArt.shared {
            // gerçekçi kareler: atlas hazır gelir, her kare atlasın bir dilimi
            let n = r.info.count, fw = r.atlas.width / n, fh = r.atlas.height
            frames = (0..<n).map { r.atlas.cropping(to: CGRect(x: $0 * fw, y: 0, width: fw, height: fh))! }
            atlas = r.atlas
            rects = (0..<n).map { CGRect(x: CGFloat($0) / CGFloat(n), y: 0, width: 1 / CGFloat(n), height: 1) }
            mouth = r.info.mouth.map { CGPoint(x: $0[0], y: $0[1]) }
            run = r.group("run"); walk = r.group("walk"); bow = r.group("bow"); dig = r.group("dig"); lie = r.group("lie")
            jump = r.group("jump").first ?? run[0]
            let e = r.group("eat"), c = r.group("chew")
            eat = e.isEmpty ? dig : e
            chew = c.isEmpty ? lie : c
            chewHasBone = !c.isEmpty
            // ön kareler: 0 gülümsüyor (dil dışarıda), 1 gözleri kapalı keyifli, 2 ağzı kapalı, 3 başı eğik
            let fr = r.group("front")
            frontMap = (0..<16).map { i in
                if i & 8 != 0 { return fr[1] }
                if i & 2 != 0 { return fr[3] }
                return i & 4 != 0 ? fr[0] : fr[2]
            }
            realistic = true
            return
        }
        realistic = false
        var f: [CGImage] = [], m: [CGPoint] = []
        func add(_ r: (CGImage, CGPoint)) -> Int { f.append(r.0); m.append(r.1); return f.count - 1 }
        run = (0..<12).map { add(DogArt.side(DogArt.pose(.run(CGFloat($0) / 12)))) }
        walk = (0..<8).map { add(DogArt.side(DogArt.pose(.walk(CGFloat($0) / 8)))) }
        jump = add(DogArt.side(DogArt.pose(.jump)))
        bow = (0..<2).map { add(DogArt.side(DogArt.pose(.bow($0)))) }
        dig = (0..<2).map { add(DogArt.side(DogArt.pose(.dig($0)))) }
        lie = (0..<2).map { add(DogArt.side(DogArt.pose(.lie($0)))) }
        eat = dig
        chew = lie
        chewHasBone = false
        var base = -1
        for i in 0..<16 {
            let k = add(DogArt.front(blink: i & 8 != 0, tongue: i & 4 != 0, tilt: i & 2 != 0, wag: i & 1))
            if base < 0 { base = k }
        }
        frontMap = (0..<16).map { base + $0 }
        frames = f
        mouth = m
        let fw = f[0].width, fh = f[0].height
        let actx = CGContext(data: nil, width: fw * f.count, height: fh, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        for (i, img) in f.enumerated() { actx.draw(img, in: CGRect(x: i * fw, y: 0, width: fw, height: fh)) }
        atlas = actx.makeImage()!
        let n = CGFloat(f.count)
        rects = (0..<f.count).map { CGRect(x: CGFloat($0) / n, y: 0, width: 1 / n, height: 1) }
    }

    // MARK: Ortak

    static let white = CGColor(red: 0.985, green: 0.975, blue: 0.955, alpha: 1)
    static let shadeW = CGColor(red: 0.83, green: 0.81, blue: 0.79, alpha: 1)
    static let chestnut = CGColor(red: 0.86, green: 0.54, blue: 0.27, alpha: 1)      // zencefil
    static let earC = CGColor(red: 0.79, green: 0.47, blue: 0.22, alpha: 1)
    static let curl = CGColor(red: 0.60, green: 0.32, blue: 0.13, alpha: 0.75)
    static let harness = CGColor(red: 0.11, green: 0.50, blue: 0.42, alpha: 1)
    static let harnessRed = CGColor(red: 0.86, green: 0.18, blue: 0.21, alpha: 1)
    static let tongueC = CGColor(red: 0.94, green: 0.33, blue: 0.40, alpha: 1)
    static let line = CGColor(red: 0.20, green: 0.11, blue: 0.06, alpha: 0.9)
    static let ink = CGColor(red: 0.07, green: 0.05, blue: 0.05, alpha: 1)
    static let pink = CGColor(red: 0.93, green: 0.45, blue: 0.50, alpha: 1)

    static func image(_ draw: (CGContext) -> Void) -> CGImage {
        let px = 2 * scale
        let w = Int((canvas.width * px).rounded(.up)), h = Int((canvas.height * px).rounded(.up))
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        draw(ctx)
        return ctx.makeImage()!
    }

    static func ellipse(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, angle: CGFloat = 0) -> CGPath {
        var t = CGAffineTransform(translationX: cx, y: cy).rotated(by: angle)
        return CGPath(ellipseIn: CGRect(x: -rx, y: -ry, width: rx * 2, height: ry * 2), transform: &t)
    }

    /// Önce tüm şekillerin dış çizgisi, sonra dolguları: yalnızca dış hat görünür.
    static func group(_ ctx: CGContext, _ shapes: [(CGPath, CGColor)], width: CGFloat = 2.2) {
        for (p, _) in shapes { ctx.addPath(p) }
        ctx.setLineWidth(width); ctx.setStrokeColor(line); ctx.strokePath()
        for (p, c) in shapes { ctx.addPath(p); ctx.setFillColor(c); ctx.fillPath() }
    }

    // MARK: Yandan görünüş (sağa bakar, y yukarı, ayaklar y≈7)

    enum SideKind { case run(CGFloat), walk(CGFloat), jump, bow(Int), dig(Int), lie(Int) }
    struct Leg { var a: CGPoint; var front: Bool; var far: Bool; var th: CGFloat; var bend: CGFloat }
    struct Pose {
        var shoulder: CGPoint, hip: CGPoint, head: CGPoint
        var legs: [Leg]
        var wag: CGFloat, tailUp: CGFloat, ear: CGFloat
        var tongue: Bool
        var eyesClosed = false
    }

    static func pose(_ k: SideKind) -> Pose {
        let tau = CGFloat.pi * 2
        func legs(_ sh: CGPoint, _ hp: CGPoint, _ g: (Bool, CGFloat) -> (CGFloat, CGFloat),
                  offs: (CGFloat, CGFloat, CGFloat, CGFloat)) -> [Leg] {
            // sıra: uzak ön, uzak arka, yakın ön, yakın arka
            let a = g(true, offs.0), b = g(false, offs.1), c = g(true, offs.2), d = g(false, offs.3)
            return [Leg(a: CGPoint(x: sh.x - 2, y: sh.y), front: true, far: true, th: a.0, bend: a.1),
                    Leg(a: CGPoint(x: hp.x - 2, y: hp.y), front: false, far: true, th: b.0, bend: b.1),
                    Leg(a: sh, front: true, far: false, th: c.0, bend: c.1),
                    Leg(a: hp, front: false, far: false, th: d.0, bend: d.1)]
        }
        switch k {
        case .run(let φ):
            let bob = 1.8 * sin(2 * tau * φ), st = 3 * sin(tau * φ)
            let sh = CGPoint(x: 60 + st * 0.5, y: 25 + bob), hp = CGPoint(x: 35 - st * 0.5, y: 26 + bob)
            let ls = legs(sh, hp, { front, off in
                let ph = tau * (φ + off)
                return (front ? 0.15 + 0.78 * sin(ph) : -0.05 + 0.72 * sin(ph), 1.25 * max(0, cos(ph)))
            }, offs: (0.12, 0.62, 0, 0.5))
            return Pose(shoulder: sh, hip: hp, head: CGPoint(x: 72 + st * 0.5, y: 45 + bob * 1.2), legs: ls,
                        wag: 3 * sin(2 * tau * φ), tailUp: 0, ear: -0.35 + 0.28 * sin(tau * φ - 0.9), tongue: true)
        case .walk(let φ):
            let bob = 0.7 * sin(2 * tau * φ)
            let sh = CGPoint(x: 60, y: 25.5 + bob), hp = CGPoint(x: 35, y: 26 + bob)
            let ls = legs(sh, hp, { front, off in
                let ph = tau * (φ + off)
                return (front ? 0.08 + 0.42 * sin(ph) : -0.02 + 0.40 * sin(ph), 0.7 * max(0, cos(ph)))
            }, offs: (0.5, 0.25, 0, 0.75))
            return Pose(shoulder: sh, hip: hp, head: CGPoint(x: 72, y: 44.5 + bob), legs: ls,
                        wag: 3.5 * sin(tau * φ * 2 + 0.8), tailUp: 2, ear: -0.12 + 0.1 * sin(tau * φ), tongue: true)
        case .jump:
            let sh = CGPoint(x: 61.25, y: 27), hp = CGPoint(x: 33.75, y: 28)
            let ls = legs(sh, hp, { front, _ in (front ? 1.0 : -1.0, 0.2) }, offs: (0, 0, 0, 0))
            return Pose(shoulder: sh, hip: hp, head: CGPoint(x: 73.25, y: 47.4), legs: ls,
                        wag: 2, tailUp: 2, ear: -0.95, tongue: true)
        case .bow(let i):
            // oyun daveti: ön taraf yerde, popo havada, kuyruk sallanır
            let sh = CGPoint(x: 62, y: 13.5), hp = CGPoint(x: 35, y: 29)
            let ls = legs(sh, hp, { front, _ in front ? (1.42, -0.1) : (0.05, 0) }, offs: (0, 0, 0, 0))
            return Pose(shoulder: sh, hip: hp, head: CGPoint(x: 74, y: 27), legs: ls,
                        wag: i == 0 ? 6 : -3, tailUp: 7, ear: 0.15, tongue: true)
        case .lie(let i):
            // başını patilerine koymuş uyuyor; iki kare nefes alıp verme
            let b: CGFloat = i == 0 ? 0 : 0.7
            let sh = CGPoint(x: 60, y: 14 + b), hp = CGPoint(x: 36, y: 15 + b)
            let ls = legs(sh, hp, { front, _ in front ? (1.5, 0) : (1.3, 2.4) }, offs: (0, 0, 0, 0))
            var p = Pose(shoulder: sh, hip: hp, head: CGPoint(x: 73, y: 17 + b * 0.4), legs: ls,
                         wag: 0, tailUp: -17, ear: 1.15, tongue: false)
            p.eyesClosed = true
            return p
        case .dig(let i):
            let sh = CGPoint(x: 60, y: 21), hp = CGPoint(x: 36, y: 27.5)
            let ls = legs(sh, hp, { front, off in
                if !front { return (0.1, 0) }
                let up = (off == 0) == (i == 0)
                return up ? (0.95, 1.5) : (-0.25, 0.2)
            }, offs: (1, 0, 0, 0))
            return Pose(shoulder: sh, hip: hp, head: CGPoint(x: 70, y: 24), legs: ls,
                        wag: i == 0 ? 3 : -2, tailUp: 5, ear: 0.25, tongue: false)
        }
    }

    static func side(_ p: Pose) -> (CGImage, CGPoint) {
        let img = image { ctx in drawSide(ctx, p) }
        return (img, CGPoint(x: p.head.x + 11.5, y: p.head.y - 5.5))
    }

    static func drawSide(_ ctx: CGContext, _ p: Pose) {
        let sh = p.shoulder, hp = p.hip, head = p.head

        func legPath(_ l: Leg) -> CGPath {
            let L1: CGFloat = l.front ? 9.5 : 10, L2: CGFloat = 9.5
            let knee = CGPoint(x: l.a.x + sin(l.th) * L1, y: l.a.y - cos(l.th) * L1)
            let th2 = l.th - l.bend
            let foot = CGPoint(x: knee.x + sin(th2) * L2, y: knee.y - cos(th2) * L2)
            let path = CGMutablePath()
            path.move(to: l.a); path.addLine(to: knee); path.addLine(to: foot)
            return path
        }
        func drawLegs(_ ls: [Leg], _ color: CGColor) {
            let paths = ls.map { (legPath($0), $0.front ? CGFloat(5) : 5.8) }
            for (q, w) in paths { ctx.addPath(q); ctx.setLineWidth(w + 2.2); ctx.setStrokeColor(line); ctx.strokePath() }
            for (q, w) in paths { ctx.addPath(q); ctx.setLineWidth(w - 0.4); ctx.setStrokeColor(color); ctx.strokePath() }
        }

        drawLegs(p.legs.filter { $0.far }, shadeW)

        // kuyruk
        let b = CGPoint(x: hp.x - 8, y: hp.y + 10)
        let tip = CGPoint(x: hp.x - 24, y: hp.y + 20 + p.wag + p.tailUp)
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: b.x + 2, y: b.y + 3))
        tail.addQuadCurve(to: tip, control: CGPoint(x: b.x - 6, y: b.y + 12 + p.wag * 0.5 + p.tailUp * 0.5))
        tail.addQuadCurve(to: CGPoint(x: b.x - 10, y: b.y + 3 + p.wag * 0.4), control: CGPoint(x: tip.x + 1, y: tip.y - 9))
        tail.addQuadCurve(to: CGPoint(x: b.x + 1, y: b.y - 4), control: CGPoint(x: b.x - 6, y: b.y - 4))
        tail.closeSubpath()
        group(ctx, [(tail, white)])

        if p.tongue {
            ctx.addPath(ellipse(head.x + 9.8, head.y - 8.6, 2.2, 3.3)); ctx.setFillColor(tongueC); ctx.fillPath()
        }

        // gövde: omuz ile kalça arasındaki doğruya göre döner
        let ang = atan2(sh.y - hp.y, sh.x - hp.x)
        let len = hypot(sh.x - hp.x, sh.y - hp.y)
        let mid = CGPoint(x: (sh.x + hp.x) / 2, y: (sh.y + hp.y) / 2 + 4.5)
        let rear = ellipse(hp.x, hp.y + 4.5, 11, 9.5)
        let torso = ellipse(mid.x, mid.y, len / 2 + 3, 8.5, angle: ang)
        let chest = ellipse(sh.x, sh.y + 5.5, 10, 9.5)
        let nb = CGPoint(x: sh.x + 5, y: sh.y + 10), hb = CGPoint(x: head.x - 4, y: head.y - 5)
        let nlen = hypot(hb.x - nb.x, hb.y - nb.y)
        let neck = ellipse((nb.x + hb.x) / 2, (nb.y + hb.y) / 2, max(6.5, nlen / 2 + 3), 6.5,
                           angle: atan2(hb.y - nb.y, hb.x - nb.x))
        let skull = ellipse(head.x, head.y, 8.6, 8.6)
        let muzzle = ellipse(head.x + 8.2, head.y - 3.2, 6.2, 4.6)
        group(ctx, [(rear, white), (torso, white), (chest, white), (neck, white), (skull, chestnut), (muzzle, white)])

        ctx.saveGState()
        ctx.addPath(rear); ctx.addPath(torso); ctx.addPath(chest)
        ctx.clip()
        ctx.setFillColor(chestnut)
        let sp = CGPoint(x: mid.x - 5.5 * cos(ang) - 4 * sin(ang), y: mid.y - 5.5 * sin(ang) + 4 * cos(ang))
        ctx.addPath(ellipse(sp.x, sp.y, 14, 8.5, angle: ang)); ctx.fillPath()
        ctx.addPath(ellipse(hp.x - 2, hp.y + 8, 9, 6.5)); ctx.fillPath()
        // göğüs tasması
        var ht = CGAffineTransform(translationX: sh.x - 3, y: sh.y + 6).rotated(by: ang)
        ctx.addPath(CGPath(rect: CGRect(x: -2.6, y: -14, width: 5.2, height: 28), transform: &ht))
        ctx.setFillColor(harness); ctx.fillPath()
        ctx.addPath(CGPath(rect: CGRect(x: -0.6, y: -14, width: 1.2, height: 28), transform: &ht))
        ctx.setFillColor(harnessRed); ctx.fillPath()
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(skull); ctx.clip()
        let blaze = CGMutablePath()
        blaze.move(to: CGPoint(x: head.x + 3, y: head.y + 8.6))
        blaze.addLine(to: CGPoint(x: head.x + 6.4, y: head.y + 7))
        blaze.addLine(to: CGPoint(x: head.x + 9.5, y: head.y - 1))
        blaze.addLine(to: CGPoint(x: head.x + 6.0, y: head.y - 1))
        blaze.closeSubpath()
        ctx.addPath(blaze); ctx.setFillColor(white); ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(muzzle); ctx.setFillColor(white); ctx.fillPath()

        drawLegs(p.legs.filter { !$0.far }, white)

        // yüz
        ctx.addPath(ellipse(head.x + 14, head.y - 1.8, 2.1, 2.0)); ctx.setFillColor(ink); ctx.fillPath()
        if p.eyesClosed {
            ctx.move(to: CGPoint(x: head.x + 1.4, y: head.y + 1.2))
            ctx.addQuadCurve(to: CGPoint(x: head.x + 5.4, y: head.y + 1.2), control: CGPoint(x: head.x + 3.4, y: head.y - 0.8))
            ctx.setStrokeColor(ink); ctx.setLineWidth(0.9); ctx.strokePath()
        } else {
            ctx.addPath(ellipse(head.x + 3.4, head.y + 0.9, 1.9, 2.0)); ctx.fillPath()
            ctx.addPath(ellipse(head.x + 4.0, head.y + 1.6, 0.6, 0.6)); ctx.setFillColor(white); ctx.fillPath()
        }
        ctx.move(to: CGPoint(x: head.x + 12.2, y: head.y - 5.6))
        ctx.addQuadCurve(to: CGPoint(x: head.x + 8.4, y: head.y - 6.2), control: CGPoint(x: head.x + 10.5, y: head.y - 6.8))
        ctx.setStrokeColor(ink); ctx.setLineWidth(0.7); ctx.strokePath()

        // uzun, dalgalı kulak
        let et = CGAffineTransform(translationX: head.x - 2.5, y: head.y + 5).rotated(by: p.ear)
        let ear = CGMutablePath()
        ear.move(to: CGPoint(x: -1, y: 1), transform: et)
        ear.addQuadCurve(to: CGPoint(x: -4.5, y: -14), control: CGPoint(x: -6.5, y: -4), transform: et)
        ear.addQuadCurve(to: CGPoint(x: -1, y: -20), control: CGPoint(x: -6, y: -19), transform: et)
        ear.addQuadCurve(to: CGPoint(x: 4, y: -18), control: CGPoint(x: 1.5, y: -22), transform: et)
        ear.addQuadCurve(to: CGPoint(x: 6, y: -13), control: CGPoint(x: 6.5, y: -17), transform: et)
        ear.addQuadCurve(to: CGPoint(x: 3.5, y: 1), control: CGPoint(x: 6.5, y: -4), transform: et)
        ear.closeSubpath()
        // kıvırcık kulak uçları
        var earParts: [(CGPath, CGColor)] = [(ear, earC)]
        for q in [CGPoint(x: -5, y: -15), CGPoint(x: -3, y: -19.8), CGPoint(x: 1.2, y: -20.8), CGPoint(x: 5, y: -18),
                  CGPoint(x: 6.4, y: -13.5)] {
            let c = q.applying(et)
            earParts.append((ellipse(c.x, c.y, 2.4, 2.4), earC))
        }
        group(ctx, earParts)
        ctx.setStrokeColor(curl)
        ctx.setLineWidth(0.6)
        for (a, c) in [(CGPoint(x: 0.5, y: -5), CGPoint(x: -1.5, y: -16)), (CGPoint(x: 3, y: -6), CGPoint(x: 2.5, y: -16))] {
            ctx.move(to: a.applying(et)); ctx.addLine(to: c.applying(et))
        }
        ctx.strokePath()
    }

    // MARK: Kameraya bakan oturuş

    static func front(blink: Bool, tongue: Bool, tilt: Bool, wag: Int) -> (CGImage, CGPoint) {
        let img = image { ctx in drawFront(ctx, blink: blink, tongue: tongue, tilt: tilt, wag: wag) }
        return (img, CGPoint(x: tilt ? 51.2 : 50, y: 35))
    }

    static func drawFront(_ ctx: CGContext, blink: Bool, tongue: Bool, tilt: Bool, wag: Int) {
        // kuyruk arkadan görünür ve sallanır
        let w: CGFloat = wag == 0 ? 1 : -1
        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: 58, y: 10))
        tail.addQuadCurve(to: CGPoint(x: 70 + w * 4, y: 27 + w * 2), control: CGPoint(x: 70, y: 11))
        tail.addQuadCurve(to: CGPoint(x: 75 + w * 5, y: 21 + w * 3), control: CGPoint(x: 76 + w * 4, y: 27 + w * 2))
        tail.addQuadCurve(to: CGPoint(x: 60, y: 7), control: CGPoint(x: 76, y: 9))
        tail.closeSubpath()
        group(ctx, [(tail, white)])

        // gövde, arka bacaklar, ön bacaklar
        let hauL = ellipse(38, 14, 10, 8), hauR = ellipse(62, 14, 10, 8)
        let body = ellipse(50, 25, 14, 16)
        let legL = CGPath(roundedRect: CGRect(x: 41.5, y: 7, width: 7, height: 20), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        let legR = CGPath(roundedRect: CGRect(x: 51.5, y: 7, width: 7, height: 20), cornerWidth: 3.5, cornerHeight: 3.5, transform: nil)
        let pawL = ellipse(45, 8.6, 4.8, 3), pawR = ellipse(55, 8.6, 4.8, 3)
        group(ctx, [(hauL, white), (hauR, white), (body, white)])
        ctx.saveGState()
        ctx.addPath(hauL); ctx.addPath(hauR); ctx.clip()
        ctx.setFillColor(chestnut)
        ctx.addPath(ellipse(31, 18, 8, 7)); ctx.fillPath()
        ctx.addPath(ellipse(69, 18, 8, 7)); ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(body); ctx.clip()
        ctx.setFillColor(chestnut)
        ctx.addPath(ellipse(65, 23, 6, 12)); ctx.fillPath()
        ctx.addPath(ellipse(35.5, 24, 4, 10)); ctx.fillPath()
        // göğüs tasması
        let band = CGMutablePath()
        band.move(to: CGPoint(x: 34, y: 31)); band.addQuadCurve(to: CGPoint(x: 66, y: 31), control: CGPoint(x: 50, y: 24))
        ctx.addPath(band); ctx.setStrokeColor(harness); ctx.setLineWidth(4.4); ctx.strokePath()
        ctx.addPath(band); ctx.setStrokeColor(harnessRed); ctx.setLineWidth(1.1); ctx.strokePath()
        ctx.restoreGState()
        group(ctx, [(legL, white), (legR, white), (pawL, white), (pawR, white)])
        ctx.setStrokeColor(CGColor(red: 0.55, green: 0.5, blue: 0.48, alpha: 0.8)); ctx.setLineWidth(0.6)
        for x in [43.4, 45.6, 53.4, 55.6] as [CGFloat] { ctx.move(to: CGPoint(x: x, y: 6.8)); ctx.addLine(to: CGPoint(x: x, y: 8.6)) }
        ctx.strokePath()

        // baş (eğilebilir)
        ctx.saveGState()
        if tilt {
            ctx.translateBy(x: 50, y: 34); ctx.rotate(by: -0.17); ctx.translateBy(x: -50, y: -34)
        }
        let skull = ellipse(50, 47, 13.5, 12.3)
        let muzzle = ellipse(50, 39.5, 9, 6.6)
        func ear(_ s: CGFloat) -> CGPath {
            var t = CGAffineTransform(translationX: 50, y: 0).scaledBy(x: s, y: 1).translatedBy(x: -50, y: 0)
            let e = CGMutablePath()
            e.move(to: CGPoint(x: 41, y: 56))
            e.addQuadCurve(to: CGPoint(x: 31.5, y: 46), control: CGPoint(x: 33, y: 56))
            e.addQuadCurve(to: CGPoint(x: 30, y: 31), control: CGPoint(x: 28, y: 39))
            e.addQuadCurve(to: CGPoint(x: 34.5, y: 27.5), control: CGPoint(x: 30.5, y: 27))
            e.addQuadCurve(to: CGPoint(x: 39, y: 30), control: CGPoint(x: 37.5, y: 26.5))
            e.addQuadCurve(to: CGPoint(x: 41.5, y: 44), control: CGPoint(x: 42, y: 36))
            e.addQuadCurve(to: CGPoint(x: 41, y: 56), control: CGPoint(x: 43, y: 52))
            e.closeSubpath()
            return e.copy(using: &t)!
        }
        group(ctx, [(skull, chestnut), (muzzle, white)])
        ctx.saveGState()
        ctx.addPath(skull); ctx.clip()
        let blaze = CGMutablePath()
        blaze.move(to: CGPoint(x: 47.4, y: 60.5))
        blaze.addLine(to: CGPoint(x: 52.6, y: 60.5))
        blaze.addLine(to: CGPoint(x: 55.6, y: 44))
        blaze.addLine(to: CGPoint(x: 44.4, y: 44))
        blaze.closeSubpath()
        ctx.addPath(blaze); ctx.setFillColor(white); ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(muzzle); ctx.setFillColor(white); ctx.fillPath()

        // gözler
        if blink {
            for x in [44.2, 55.8] as [CGFloat] {
                ctx.move(to: CGPoint(x: x - 2.6, y: 48))
                ctx.addQuadCurve(to: CGPoint(x: x + 2.6, y: 48), control: CGPoint(x: x, y: 50.6))
            }
            ctx.setStrokeColor(ink); ctx.setLineWidth(1.1); ctx.strokePath()
        } else {
            ctx.setFillColor(ink)
            ctx.addPath(ellipse(44.2, 48, 2.7, 2.9)); ctx.addPath(ellipse(55.8, 48, 2.7, 2.9)); ctx.fillPath()
            ctx.setFillColor(white)
            ctx.addPath(ellipse(45.1, 49.2, 0.95, 0.95)); ctx.addPath(ellipse(56.7, 49.2, 0.95, 0.95)); ctx.fillPath()
        }
        // yanaklarda hafif pembelik
        ctx.setFillColor(CGColor(red: 0.95, green: 0.55, blue: 0.55, alpha: 0.25))
        ctx.addPath(ellipse(41, 41.5, 2.6, 1.6)); ctx.addPath(ellipse(59, 41.5, 2.6, 1.6)); ctx.fillPath()

        // ağız: gülümseme (dil dışarıda ya da kapalı)
        if tongue {
            ctx.addPath(ellipse(50, 35.4, 4.6, 3.1)); ctx.setFillColor(CGColor(red: 0.42, green: 0.10, blue: 0.12, alpha: 1)); ctx.fillPath()
            ctx.addPath(ellipse(50, 32.4, 3.4, 4.6)); ctx.setFillColor(tongueC); ctx.fillPath()
            ctx.move(to: CGPoint(x: 50, y: 35.5)); ctx.addLine(to: CGPoint(x: 50, y: 30.5))
            ctx.setStrokeColor(CGColor(red: 0.75, green: 0.3, blue: 0.35, alpha: 1)); ctx.setLineWidth(0.5); ctx.strokePath()
        }
        ctx.move(to: CGPoint(x: 50, y: 40.4)); ctx.addLine(to: CGPoint(x: 50, y: 38.2))
        ctx.move(to: CGPoint(x: 50, y: 38.2)); ctx.addQuadCurve(to: CGPoint(x: 45, y: 38), control: CGPoint(x: 47.2, y: 35.8))
        ctx.move(to: CGPoint(x: 50, y: 38.2)); ctx.addQuadCurve(to: CGPoint(x: 55, y: 38), control: CGPoint(x: 52.8, y: 35.8))
        ctx.setStrokeColor(ink); ctx.setLineWidth(0.8); ctx.strokePath()
        ctx.addPath(ellipse(50, 42.6, 3.2, 2.3)); ctx.setFillColor(ink); ctx.fillPath()
        ctx.addPath(ellipse(49, 43.3, 0.9, 0.5)); ctx.setFillColor(CGColor(gray: 1, alpha: 0.6)); ctx.fillPath()

        // kulaklar
        var earParts: [(CGPath, CGColor)] = [(ear(1), earC), (ear(-1), earC)]
        for s in [1, -1] as [CGFloat] {
            for (x, y) in [(29.8, 36.5), (30.6, 31), (33.6, 27.6), (37.6, 27.6), (40.2, 31), (30.4, 42)] as [(CGFloat, CGFloat)] {
                earParts.append((ellipse(50 + (x - 50) * s, y, 2.7, 2.7), earC))
            }
        }
        group(ctx, earParts)
        ctx.setStrokeColor(curl); ctx.setLineWidth(0.6)
        for s in [1, -1] as [CGFloat] {
            for (a, c) in [(CGPoint(x: 37, y: 50), CGPoint(x: 33, y: 33)), (CGPoint(x: 39.5, y: 46), CGPoint(x: 37, y: 31))] {
                ctx.move(to: CGPoint(x: 50 + (a.x - 50) * s, y: a.y)); ctx.addLine(to: CGPoint(x: 50 + (c.x - 50) * s, y: c.y))
            }
        }
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Kontrol için tüm kareleri bir ızgaraya çizer.
    static func contactSheet() -> CGImage {
        let art = DogArt.shared
        let cols = 8, cw = 220, ch = 150
        let rows = (art.frames.count + cols - 1) / cols
        let ctx = CGContext(data: nil, width: cols * cw, height: rows * ch, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(CGColor(red: 0.85, green: 0.9, blue: 0.97, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: cols * cw, height: rows * ch))
        for (i, img) in art.frames.enumerated() {
            let x = (i % cols) * cw + 10, y = (rows - 1 - i / cols) * ch + 5
            ctx.setStrokeColor(CGColor(gray: 0.6, alpha: 1))
            ctx.move(to: CGPoint(x: x, y: y + 14)); ctx.addLine(to: CGPoint(x: x + 200, y: y + 14)); ctx.strokePath()
            ctx.draw(img, in: CGRect(x: x, y: y, width: 200, height: 140))
            let m = art.mouth[i]
            ctx.setFillColor(CGColor(red: 0.2, green: 0.8, blue: 0.2, alpha: 0.8))
            ctx.fillEllipse(in: CGRect(x: CGFloat(x) + m.x * 2 - 2, y: CGFloat(y) + m.y * 2 - 2, width: 4, height: 4))
        }
        return ctx.makeImage()!
    }
}
