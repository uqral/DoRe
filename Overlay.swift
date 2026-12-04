// DoRe — ekran başına şeffaf katman: kulübe, mama kabı, oyuncaklar, köpek, kalpler (ve eski kar efektinin parçaları).
// Kilit ekranında her ekranda tek pencere her şeyi çizer. Masaüstü önizlemesinde iki pencere vardır: eşyalar
// duvar kâğıdının hemen üstünde (pencerelerin arkasında), köpek ve elindeki/havadaki oyuncaklar pencerelerin üstünde.

import AppKit
import QuartzCore

final class CapLayers {
    let container = CALayer()
    let fill = CAShapeLayer()
    let shade = CAGradientLayer()
    let shadeMask = CAShapeLayer()
    var version = -1, winsVersion = -1, lastFrame = 0
    init() {
        fill.fillColor = snowWhite
        fill.shadowColor = CGColor(red: 0.04, green: 0.10, blue: 0.28, alpha: 1)
        fill.shadowOpacity = 0.4
        fill.shadowRadius = 1.6
        fill.shadowOffset = CGSize(width: 0, height: 0.8)
        shade.colors = [CGColor(red: 1, green: 1, blue: 1, alpha: 0), CGColor(red: 0.70, green: 0.80, blue: 0.95, alpha: 0.55)]
        shade.startPoint = CGPoint(x: 0.5, y: 0)
        shade.endPoint = CGPoint(x: 0.5, y: 1)
        shade.mask = shadeMask
        container.addSublayer(fill)
        container.addSublayer(shade)
    }
}

/// Her şey Core Animation / Metal ile GPU'da birleştirilir; CPU yalnızca değişen kar yığınlarının yolunu hazırlar.
final class OverlayView: NSView {
    let origin: CGPoint      // bu ekranın Quartz global koordinatlarındaki sol üst köşesi
    unowned let snow: Snow
    enum Part { case all, scenery, dog }
    let part: Part
    let root = CALayer()
    let content = CALayer()
    let capsHost = CALayer()
    let chunkHost = CALayer()
    let flakeHost = CALayer()
    let dogBox = CALayer()
    let dogLayer = CALayer()
    let dogMask = CAShapeLayer()
    let toysBack = CALayer()        // yerde duran oyuncaklar: köpeğin arkasında
    let toysFront = CALayer()       // ağızdaki, eldeki, havadaki oyuncaklar: köpeğin önünde
    var toyLayers: [ObjectIdentifier: (ToyKind, CALayer)] = [:]     // her oyuncağa bir katman (her ekranda bir takım)
    let bowlEmpty = CALayer()
    let bowlFull = CALayer()
    let agility = AgilityLayers()   // parkur: engeller, slalom, tünel, tahterevalli
    var heartPool: [CALayer] = []
    var heartKinds: [Int] = []
    var dogInside = false
    let kennelBack = CALayer()
    let kennelFront = CALayer()
    var metal: MetalSnow?
    var flakePool: [CALayer] = []
    var flakeKeys: [Int] = []
    var flakeOpacity: [Float] = []
    var capLayers: [CGWindowID: CapLayers] = [:]
    var chunkPool: [CALayer] = []
    var chunkKeys: [CGFloat] = []
    var dogFrame = -1

    init(frame: NSRect, origin: CGPoint, snow: Snow, scale: CGFloat, part: Part = .all) {
        self.origin = origin
        self.snow = snow
        self.part = part
        super.init(frame: frame)
        // AppKit kök katmanın ayarlarını kendisi yönetir (çevirme ayarını sıfırlayabilir).
        // Bu yüzden y-aşağı koordinatları kendi iç katmanımızda kuruyoruz.
        root.frame = bounds
        layer = root
        wantsLayer = true
        content.frame = bounds
        content.isGeometryFlipped = true
        root.addSublayer(content)

        // Köpek kar yığınlarının altında: patileri karın içinde kalır
        let ds = DogArt.size
        dogBox.frame = CGRect(origin: .zero, size: ds)
        dogBox.isHidden = true
        dogLayer.bounds = CGRect(origin: .zero, size: ds)
        dogLayer.position = CGPoint(x: ds.width / 2, y: ds.height / 2)
        dogMask.fillColor = CGColor(gray: 0, alpha: 1)
        dogBox.addSublayer(dogLayer)
        content.addSublayer(dogBox)

        capsHost.frame = bounds
        content.addSublayer(capsHost)
        for (l, img) in [(bowlEmpty, Bowl.empty), (bowlFull, Bowl.full)] {
            l.contents = img
            l.bounds = CGRect(origin: .zero, size: Bowl.size)
            l.isHidden = true
        }
        // sıra: kulübenin içi < (içerideki) köpek < kulübenin önü < mama kabı < yerdeki oyuncaklar < (dışarıdaki) köpek
        //       < ağızdaki/havadaki oyuncaklar < kalpler
        for (l, img) in [(kennelBack, Kennel.back), (kennelFront, Kennel.front)] {
            l.contents = img
            l.bounds = CGRect(origin: .zero, size: Kennel.size)
            l.isHidden = true
            content.addSublayer(l)
        }
        content.addSublayer(bowlEmpty)
        content.addSublayer(bowlFull)
        for l in [toysBack, toysFront] { l.frame = bounds; content.addSublayer(l) }
        content.insertSublayer(dogBox, below: toysFront)
        agility.install(in: content, below: toysBack, front: toysFront)
        if Settings.renderer == .metal, let m = MetalSnow(scale: scale) {
            metal = m
            m.layer.frame = bounds
            content.addSublayer(m.layer)
        } else {
            for l in [chunkHost, flakeHost] {
                l.frame = bounds
                content.addSublayer(l)
            }
        }
    }
    required init?(coder: NSCoder) { fatalError() }

    func update(frameNo: Int) {
        // Toplamda tek bir çevirme olsun: kök çevrilmişse iç katman çevrilmesin.
        let wantFlip = !root.isGeometryFlipped
        if content.isGeometryFlipped != wantFlip { content.isGeometryFlipped = wantFlip }
        if content.frame != root.bounds { content.frame = root.bounds }
        if let m = metal, m.layer.frame != content.bounds { m.layer.frame = content.bounds }
        if metal == nil {
            updateFlakes()
            updateChunks()
        }
        updateCaps(frameNo)
        updateDog()
        updateAgility()
        updateKennel()
        updateBowl()
        updateToys()
        updateHearts()
    }

    func renderMetal() { metal?.render(snow, origin: origin) }

    // MARK: Katman modunda kar taneleri

    func updateFlakes() {
        let area = bounds.insetBy(dx: -6, dy: -6)
        let anyFade = !snow.fades.isEmpty
        var k = 0
        for f in snow.flakes {
            let p = CGPoint(x: f.x - origin.x, y: f.y - origin.y)
            guard area.contains(p) else { continue }
            let ff = anyFade ? Float(snow.focusFactor(CGPoint(x: f.x, y: f.y))) : 1
            if ff < 0.01 { continue }
            let l: CALayer
            if k < flakePool.count { l = flakePool[k] } else {
                l = CALayer()
                flakeHost.addSublayer(l)
                flakePool.append(l)
                flakeKeys.append(-1)
                flakeOpacity.append(1)
            }
            if flakeKeys[k] != f.bucket {
                flakeKeys[k] = f.bucket
                l.contents = sprites.dot(r: f.r, alpha: Snow.flakeAlpha(f.bucket), halo: 0.2)
                let side = ((f.r * 4).rounded() / 4 + Sprites.pad) * 2
                l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            }
            if abs(flakeOpacity[k] - ff) > 0.02 { l.opacity = ff; flakeOpacity[k] = ff }
            l.position = p
            if l.isHidden { l.isHidden = false }
            k += 1
        }
        var j = k
        while j < flakePool.count { if !flakePool[j].isHidden { flakePool[j].isHidden = true }; j += 1 }
    }

    func updateChunks() {
        var k = 0
        let area = bounds.insetBy(dx: -14, dy: -14)
        for c in snow.chunks {
            let p = CGPoint(x: c.x - origin.x, y: c.y - origin.y)
            guard area.contains(p) else { continue }
            if k >= 800 { break }
            let l: CALayer
            if k < chunkPool.count { l = chunkPool[k] } else {
                l = CALayer()
                chunkHost.addSublayer(l)
                chunkPool.append(l)
                chunkKeys.append(-1)
            }
            let rq = (c.r * 4).rounded() / 4
            if chunkKeys[k] != rq {
                chunkKeys[k] = rq
                l.contents = sprites.dot(r: rq, alpha: 1, halo: 0.28)
                let side = (rq + Sprites.pad) * 2
                l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            }
            l.position = p
            if l.isHidden { l.isHidden = false }
            k += 1
        }
        var j = k
        while j < chunkPool.count { if !chunkPool[j].isHidden { chunkPool[j].isHidden = true }; j += 1 }
    }

    // MARK: Kar yığınları

    func updateCaps(_ frameNo: Int) {
        var seen = Set<CGWindowID>()
        let wins = snow.wins
        for i in 0..<wins.count {
            let w = wins[i]
            guard w.target, let cap = snow.caps[w.id] else { continue }
            var peak: Float = 0
            for h in cap.heights where h > peak { peak = h }
            if peak < 0.4 { continue }
            let band = CGRect(x: w.frame.minX - 2, y: w.frame.minY - CGFloat(peak) - 4,
                              width: w.frame.width + 4, height: CGFloat(peak) + 6)
            let local = band.offsetBy(dx: -origin.x, dy: -origin.y)
            guard local.intersects(bounds) else { continue }
            seen.insert(w.id)
            let cl: CapLayers
            if let c = capLayers[w.id] { cl = c } else {
                cl = CapLayers()
                capsHost.addSublayer(cl.container)
                capLayers[w.id] = cl
            }
            let moved = cl.winsVersion != snow.winsVersion
            // pencere sürüklenirken ya da kar kayarken her karede, aksi halde 3 karede bir yenile
            let urgent = moved || cap.slideV != 0 || snow.dragging
            if !urgent && (cl.version == cap.version || frameNo - cl.lastFrame < 3) { continue }
            if !moved && cl.version == cap.version { continue }
            cl.version = cap.version
            cl.winsVersion = snow.winsVersion
            cl.lastFrame = frameNo

            let left = w.frame.minX - origin.x, top = w.frame.minY - origin.y
            let path = CGMutablePath()
            path.move(to: CGPoint(x: left + 3, y: top))
            let n = cap.heights.count
            cap.heights.withUnsafeBufferPointer { h in
                for c in 0..<n {
                    path.addLine(to: CGPoint(x: left + (CGFloat(c) + 0.5) * colW, y: top - CGFloat(h[c])))
                }
            }
            path.addLine(to: CGPoint(x: left + w.frame.width - 3, y: top))
            path.closeSubpath()
            var visible: CGPath = path
            for j in 0..<i where wins[j].frame.intersects(band) {
                visible = visible.subtracting(CGPath(rect: wins[j].frame.offsetBy(dx: -origin.x, dy: -origin.y), transform: nil))
            }
            cl.fill.path = visible
            cl.fill.shadowPath = visible
            cl.shade.frame = local
            cl.shadeMask.frame = cl.shade.bounds
            var t = CGAffineTransform(translationX: -local.minX, y: -local.minY)
            cl.shadeMask.path = visible.copy(using: &t)
        }
        for (id, cl) in capLayers where !seen.contains(id) {
            cl.container.removeFromSuperlayer()
            capLayers[id] = nil
        }
    }

    // MARK: Köpek

    func updateDog() {
        guard let d = snow.dog, d.alpha > 0.01, part == .all || (part == .scenery) == snow.dogLow(d) else {
            if !dogBox.isHidden { dogBox.isHidden = true }
            return
        }
        let sz = DogArt.size
        let fx = d.x - origin.x, fy = d.y - origin.y
        let box = CGRect(x: fx - sz.width / 2, y: fy - DogArt.feetFromTop, width: sz.width, height: sz.height)
        guard box.intersects(bounds) else {
            if !dogBox.isHidden { dogBox.isHidden = true }
            return
        }
        dogBox.isHidden = false
        dogBox.frame = box
        if d.inKennel != dogInside {
            dogInside = d.inKennel
            if d.inKennel { content.insertSublayer(dogBox, above: kennelBack) } else { content.insertSublayer(dogBox, below: toysFront) }
        }
        dogBox.opacity = Float(d.alpha)
        let fi = d.frame
        if dogLayer.contents == nil { dogLayer.contents = DogArt.shared.atlas }
        if fi != dogFrame { dogFrame = fi; dogLayer.contentsRect = DogArt.shared.rects[fi] }
        let near = 1 - 0.05 * d.depth          // slalomda direklerin arkasındayken biraz küçük (uzak)
        dogLayer.transform = CATransform3DRotate(CATransform3DMakeScale((d.faceCam ? 1 : d.dir) * near, near, 1), d.pitch, 0, 0, 1)

        // Pencerenin (ve öndeki pencerelerin) arkasında kalan kısmı gizle
        let local = dogBox.bounds
        var occ: [CGRect] = []
        for r in snow.dogOccluders() {
            let q = r.offsetBy(dx: -origin.x - box.minX, dy: -origin.y - box.minY)
            if q.intersects(local) { occ.append(q) }
        }
        if occ.isEmpty {
            if dogBox.mask != nil { dogBox.mask = nil }
        } else {
            let o = CGMutablePath()
            for r in occ { o.addRect(r) }
            dogMask.frame = local
            dogMask.path = CGPath(rect: local, transform: nil).subtracting(o)
            if dogBox.mask == nil { dogBox.mask = dogMask }
        }
    }
}

extension OverlayView {
    func updateKennel() {
        // bu ekranın kulübesi (her ekranda bir tane)
        let sz = Kennel.size
        let sink = max(2, min(Kennel.doorBottom, 5))      // kapı eşiği zemine otursun, karlı dibi biraz aşağı taşsın
        func boxOf(_ k: Kennel) -> CGRect {
            CGRect(x: k.x - sz.width / 2 - origin.x, y: k.y + sink - sz.height - origin.y, width: sz.width, height: sz.height)
        }
        guard part != .dog, let k = snow.kennels.first(where: { boxOf($0).intersects(bounds) }) else {
            if !kennelFront.isHidden { kennelBack.isHidden = true; kennelFront.isHidden = true }
            return
        }
        let box = boxOf(k)
        let show = true
        for l in [kennelBack, kennelFront] {
            if l.isHidden == show { l.isHidden = !show }
            if show && l.frame != box { l.frame = box }
        }
    }

    func updateHearts() {
        var k = 0
        for h in snow.hearts where part == .all || (part == .scenery) == h.low {
            let p = CGPoint(x: h.x - origin.x, y: h.y - origin.y)
            guard bounds.insetBy(dx: -10, dy: -10).contains(p) else { continue }
            let l: CALayer
            if k < heartPool.count { l = heartPool[k] } else {
                l = CALayer()
                content.addSublayer(l)
                heartPool.append(l)
                heartKinds.append(-1)
            }
            if heartKinds[k] != h.kind {
                heartKinds[k] = h.kind
                l.contents = h.kind == 1 ? Kennel.zImage : Snow.heartImage
                let side: CGFloat = h.kind == 1 ? 12 : 14
                l.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            }
            let grow = min(1, h.age / 0.18)
            l.position = p
            l.transform = CATransform3DMakeScale(h.size * (0.4 + 0.6 * grow), h.size * (0.4 + 0.6 * grow), 1)
            l.opacity = Float(min(1, (h.life - h.age) / 0.5))
            if l.isHidden { l.isHidden = false }
            k += 1
        }
        var j = k
        while j < heartPool.count { if !heartPool[j].isHidden { heartPool[j].isHidden = true }; j += 1 }
    }

    func updateBowl() {
        let sz = Bowl.size
        func boxOf(_ b: Bowl) -> CGRect {
            CGRect(x: b.x - sz.width / 2 - origin.x, y: b.y + 2 - sz.height - origin.y, width: sz.width, height: sz.height)
        }
        guard part != .dog, let b = snow.bowls.first(where: { boxOf($0).intersects(bounds) }) else {
            if !bowlEmpty.isHidden { bowlEmpty.isHidden = true; bowlFull.isHidden = true }
            return
        }
        let box = boxOf(b)
        let show = true
        for l in [bowlEmpty, bowlFull] {
            if l.isHidden == show { l.isHidden = !show }
            if show && l.frame != box { l.frame = box }
        }
        let o = Float(b.shown)
        if abs(bowlFull.opacity - o) > 0.01 || (o == 0) != (bowlFull.opacity == 0) { bowlFull.opacity = o }
    }

    func updateToys() {
        let d = snow.dog
        var seen = Set<ObjectIdentifier>()
        for t in snow.toys {
            let id = ObjectIdentifier(t)
            seen.insert(id)
            let l: CALayer
            if let (k, old) = toyLayers[id], k == t.kind { l = old } else {
                toyLayers[id]?.1.removeFromSuperlayer()
                l = CALayer()
                l.contents = t.kind.image
                l.bounds = CGRect(origin: .zero, size: t.kind.size)
                l.isHidden = true
                l.shadowColor = CGColor(red: 0.04, green: 0.10, blue: 0.28, alpha: 1)
                l.shadowOpacity = 0.25
                l.shadowRadius = 1.5
                l.shadowOffset = CGSize(width: 0, height: 1)
                toysBack.addSublayer(l)
                toyLayers[id] = (t.kind, l)
            }
            var hide = t.alpha < 0.01 || !(part == .all || (part == .scenery) == snow.toyLow(t))
            let p = CGPoint(x: t.x - origin.x, y: t.y - origin.y)
            if !hide { hide = !bounds.insetBy(dx: -40, dy: -40).contains(p) }
            // kemirirken kemik köpeğin resminin içinde
            if !hide, t.inMouth, let d, d.act == .chew, DogArt.shared.chewHasBone { hide = true }
            // arkadaki bir pencerenin üstündeyse ya da ağızdaki köpek bir pencerenin arkasındaysa öndekiler örter
            if !hide, case .window(let id)? = t.surface, let i = snow.wins.firstIndex(where: { $0.id == id }) {
                hide = snow.covered(CGPoint(x: t.x, y: t.y), before: i)
            }
            if !hide, t.inMouth, snow.dogOccluders().contains(where: { $0.contains(CGPoint(x: t.x, y: t.y)) }) { hide = true }
            if hide {
                if !l.isHidden { l.isHidden = true }
                continue
            }
            let front = t.inMouth || t.held || t.surface == nil
            let host = front ? toysFront : toysBack
            if l.superlayer !== host { host.addSublayer(l) }
            if l.isHidden { l.isHidden = false }
            l.position = p
            l.opacity = Float(t.alpha)
            l.transform = CATransform3DMakeRotation(t.angle, 0, 0, 1)
        }
        for (id, (_, l)) in toyLayers where !seen.contains(id) {
            l.removeFromSuperlayer()
            toyLayers[id] = nil
        }
    }
}

final class OverlayWindow: NSWindow {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
