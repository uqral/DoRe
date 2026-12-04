// DoRe — parkur (agility) alanı: kulübenin öbür yanında, ekranın solunda küçük bir köpek parkı. Atlama engeli,
// slalom direkleri, tünel ve tahterevalli. Köpek ara sıra parkuru baştan sona koşar: engelin üstünden atlar,
// direklerin bir önünden bir arkasından geçerek slalom yapar, tünele girip öbür ucundan çıkar, tahterevallinin
// üstünde yürür (ortayı geçince tahta öbür yana yatar); bitirince sevinçle zıplar.
//
// Çizim: her engelin köpeğin arkasında kalan (`AgilityLayers.back`) ve köpek parkurdayken önünde kalan
// (`AgilityLayers.front`: tünelin gövdesi, engelin öndeki direği, çift sıradaki slalom direkleri) parçaları ayrı
// katmanlardır. Köpek parkurda değilken ön katman da köpeğin arkasına alınır (önünden geçer).

import AppKit
import QuartzCore

enum ObstacleKind { case hurdle, slalom, tunnel, seesaw }

struct Obstacle {
    let kind: ObstacleKind
    var x0: CGFloat                        // sol kenar (Quartz global)
    var width: CGFloat { Course.width(kind) }
    var x1: CGFloat { x0 + width }
    var mid: CGFloat { x0 + width / 2 }
}

/// Bir ekranın zeminindeki parkur.
final class Course {
    static var made = 0
    let id: Int                            // çizim katmanları bununla eşleşir (sahne yeniden kurulunca yenilenir)
    let floor: Int
    let y: CGFloat                         // zemin çizgisi
    var items: [Obstacle]                  // soldan sağa
    var tilt: CGFloat                      // tahterevalli: +1 sağ ucu yerde, -1 sol ucu (yatarken arada)
    var tiltTarget: CGFloat
    init(floor: Int, y: CGFloat, items: [Obstacle]) {
        Course.made += 1
        id = Course.made
        self.floor = floor; self.y = y; self.items = items
        tilt = Bool.random() ? 1 : -1
        tiltTarget = tilt
    }

    // ölçüler (pt) — köpek ekranda ~110×72 pt
    static let hurdleW: CGFloat = 84, barH: CGFloat = 30
    static let poleCount = 6, poleGap: CGFloat = 42, poleH: CGFloat = 112, slalomPad: CGFloat = 20
    static let tunnelLen: CGFloat = 180, tunnelH: CGFloat = 84, tunnelEnd: CGFloat = 11
    static let plankLen: CGFloat = 196, plankT: CGFloat = 6, pivotH: CGFloat = 32

    static func width(_ k: ObstacleKind) -> CGFloat {
        switch k {
        case .hurdle: return hurdleW
        case .slalom: return CGFloat(poleCount - 1) * poleGap + slalomPad * 2
        case .tunnel: return tunnelLen
        case .seesaw: return plankLen
        }
    }
    /// tahtanın en fazla eğimi: ucu yere değer
    static let tiltMax: CGFloat = asin((pivotH - plankT) / (plankLen / 2))

    var seesaw: Obstacle? { items.first { $0.kind == .seesaw } }
    var slalom: Obstacle? { items.first { $0.kind == .slalom } }
    /// tahtanın açısı (y aşağı uzayda + saat yönü: sağ ucu aşağıda); yatarken yumuşak başlar, yumuşak biter
    var plankAngle: CGFloat { (smooth01((tilt + 1) / 2) * 2 - 1) * Course.tiltMax }
    var pivot: CGPoint? { seesaw.map { CGPoint(x: $0.mid, y: y - Course.pivotH) } }
    /// tahtanın üst yüzeyinin x'teki yüksekliği (Quartz y); tahtanın üstünde değilse nil
    func plankY(at x: CGFloat) -> CGFloat? {
        guard let p = pivot else { return nil }
        let a = plankAngle, dx = x - p.x
        guard abs(dx) <= Course.plankLen / 2 * cos(a) else { return nil }
        return p.y + dx * tan(a)
    }
    func poleX(_ k: Int) -> CGFloat? { slalom.map { $0.x0 + Course.slalomPad + CGFloat(k) * Course.poleGap } }
    var minX: CGFloat { items.first?.x0 ?? 0 }
    var maxX: CGFloat { items.last?.x1 ?? 0 }
}

/// Köpeğin parkurdaki koşusu.
final class AgilityRun {
    let course: Course
    let dir: CGFloat                       // +1 soldan sağa
    let order: [Int]                       // engellerin geçiliş sırası
    var idx = -1                           // -1: parkurun başına gidiyor; order.count: bitti
    var stage = 0                          // engelin içindeki adım
    var t: CGFloat = 0
    init(course: Course, dir: CGFloat, order: [Int]) { self.course = course; self.dir = dir; self.order = order }
    var current: Obstacle? { idx >= 0 && idx < order.count ? course.items[order[idx]] : nil }
}

extension Snow {
    // MARK: Kurulum

    /// Her ekranda kulübenin, mama kabının ve oyuncakların solunda kalan boşluğa sığdığı kadar engel koyar.
    func setUpCourses() {
        courses = []
        for ken in kennels where ken.floor < floors.count {
            let f = floors[ken.floor]
            var right = ken.x - Kennel.size.width / 2
            if let b = bowls.first(where: { $0.floor == ken.floor }) { right = min(right, b.x - Bowl.size.width / 2) }
            for k in ToyKind.allCases { if let x = restSpot(k, floor: ken.floor) { right = min(right, x - k.size.width / 2) } }
            right -= 40
            let left = f.minX + 80                 // köpek parkura yandan koşarak girebilsin
            let room = right - left
            let gap: CGFloat = 26
            var picked: [ObstacleKind] = []
            var used: CGFloat = 0
            for k in [ObstacleKind.slalom, .tunnel, .seesaw, .hurdle] {
                let w = Course.width(k) + (picked.isEmpty ? 0 : gap)
                if used + w <= room { picked.append(k); used += w }
            }
            guard !picked.isEmpty else { continue }       // dar ekranda yalnızca slalom
            // soldan sağa: tahterevalli, tünel, slalom, engel (köpek kulübe yanından gelince önce engelden atlar)
            let kinds = [ObstacleKind.seesaw, .tunnel, .slalom, .hurdle].filter { picked.contains($0) }
            let spare = room - used
            let g = gap + min(40, spare / CGFloat(kinds.count + 1))
            let total = used + (g - gap) * CGFloat(kinds.count - 1)
            var x = left + (room - total) / 2
            var items: [Obstacle] = []
            for k in kinds { items.append(Obstacle(kind: k, x0: x.rounded())); x += Course.width(k) + g }
            courses.append(Course(floor: ken.floor, y: f.y, items: items))
        }
    }

    func stepCourses(_ dt: CGFloat) {
        for c in courses where c.tilt != c.tiltTarget {
            let v = dt / 0.32                      // tahta yarım saniyede öbür yana yatar
            c.tilt = c.tiltTarget > c.tilt ? min(c.tiltTarget, c.tilt + v) : max(c.tiltTarget, c.tilt - v)
        }
    }

    func course(for d: Dog) -> Course? {
        guard case .floor(let i)? = d.surface else { return nil }
        return courses.first { $0.floor == i }
    }

    /// Köpek önizlemede eşyalarla birlikte (pencerelerin arkasında) mı çizilir: kulübede ya da parkurda.
    func dogLow(_ d: Dog) -> Bool { d.inKennel || d.act == .agility }

    // MARK: Koşu

    /// `.agility`ye girer: yeni bir koşu planlar ya da (engelden atlayıp indiyse) sürdürür.
    func startAgility(_ d: Dog) -> Bool {
        if d.agility != nil { return true }
        guard let c = course(for: d), !c.items.isEmpty else { return false }
        // tahterevalliye alçak ucundan çıkılır: koşunun yönünü o belirler (her koşuda yön değişir)
        let dir: CGFloat = c.seesaw != nil ? -c.tiltTarget : (d.x < (c.minX + c.maxX) / 2 ? 1 : -1)
        let idx = Array(c.items.indices)
        d.agility = AgilityRun(course: c, dir: dir, order: dir > 0 ? idx : idx.reversed())
        return true
    }

    /// Parkurda bir adım: bu karedeki yatay hız.
    func agilityGrounded(_ d: Dog, _ g: Ground, _ dt: CGFloat) -> CGFloat {
        guard let r = d.agility, case .floor(let fi)? = d.surface, fi == r.course.floor, r.t < 60 else {
            d.agility = nil; nextAct(d); return 0
        }
        r.t += dt
        let c = r.course, dir = r.dir
        /// x'e (global) koşar; vardıysa nil
        func go(_ x: CGFloat, _ speed: CGFloat) -> CGFloat? {
            let t = clamp(x - g.x0, 24, max(25, g.w - 24))
            let dx = t - d.relX
            if abs(dx) < 4 { return nil }
            d.speed = speed
            d.dir = sgn(dx)
            return d.dir * min(speed, abs(dx) / dt)
        }
        func next() { r.idx += 1; r.stage = 0 }

        if r.idx < 0 {
            let first = c.items[r.order[0]]
            let start = (dir > 0 ? first.x0 : first.x1) - dir * (first.kind == .hurdle ? 30 : 80)
            if let m = go(start, 300) { return m }
            next()
            d.dir = dir
            return 0
        }
        guard let ob = r.current else {
            // bitti: biraz daha koşup sevinçle zıplar
            if r.stage == 0, let m = go((dir > 0 ? c.maxX : c.minX) + dir * 60, 300) { return m }
            d.agility = nil
            addHeart(d); addHeart(d); addHeart(d)
            setAct(d, .hop)
            d.spinFlip = 1
            return 0
        }
        let entry = dir > 0 ? ob.x0 : ob.x1, exit = dir > 0 ? ob.x1 : ob.x0
        switch ob.kind {
        case .hurdle:
            // koşup sıçrar, öbür yana iner (inince `pending` ile koşuya devam eder)
            if let m = go(ob.mid - dir * 66, 340) { return m }
            next()
            d.pending = .agility
            leap(d, toX: ob.mid + dir * 72, toY: c.y, T: 0.56)
            return 0
        case .slalom:
            if r.stage == 0 {
                if let m = go(entry - dir * 4, 300) { return m }
                r.stage = 1
            }
            if let m = go(exit + dir * 4, 150) { return m }
            next()
            return 0
        case .tunnel:
            // içinden koşarak geçer: tünelin gövdesi köpeğin önünde, uçlardaki karanlık ağızlar arkasında
            if let m = go(exit + dir * 62, 330) { return m }
            next()
            return 0
        case .seesaw:
            let half = Course.plankLen / 2 * cos(Course.tiltMax)
            switch r.stage {
            case 0:
                if c.tiltTarget == dir { next(); return 0 }        // alçak ucu öbür yanda: atlar
                if let m = go(ob.mid - dir * (half + 30), 300) { return m }
                r.stage = 1
                return 0
            case 1:
                // alçak ucundan tırmanır, ortayı biraz geçince tahta öbür yana yatar
                if let m = go(ob.mid + dir * 12, 85) { return m }
                c.tiltTarget = dir
                r.stage = 2
                return 0
            case 2:
                if c.tilt != c.tiltTarget { return 0 }             // tahta yatarken bekler
                r.stage = 3
                return 0
            default:
                if let m = go(ob.mid + dir * (half + 40), 105) { return m }
                next()
                return 0
            }
        }
    }

    /// Duruşu parkura uydurur: tahterevallinin üstünde yükselir ve eğilir, slalomda direklerin önüne/arkasına geçer.
    /// Parkur yarıda kalırsa (oyuncak atıldı, sevildi) tahtadan yumuşakça iner.
    func agilityPose(_ d: Dog, _ dt: CGFloat) {
        var lift: CGFloat = 0, depth: CGFloat = 0
        var pitch: CGFloat?
        if d.act == .agility, let r = d.agility {
            let c = r.course
            if r.current?.kind == .seesaw, r.stage >= 1, let py = c.plankY(at: d.x) {
                lift = max(0, c.y - py)
                pitch = c.plankAngle * d.dir
            }
            if let s = c.slalom, d.x > s.x0, d.x < s.x1, let p0 = c.poleX(0) {
                // çift sıradaki direkler önde: köpek onların arkasından, tek sıradakilerin önünden geçer
                let env = smooth01(min(d.x - s.x0, s.x1 - d.x) / Course.slalomPad)
                depth = env * cos(.pi * (d.x - p0) / Course.poleGap)
            }
        }
        d.lift += (lift - d.lift) * min(1, dt * 18)
        if lift == 0 && d.lift < 0.3 { d.lift = 0 }
        d.depth = depth
        d.y -= d.lift + d.depth * 5
        if let p = pitch { d.pitch += (p - d.pitch) * min(1, dt * 14) }
    }
}

// MARK: - Çizim

/// Bir ekranın parkur katmanları.
final class AgilityLayers {
    let back = CALayer()                   // köpeğin arkasında kalanlar
    let front = CALayer()                  // köpek parkurdayken önünde kalanlar
    var course: Int?                       // çizili parkurun kimliği
    var plank: CALayer?
    var angle: CGFloat = .nan

    func install(in content: CALayer, below toysBack: CALayer, front toysFront: CALayer) {
        for l in [back, front] { l.frame = content.bounds }
        content.insertSublayer(back, below: toysBack)
        content.insertSublayer(front, below: toysFront)
    }

    func clear() {
        for l in (back.sublayers ?? []) + (front.sublayers ?? []) { l.removeFromSuperlayer() }
        course = nil
        plank = nil
        angle = .nan
    }
}

extension OverlayView {
    func updateAgility() {
        let A = agility
        for l in [A.back, A.front] where l.frame != content.bounds { l.frame = content.bounds }
        let c = part == .dog ? nil : snow.courses.first { cs in
            CGRect(x: cs.minX - origin.x, y: cs.y - 200 - origin.y, width: cs.maxX - cs.minX, height: 210).intersects(bounds)
        }
        if A.course != c?.id {
            A.clear()
            if let c { buildCourse(c) }
        }
        guard let c else { return }
        if let p = A.plank, let pv = c.pivot {
            let a = c.plankAngle
            if a != A.angle {
                A.angle = a
                // tahtanın üst kenarının ortası pivotta durur
                p.position = CGPoint(x: pv.x - sin(a) * Course.plankT / 2 - origin.x, y: pv.y + cos(a) * Course.plankT / 2 - origin.y)
                p.transform = CATransform3DMakeRotation(a, 0, 0, 1)
            }
        }
        // köpek parkurdayken öndeki parçalar köpeğin önünde, değilken arkasında
        let wantFront = snow.dog.map { $0.act == .agility } ?? false
        if let subs = content.sublayers, let di = subs.firstIndex(of: dogBox), let fi = subs.firstIndex(of: A.front) {
            if wantFront && fi < di { content.insertSublayer(A.front, above: dogBox) }
            if !wantFront && fi > di { content.insertSublayer(A.front, below: dogBox) }
        }
    }

    private func buildCourse(_ c: Course) {
        let A = agility
        A.course = c.id
        /// görseli alt kenarı zeminin `drop` pt altında olacak şekilde, x (global) soldan başlayarak koyar
        func add(_ img: CGImage, _ size: CGSize, x: CGFloat, drop: CGFloat, front: Bool) {
            let l = CALayer()
            l.contents = img
            l.frame = CGRect(x: x - origin.x, y: c.y + drop - size.height - origin.y, width: size.width, height: size.height)
            (front ? A.front : A.back).addSublayer(l)
        }
        for ob in c.items {
            switch ob.kind {
            case .hurdle:
                let s = AgilityArt.hurdleSize
                add(AgilityArt.hurdleBack, s, x: ob.mid - s.width / 2, drop: AgilityArt.foot, front: false)
                add(AgilityArt.hurdleFront, s, x: ob.mid - s.width / 2, drop: AgilityArt.foot, front: true)
            case .slalom:
                let rs = AgilityArt.railSize
                add(AgilityArt.rail, rs, x: ob.mid - rs.width / 2, drop: AgilityArt.foot, front: false)
                let ps = AgilityArt.poleSize
                for k in 0..<Course.poleCount {
                    guard let px = c.poleX(k) else { continue }
                    add(AgilityArt.pole, ps, x: px - ps.width / 2, drop: AgilityArt.foot, front: k % 2 == 0)
                }
            case .tunnel:
                let s = AgilityArt.tunnelSize
                add(AgilityArt.tunnelBack, s, x: ob.x0, drop: AgilityArt.foot, front: false)
                add(AgilityArt.tunnelFront, s, x: ob.x0, drop: AgilityArt.foot, front: true)
            case .seesaw:
                let bs = AgilityArt.standSize
                add(AgilityArt.stand, bs, x: ob.mid - bs.width / 2, drop: AgilityArt.foot, front: false)
                let p = CALayer()
                p.contents = AgilityArt.plank
                p.bounds = CGRect(origin: .zero, size: CGSize(width: Course.plankLen, height: Course.plankT))
                A.back.addSublayer(p)
                A.plank = p
            }
        }
    }
}

/// Engellerin çizimleri (tuvaller y yukarı; zemin çizgisi tuvalin altından `foot` pt yukarıda: gölgeye yer kalsın).
enum AgilityArt {
    static let foot: CGFloat = 4

    static func col(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(red: r, green: g, blue: b, alpha: a) }
    static let ink = col(0.06, 0.08, 0.16, 0.75)

    static func shadow(_ ctx: CGContext, x: CGFloat, w: CGFloat, h: CGFloat = 6, alpha: CGFloat = 0.32) {
        ctx.saveGState()
        let g = CGGradient(colorsSpace: rgb, colors: [col(0, 0, 0, alpha), col(0, 0, 0, 0)] as CFArray, locations: [0, 1])!
        ctx.translateBy(x: x + w / 2, y: foot)
        ctx.scaleBy(x: w / 2, y: h / 2)
        ctx.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        ctx.restoreGState()
    }

    /// Silindir gibi parlayan dikey çubuk (soldan sağa gölge–parıltı–gölge).
    static func shadeRod(_ ctx: CGContext, _ r: CGRect) {
        let g = CGGradient(colorsSpace: rgb, colors: [col(0, 0, 0, 0.32), col(1, 1, 1, 0.45), col(1, 1, 1, 0.05), col(0, 0, 0, 0.38)] as CFArray,
                           locations: [0, 0.32, 0.55, 1])!
        ctx.saveGState(); ctx.clip(to: r)
        ctx.drawLinearGradient(g, start: CGPoint(x: r.minX, y: 0), end: CGPoint(x: r.maxX, y: 0), options: [])
        ctx.restoreGState()
    }

    /// Çizgili direk: alttan üste `band` pt'lik iki renkli halkalar.
    static func stripedPost(_ ctx: CGContext, x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat, band: CGFloat,
                            _ a: CGColor, _ b: CGColor) {
        let r = CGRect(x: x - w / 2, y: y, width: w, height: h)
        var k = 0
        var yy = y
        while yy < y + h {
            ctx.setFillColor(k % 2 == 0 ? a : b)
            ctx.fill(CGRect(x: r.minX, y: yy, width: w, height: min(band, y + h - yy)))
            yy += band; k += 1
        }
        shadeRod(ctx, r)
        ctx.setFillColor(col(1, 1, 1, 1))
        ctx.fillEllipse(in: CGRect(x: r.minX, y: r.maxY - w * 0.35, width: w, height: w * 0.7))
        ctx.setStrokeColor(ink); ctx.setLineWidth(0.6)
        ctx.stroke(r)
    }

    // MARK: Slalom

    static let poleSize = CGSize(width: 12, height: Course.poleH + foot + 3)
    static let pole: CGImage = Toy.draw(poleSize) { ctx in
        shadow(ctx, x: 0, w: 12, h: 4)
        stripedPost(ctx, x: 6, y: foot, w: 4.6, h: Course.poleH, band: 14,
                    col(0.97, 0.97, 0.95), col(0.86, 0.13, 0.15))
        // direği raya tutturan kelepçe
        ctx.setFillColor(col(0.22, 0.24, 0.28)); ctx.fill(CGRect(x: 2.5, y: foot - 0.5, width: 7, height: 4))
    }

    static let railSize = CGSize(width: CGFloat(Course.poleCount - 1) * Course.poleGap + 30, height: 12)
    static let rail: CGImage = Toy.draw(railSize) { ctx in
        let w = railSize.width
        shadow(ctx, x: 0, w: w, h: 7, alpha: 0.28)
        let r = CGRect(x: 3, y: foot - 1, width: w - 6, height: 4)
        let g = CGGradient(colorsSpace: rgb, colors: [col(0.62, 0.66, 0.72), col(0.30, 0.33, 0.38)] as CFArray, locations: [0, 1])!
        ctx.saveGState(); ctx.addPath(CGPath(roundedRect: r, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)); ctx.clip()
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: r.maxY), end: CGPoint(x: 0, y: r.minY), options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(ink); ctx.setLineWidth(0.6)
        ctx.addPath(CGPath(roundedRect: r, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil)); ctx.strokePath()
        // uçlardaki ayaklar
        for x in [CGFloat(3), w - 11] {
            ctx.setFillColor(col(0.25, 0.27, 0.31)); ctx.fill(CGRect(x: x, y: foot - 1.5, width: 8, height: 2))
        }
    }

    // MARK: Tünel

    static let tunnelSize = CGSize(width: Course.tunnelLen, height: Course.tunnelH + foot + 6)
    static var tunnelBody: CGRect {
        CGRect(x: Course.tunnelEnd, y: foot, width: Course.tunnelLen - Course.tunnelEnd * 2, height: Course.tunnelH)
    }
    static func mouth(_ left: Bool) -> CGRect {
        let e = Course.tunnelEnd
        return CGRect(x: left ? 0 : Course.tunnelLen - e * 2, y: foot - 1, width: e * 2, height: Course.tunnelH + 2)
    }
    static let rimC = col(0.99, 0.78, 0.13)

    /// Arkada: zemindeki gölge ve tünelin karanlık ağızları.
    static let tunnelBack: CGImage = Toy.draw(tunnelSize) { ctx in
        shadow(ctx, x: -4, w: Course.tunnelLen + 8, h: 10, alpha: 0.4)
        for left in [true, false] {
            let m = mouth(left).insetBy(dx: 1, dy: 2)
            ctx.saveGState()
            ctx.addEllipse(in: m); ctx.clip()
            let g = CGGradient(colorsSpace: rgb, colors: [col(0.01, 0.02, 0.06), col(0.09, 0.13, 0.30)] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(g, startCenter: CGPoint(x: m.midX + (left ? 4 : -4), y: m.midY), startRadius: 0,
                                   endCenter: CGPoint(x: m.midX, y: m.midY), endRadius: m.height / 2, options: [.drawsAfterEndLocation])
            ctx.restoreGState()
        }
    }

    /// Önde: halkalı kumaş gövde, kum torbaları ve ağızların sarı çemberleri.
    static let tunnelFront: CGImage = Toy.draw(tunnelSize) { ctx in
        let body = tunnelBody
        let H = Course.tunnelH
        ctx.saveGState()
        ctx.clip(to: body)
        // silindir gölgelemesi: altı koyu, üst üçte birde parlak
        let g = CGGradient(colorsSpace: rgb, colors: [col(0.04, 0.14, 0.42), col(0.10, 0.34, 0.78), col(0.36, 0.62, 0.98),
                                                      col(0.20, 0.46, 0.88), col(0.08, 0.26, 0.62)] as CFArray,
                           locations: [0, 0.38, 0.68, 0.86, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: body.minY), end: CGPoint(x: 0, y: body.maxY), options: [])
        // kumaşın halkalar arasında hafifçe şişmesi ve halkalar
        let step: CGFloat = 11
        var x = body.minX + 3
        var k = 0
        while x < body.maxX {
            if k % 2 == 0 { ctx.setFillColor(col(1, 1, 1, 0.05)); ctx.fill(CGRect(x: x, y: body.minY, width: step, height: H)) }
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x, y: body.minY))
            p.addQuadCurve(to: CGPoint(x: x, y: body.maxY), control: CGPoint(x: x + 3.5, y: body.midY))
            ctx.addPath(p); ctx.setStrokeColor(col(0.02, 0.07, 0.22, 0.55)); ctx.setLineWidth(1.6); ctx.strokePath()
            ctx.translateBy(x: 1.4, y: 0)
            ctx.addPath(p); ctx.setStrokeColor(col(0.75, 0.88, 1, 0.28)); ctx.setLineWidth(0.8); ctx.strokePath()
            ctx.translateBy(x: -1.4, y: 0)
            x += step; k += 1
        }
        ctx.restoreGState()
        // üst ve alt kenar
        ctx.setStrokeColor(col(0.02, 0.06, 0.20, 0.7)); ctx.setLineWidth(1)
        ctx.move(to: CGPoint(x: body.minX, y: body.maxY - 0.5)); ctx.addLine(to: CGPoint(x: body.maxX, y: body.maxY - 0.5))
        ctx.move(to: CGPoint(x: body.minX, y: body.minY + 0.5)); ctx.addLine(to: CGPoint(x: body.maxX, y: body.minY + 0.5))
        ctx.strokePath()
        // kum torbaları (tüneli yerinde tutar): kayışla tepeden aşırılmış, iki yana sarkan heybe
        for cx in [body.minX + body.width * 0.27, body.minX + body.width * 0.73] {
            let top = body.maxY
            // tepeden aşan kayış ve öbür yandaki torbanın görünen sırtı
            ctx.setFillColor(col(0.62, 0.45, 0.28)); ctx.fillEllipse(in: CGRect(x: cx - 9, y: top - 2.5, width: 18, height: 5))
            ctx.setFillColor(col(0.80, 0.62, 0.40)); ctx.fill(CGRect(x: cx - 3, y: top - 16, width: 6, height: 17.5))
            ctx.setStrokeColor(col(0.30, 0.18, 0.08, 0.7)); ctx.setLineWidth(0.6); ctx.stroke(CGRect(x: cx - 3, y: top - 16, width: 6, height: 17.5))
            // bu yandaki torba
            let bag = CGPath(roundedRect: CGRect(x: cx - 11, y: top - 36, width: 22, height: 22), cornerWidth: 7, cornerHeight: 7, transform: nil)
            ctx.saveGState()
            ctx.addPath(bag); ctx.clip()
            let bg = CGGradient(colorsSpace: rgb, colors: [col(0.40, 0.12, 0.07), col(0.80, 0.31, 0.16), col(0.48, 0.15, 0.09)] as CFArray,
                                locations: [0, 0.42, 1])!
            ctx.drawLinearGradient(bg, start: CGPoint(x: cx - 11, y: top - 36), end: CGPoint(x: cx + 11, y: top - 14), options: [])
            ctx.restoreGState()
            ctx.addPath(bag); ctx.setStrokeColor(col(0.22, 0.06, 0.03, 0.85)); ctx.setLineWidth(0.8); ctx.strokePath()
            ctx.setStrokeColor(col(1, 0.85, 0.7, 0.45)); ctx.setLineWidth(0.7)
            ctx.setLineDash(phase: 0, lengths: [1.6, 1.4])
            ctx.addPath(CGPath(roundedRect: CGRect(x: cx - 8.5, y: top - 33.5, width: 17, height: 17), cornerWidth: 5, cornerHeight: 5, transform: nil))
            ctx.strokePath()
            ctx.setLineDash(phase: 0, lengths: [])
            ctx.setFillColor(col(0.80, 0.62, 0.40)); ctx.fill(CGRect(x: cx - 3, y: top - 16.5, width: 6, height: 3))
        }
        // ağızlardaki sarı çemberler
        for left in [true, false] {
            let m = mouth(left)
            ctx.setStrokeColor(col(0.35, 0.22, 0.02, 0.85)); ctx.setLineWidth(5.2); ctx.strokeEllipse(in: m)
            ctx.setStrokeColor(rimC); ctx.setLineWidth(3.6); ctx.strokeEllipse(in: m)
            ctx.setStrokeColor(col(1, 0.95, 0.7, 0.8)); ctx.setLineWidth(1)
            ctx.saveGState()
            ctx.translateBy(x: m.midX, y: m.midY); ctx.scaleBy(x: m.width / 2, y: m.height / 2)
            ctx.addArc(center: .zero, radius: 1, startAngle: 0.5, endAngle: 1.9, clockwise: false)
            ctx.restoreGState()
            ctx.strokePath()
        }
    }

    // MARK: Atlama engeli

    /// Eğik izdüşüm: derinlik ekseni sağa-yukarı. Öndeki direk ve kanadı solda-aşağıda (köpeğin önünde), arkadaki
    /// direk ve kanadı sağda-yukarıda; çıta iki direğin arasında çapraz durur.
    static let hurdleSize = CGSize(width: Course.hurdleW, height: 96)
    static let hurdleDepth = CGVector(dx: 16, dy: 12)
    static let postH: CGFloat = 56, postW: CGFloat = 5.5
    static var frontPost: CGPoint { CGPoint(x: Course.hurdleW / 2 - hurdleDepth.dx / 2, y: foot + 6) }
    static var backPost: CGPoint { CGPoint(x: frontPost.x + hurdleDepth.dx, y: frontPost.y + hurdleDepth.dy) }

    static func post(_ ctx: CGContext, _ p: CGPoint, h: CGFloat, cup: Bool) {
        ctx.setFillColor(col(0.20, 0.22, 0.27))
        ctx.fill(CGRect(x: p.x - 7, y: p.y - 1.5, width: 14, height: 3))
        stripedPost(ctx, x: p.x, y: p.y, w: postW, h: h, band: 9, col(0.97, 0.97, 0.95), col(0.12, 0.38, 0.86))
        if cup {
            // çıtayı tutan kap
            ctx.setFillColor(col(0.15, 0.16, 0.20))
            ctx.fill(CGRect(x: p.x - postW / 2 - 1, y: p.y + Course.barH - 3, width: postW + 2, height: 3.5))
        }
    }

    /// Kanat: direkten derinlik ekseni boyunca (`side` -1 öne, +1 arkaya) uzanan beyaz parmaklık.
    static func wing(_ ctx: CGContext, _ p: CGPoint, side: CGFloat) {
        let d = hurdleDepth, k: CGFloat = 1.05
        let q = CGPoint(x: p.x + side * d.dx * k, y: p.y + side * d.dy * k)
        let hTop: CGFloat = 46
        // parmaklığın panosu: hafif saydam mavi dolgu, üç beyaz tahta
        let panel = CGMutablePath()
        panel.move(to: CGPoint(x: p.x, y: p.y + 4)); panel.addLine(to: CGPoint(x: q.x, y: q.y + 4))
        panel.addLine(to: CGPoint(x: q.x, y: q.y + hTop - 4)); panel.addLine(to: CGPoint(x: p.x, y: p.y + hTop + 2))
        panel.closeSubpath()
        ctx.addPath(panel); ctx.setFillColor(col(0.30, 0.55, 0.95, 0.28)); ctx.fillPath()
        ctx.setLineCap(.round)
        for t in [CGFloat(10), 24, 38] {
            let a = CGPoint(x: p.x, y: p.y + t), b = CGPoint(x: q.x, y: q.y + t * 0.9)
            ctx.setStrokeColor(ink); ctx.setLineWidth(3.6); ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
            ctx.setStrokeColor(col(0.97, 0.97, 0.95)); ctx.setLineWidth(2.4); ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
        }
        post(ctx, q, h: hTop, cup: false)
    }

    static let hurdleBack: CGImage = Toy.draw(hurdleSize) { ctx in
        shadow(ctx, x: 4, w: Course.hurdleW - 8, h: 12, alpha: 0.3)
        wing(ctx, backPost, side: 1)
        post(ctx, backPost, h: postH, cup: true)
        // çıta: kırmızı-sarı çizgili, öndeki direkten arkadakine
        let a = CGPoint(x: frontPost.x, y: frontPost.y + Course.barH), b = CGPoint(x: backPost.x, y: backPost.y + Course.barH)
        ctx.setLineCap(.butt)
        ctx.setStrokeColor(ink); ctx.setLineWidth(6)
        ctx.move(to: a); ctx.addLine(to: b); ctx.strokePath()
        for k in 0..<4 {
            let t0 = CGFloat(k) / 4, t1 = CGFloat(k + 1) / 4
            ctx.setStrokeColor(k % 2 == 0 ? col(0.90, 0.16, 0.16) : col(1, 0.82, 0.16)); ctx.setLineWidth(4.6)
            ctx.move(to: CGPoint(x: a.x + (b.x - a.x) * t0, y: a.y + (b.y - a.y) * t0))
            ctx.addLine(to: CGPoint(x: a.x + (b.x - a.x) * t1, y: a.y + (b.y - a.y) * t1)); ctx.strokePath()
        }
        ctx.setStrokeColor(col(1, 1, 1, 0.45)); ctx.setLineWidth(1)
        ctx.move(to: CGPoint(x: a.x, y: a.y + 1.4)); ctx.addLine(to: CGPoint(x: b.x, y: b.y + 1.4)); ctx.strokePath()
    }

    static let hurdleFront: CGImage = Toy.draw(hurdleSize) { ctx in
        wing(ctx, frontPost, side: -1)
        post(ctx, frontPost, h: postH, cup: true)
    }

    // MARK: Tahterevalli

    static let standSize = CGSize(width: 46, height: Course.pivotH + foot + 4)
    static let stand: CGImage = Toy.draw(standSize) { ctx in
        let cx = standSize.width / 2, top = foot + Course.pivotH - Course.plankT * 0.2
        shadow(ctx, x: 0, w: standSize.width, h: 6)
        let legs = CGMutablePath()
        legs.move(to: CGPoint(x: cx - 18, y: foot)); legs.addLine(to: CGPoint(x: cx, y: top))
        legs.addLine(to: CGPoint(x: cx + 18, y: foot))
        legs.move(to: CGPoint(x: cx - 10, y: foot + 9)); legs.addLine(to: CGPoint(x: cx + 10, y: foot + 9))
        ctx.addPath(legs); ctx.setStrokeColor(col(0.10, 0.12, 0.18)); ctx.setLineWidth(5.4); ctx.strokePath()
        ctx.addPath(legs); ctx.setStrokeColor(col(0.42, 0.47, 0.56)); ctx.setLineWidth(3.6); ctx.strokePath()
        ctx.setFillColor(col(0.25, 0.27, 0.31))
        for x in [cx - 22, cx + 14] { ctx.fill(CGRect(x: x, y: foot - 1.5, width: 8, height: 2.5)) }
        ctx.setFillColor(col(0.12, 0.13, 0.17)); ctx.fillEllipse(in: CGRect(x: cx - 4.5, y: top - 4.5, width: 9, height: 9))
        ctx.setFillColor(col(0.70, 0.74, 0.80)); ctx.fillEllipse(in: CGRect(x: cx - 2, y: top - 2, width: 4, height: 4))
    }

    /// Tahta: ortası mavi, uçlarında sarı temas bölgeleri, üstünde kaymaz çıtalar.
    static let plank: CGImage = Toy.draw(CGSize(width: Course.plankLen, height: Course.plankT)) { ctx in
        let L = Course.plankLen, T = Course.plankT
        let zone = L * 0.24
        ctx.setFillColor(col(0.98, 0.78, 0.14)); ctx.fill(CGRect(x: 0, y: 0, width: L, height: T))
        ctx.setFillColor(col(0.13, 0.40, 0.84)); ctx.fill(CGRect(x: zone, y: 0, width: L - zone * 2, height: T))
        let g = CGGradient(colorsSpace: rgb, colors: [col(1, 1, 1, 0.45), col(1, 1, 1, 0), col(0, 0, 0, 0.35)] as CFArray,
                           locations: [0, 0.35, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: T), end: CGPoint(x: 0, y: 0), options: [])
        ctx.setFillColor(col(0, 0, 0, 0.22))
        var x: CGFloat = 6
        while x < L - 4 { ctx.fill(CGRect(x: x, y: T - 1.6, width: 1.2, height: 1.6)); x += 8 }
        ctx.setStrokeColor(ink); ctx.setLineWidth(0.7); ctx.stroke(CGRect(x: 0.35, y: 0.35, width: L - 0.7, height: T - 0.7))
    }
}
