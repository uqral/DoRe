// DoRe — Cavalier King Charles köpeği (Blenheim): ekranın rastgele yerlerinden çıkar, pencerelerin
// üstünde ve ekranın altında koşar, kameraya bakıp gülümser, oyun daveti yapar, kar kazar, top getirir.

import AppKit

enum Surface: Equatable { case window(CGWindowID), floor(Int) }

enum DogAct { case run, walk, sit, bow, dig, hop, spin, fetch, carry, leave, home, enter, inside, peek, lie, play }

/// Ekranın alt kenarı boyunca uzanan "zemin" (Quartz, y = zeminin çizgisi).
struct Floor { var minX: CGFloat; var maxX: CGFloat; var y: CGFloat }

/// Bir yüzeyin o anki geometrisi.
struct Ground {
    var x0: CGFloat, w: CGFloat, y: CGFloat
    var cap: SnowCap?
    var win: Win?
    var index: Int
}

final class Dog {
    var surface: Surface?                    // nil: havada
    var home: CGWindowID = 0                 // arkasında kalınan pencere (gizleme maskesi için)
    var x: CGFloat, y: CGFloat               // ayakların değdiği nokta (Quartz global)
    var relX: CGFloat = 0                    // yüzeyin soluna göre konum
    var vx: CGFloat = 0, vy: CGFloat = 0
    var dir: CGFloat                         // +1 sağa, -1 sola
    var act: DogAct = .run
    var actT: CGFloat = 0, actDur: CGFloat = 6
    var target: CGFloat = 0
    var speed: CGFloat = 280
    var gait: CGFloat = 0
    var sink: CGFloat = 0.35                 // patilerin kara gömülme oranı
    var alpha: CGFloat = 0
    var fading = false
    var leaving = false
    var age: CGFloat = 0
    var life: CGFloat = rnd(24, 40)
    var air: CGFloat = 0
    var pitch: CGFloat = 0
    var kickAcc: CGFloat = 0, kickNeed: CGFloat = 20
    var burst = false                        // karın içinden çıkarken kar fışkırttı mı
    var frame = 0
    var faceCam = false                      // kameraya bakıyor (ayna çevrilmez)
    var hasBall = false
    var greet = false                        // indiğinde önce oturup kameraya gülümsesin
    var blinkIn: CGFloat = rnd(0.8, 2.2), blinkLeft: CGFloat = 0
    var tongue = true, tilt = false
    var spinFlip: CGFloat = 0
    var inKennel = false                     // kulübenin ön duvarının arkasında (kapıdan görünür)
    var playLeft = 0
    var zIn: CGFloat = 0
    var petLeft: CGFloat = 0                 // seviliyor: gözler mutlulukla kapalı, dil dışarıda
    var heartAcc: CGFloat = 0
    init(x: CGFloat, y: CGFloat, dir: CGFloat) { self.x = x; self.y = y; self.dir = dir }
}

extension Snow {
    func capHeight(_ cap: SnowCap, at rel: CGFloat) -> CGFloat {
        let n = cap.heights.count
        let c = clamp(Int(rel / colW), 0, n - 1)
        var s: Float = 0, k: Float = 0
        for j in max(0, c - 3)...min(n - 1, c + 3) { s += cap.heights[j]; k += 1 }
        return CGFloat(s / k)
    }

    func ground(_ s: Surface) -> Ground? {
        switch s {
        case .window(let id):
            guard let i = wins.firstIndex(where: { $0.id == id }), wins[i].target else { return nil }
            let w = wins[i]
            return Ground(x0: w.frame.minX, w: w.frame.width, y: w.frame.minY, cap: caps[id], win: w, index: i)
        case .floor(let i):
            guard i < floors.count else { return nil }
            let f = floors[i]
            return Ground(x0: f.minX, w: f.maxX - f.minX, y: f.y, cap: nil, win: nil, index: i)
        }
    }

    func groundY(_ g: Ground, _ rel: CGFloat, sink: CGFloat) -> CGFloat {
        guard let cap = g.cap else { return g.y }
        return g.y - capHeight(cap, at: rel) * sink
    }

    /// Aşağı inen bir noktanın (prevY → y) değdiği ilk yüzey: önce pencereler (önden arkaya), sonra zemin.
    func surfaceHit(x: CGFloat, prevY: CGFloat, y: CGFloat, sink: CGFloat,
                    allow: (Win) -> Bool = { _ in true }) -> (Surface, CGFloat)? {
        for i in wins.indices {
            let w = wins[i]
            guard w.target, x >= w.frame.minX + 8, x < w.frame.maxX - 8, allow(w), let cap = caps[w.id] else { continue }
            let s = w.frame.minY - capHeight(cap, at: x - w.frame.minX) * sink
            guard prevY <= s + 2, y >= s else { continue }
            if covered(CGPoint(x: x, y: s - 2), before: i) { continue }
            return (.window(w.id), s)
        }
        for (i, f) in floors.enumerated() where x >= f.minX && x < f.maxX && prevY <= f.y + 2 && y >= f.y {
            return (.floor(i), f.y)
        }
        return nil
    }

    // MARK: Geliş

    /// Köpeği ekranın rastgele bir yerinden getirir. Girişler:
    /// 0 pencerenin arkasından karı yararak fırlar · 1 yandan pencereye zıplar · 2 yukarıdan pencereye düşer ·
    /// 3 ekranın kenarından koşarak gelir · 4 kenardan süzülüp oturur, kameraya gülümser · 5 ekranın altından zıplar.
    @discardableResult
    func startDog(force: Bool, preferWin: CGWindowID? = nil, entrance: Int? = nil) -> Bool {
        var winPick: Int?
        if !lockMode {
            var cands: [(Int, CGFloat)] = []
            for (i, w) in wins.enumerated() where w.target && w.frame.width >= 240 {
                if let p = preferWin, w.id != p { continue }
                guard let cap = caps[w.id], exposure(i) > 0.55 else { continue }
                let avg = CGFloat(cap.area) / w.frame.width
                if !force && avg < 3 { continue }
                cands.append((i, avg + 1))
            }
            if !cands.isEmpty {
                var pick = rnd(0, cands.reduce(0) { $0 + $1.1 })
                winPick = cands[0].0
                for c in cands { if pick <= c.1 { winPick = c.0; break }; pick -= c.1 }
            }
        }
        var options: [(Int, CGFloat)] = []
        if winPick != nil { options += [(0, 30), (1, 20), (2, 10)] }
        if !floors.isEmpty && preferWin == nil { options += [(3, 14), (4, 14), (5, 12)] }
        if let e = entrance { options = options.filter { $0.0 == e } }
        guard !options.isEmpty else { return false }
        var r = rnd(0, options.reduce(0) { $0 + $1.1 })
        var kind = options[0].0
        for o in options { if r <= o.1 { kind = o.0; break }; r -= o.1 }

        let d: Dog
        switch kind {
        case 0, 1, 2:
            let w = wins[winPick!], f = w.frame
            guard let cap = caps[w.id] else { return false }
            if kind == 0 {
                // pencerenin arkasından fırlar (alt kısmı pencerenin arkasında gizli)
                let rel = rnd(70, f.width - 70)
                d = Dog(x: f.minX + rel, y: f.minY + 62, dir: Bool.random() ? 1 : -1)
                d.home = w.id
                d.vx = d.dir * 70
                d.vy = -sqrt(2 * gravity * (62 + capHeight(cap, at: rel) + 34))
                d.alpha = 1
            } else if kind == 1 {
                let fromLeft = Bool.random()
                let sx = fromLeft ? f.minX - 46 : f.maxX + 46
                let landRel = fromLeft ? rnd(50, 110) : f.width - rnd(50, 110)
                d = Dog(x: sx, y: f.minY + 26, dir: fromLeft ? 1 : -1)
                leap(d, toX: f.minX + landRel, toY: f.minY - capHeight(cap, at: landRel) * 0.35, T: 0.5)
                d.burst = true
            } else {
                // yukarıdan pat diye düşer
                d = Dog(x: f.minX + rnd(80, f.width - 80), y: desktop.minY - 70, dir: Bool.random() ? 1 : -1)
                d.vy = 150
                d.alpha = 1
                d.burst = true
            }
            d.greet = Double.random(in: 0...1) < 0.55
        default:
            let i = pickFloor()
            let fl = floors[i], w = fl.maxX - fl.minX
            let leftOuter = fl.minX <= desktop.minX + 1, rightOuter = fl.maxX >= desktop.maxX - 1
            let fromLeft = leftOuter && rightOuter ? Bool.random() : (leftOuter || !rightOuter)
            if kind == 5 {
                // ekranın altından zıplar
                let rel = rnd(min(120, w / 3), max(w / 3, w - 120))
                d = Dog(x: fl.minX + rel, y: fl.y + 75, dir: Bool.random() ? 1 : -1)
                d.vx = d.dir * rnd(40, 120)
                d.vy = -sqrt(2 * gravity * (75 + rnd(110, 190)))
                d.alpha = 1
                d.burst = true
                d.greet = Double.random(in: 0...1) < 0.5
            } else {
                d = Dog(x: 0, y: fl.y, dir: fromLeft ? 1 : -1)
                d.surface = .floor(i)
                d.relX = fromLeft ? -45 : w + 45
                d.x = fl.minX + d.relX
                d.alpha = 1
                if kind == 3 {
                    setAct(d, .run)
                    d.target = fromLeft ? rnd(min(160, w / 2), w * 0.75) : rnd(w * 0.25, max(w / 2, w - 160))
                } else {
                    setAct(d, .walk)
                    d.target = fromLeft ? rnd(55, 90) : w - rnd(55, 90)
                    d.greet = true
                }
            }
        }
        dog = d
        return true
    }

    func pickFloor() -> Int {
        var r = rnd(0, floors.reduce(0) { $0 + ($1.maxX - $1.minX) })
        for (i, f) in floors.enumerated() { if r <= f.maxX - f.minX { return i }; r -= f.maxX - f.minX }
        return 0
    }

    func leap(_ d: Dog, toX: CGFloat, toY: CGFloat, T: CGFloat) {
        d.surface = nil
        d.air = 0
        d.vx = (toX - d.x) / T
        d.vy = (toY - d.y - 0.5 * gravity * T * T) / T
        if abs(d.vx) > 1 { d.dir = sgn(d.vx) }
    }

    // MARK: Davranış seçimi

    func setAct(_ d: Dog, _ a: DogAct) {
        d.act = a
        d.actT = 0
        d.faceCam = false
        let g = d.surface.flatMap { ground($0) }
        let w = g?.w ?? 600
        func far() -> CGFloat {
            let lo: CGFloat = 30, hi = max(lo + 1, w - 30)
            for _ in 0..<5 { let t = rnd(lo, hi); if abs(t - d.relX) > 90 { return t } }
            return rnd(lo, hi)
        }
        switch a {
        case .run:
            d.target = far(); d.speed = rnd(240, 360); d.actDur = 9
        case .walk:
            d.target = clamp(d.relX + (Bool.random() ? 1 : -1) * rnd(60, 180), 30, max(31, w - 30))
            d.speed = rnd(70, 95); d.actDur = 7
        case .sit:
            d.faceCam = true
            d.actDur = d.hasBall ? 1.6 : rnd(2.2, 4.2)
            d.tilt = Double.random(in: 0...1) < 0.4
            d.tongue = true
        case .bow:
            d.actDur = rnd(1.0, 1.8)
        case .dig:
            d.actDur = rnd(1.4, 2.4)
        case .hop:
            // yerinde zıplar, havada döner
            d.surface = nil
            d.air = 0
            d.vx = d.dir * rnd(0, 50)
            d.vy = -rnd(320, 430)
            d.spinFlip = Bool.random() ? 1 : 0
        case .spin:
            d.actDur = rnd(1.0, 1.5); d.speed = 0
        case .fetch:
            d.speed = 420; d.actDur = 12
        case .carry:
            d.speed = 250; d.actDur = 7
        case .leave:
            d.speed = 330; d.actDur = 30
            d.target = d.relX < w / 2 ? -80 : w + 80
        case .home:
            d.target = (kennel?.x ?? 0) - (g?.x0 ?? 0)
            d.speed = Bool.random() ? rnd(80, 95) : rnd(240, 300); d.actDur = 25
        case .enter:
            d.actDur = 0.55; d.inKennel = true
        case .inside:
            d.actDur = rnd(18, 45); d.alpha = 0; d.inKennel = true; d.zIn = 0.6
        case .peek:
            d.actDur = rnd(1.8, 3.0); d.faceCam = true; d.inKennel = true
            d.tilt = Double.random(in: 0...1) < 0.5; d.tongue = true
            if let k = kennel, let g { d.relX = k.x - g.x0 }
        case .lie:
            d.actDur = rnd(9, 20); d.zIn = 1
        case .play:
            d.actDur = 14; d.speed = rnd(300, 380); d.playLeft = Int.random(in: 2...4)
        }
    }

    func nextAct(_ d: Dog) {
        if d.hasBall { setAct(d, .carry); return }
        if let b = ball, b.fresh, b.free { setAct(d, .fetch); return }
        if d.greet { d.greet = false; setAct(d, .sit); return }
        if d.age > d.life { setAct(d, kennel != nil ? .home : .leave); return }
        var opts: [(DogAct, CGFloat)] = [(.run, 26), (.walk, 14), (.sit, 20), (.bow, 9), (.hop, 7), (.spin, 6)]
        if kennel != nil {
            opts.append((.lie, 7))
            if let b = ball, b.free, b.surface == d.surface || b.surface == nil { opts.append((.play, 22)) }
        }
        if let s = d.surface, let g = ground(s), let cap = g.cap, capHeight(cap, at: d.relX + d.dir * 12) > 6 {
            opts.append((.dig, 18))
        }
        if d.act == .sit { opts.removeAll { $0.0 == .sit } }
        var r = rnd(0, opts.reduce(0) { $0 + $1.1 })
        for o in opts { if r <= o.1 { setAct(d, o.0); return }; r -= o.1 }
        setAct(d, .run)
    }

    // MARK: Adım

    func updateDog(_ dt: CGFloat) {
        guard let d = dog else {
            if kennel != nil {
                if time >= nextDog { spawnHomeDog(sleeping: true) }
                return
            }
            if autoDog && time >= nextDog {
                let ok = startDog(force: false)
                nextDog = time + (ok ? (lockMode ? Double.random(in: 20...45) : Double.random(in: 40...90)) : 10)
            }
            return
        }
        d.age += dt
        if d.fading {
            d.alpha -= dt * 2.5
            if d.alpha <= 0 {
                if d.hasBall, let b = ball { b.inMouth = false; b.fading = true }
                dog = nil
                if kennel != nil { nextDog = time + 4 }
                return
            }
        } else if d.alpha < 1 && d.act != .enter && d.act != .inside {
            d.alpha = min(1, d.alpha + dt * 7)
        }
        if d.surface != nil { grounded(d, dt) } else { airborne(d, dt) }

        if d.petLeft > 0 { d.petLeft -= dt }
        // göz kırpma
        if d.blinkLeft > 0 { d.blinkLeft -= dt } else {
            d.blinkIn -= dt
            if d.blinkIn <= 0 { d.blinkLeft = 0.13; d.blinkIn = rnd(1.2, 3.2) }
        }
        d.frame = frameFor(d)
    }

    func grounded(_ d: Dog, _ dt: CGFloat) {
        guard let s = d.surface, let g = ground(s) else {
            d.surface = nil; d.leaving = true; d.vx = d.dir * d.speed * 0.5; d.vy = -150
            return
        }
        if let cap = g.cap, cap.agitation > 8000 || abs(cap.slideV) > 250 {     // pencere sallanınca ürküp atlar
            dropBall(d)
            d.surface = nil; d.leaving = true; d.air = 0
            d.vx = d.dir * 260 + cap.velocity.dx * 0.6
            d.vy = -520 + min(0, cap.velocity.dy) * 0.5
            return
        }
        // top atıldıysa her şeyi bırakıp peşinden koşar
        if !d.leaving, !d.hasBall, ![.fetch, .enter, .inside, .peek].contains(d.act), let b = ball, b.fresh, b.free {
            setAct(d, .fetch)
        }
        d.actT += dt
        var sinkTo: CGFloat = 0.35
        var move: CGFloat = 0               // bu karede yatay hız
        let w = g.w

        switch d.act {
        case .run, .walk, .carry, .leave, .home:
            var t = d.target
            if d.act == .carry { t = clamp(mouse.x - g.x0, 30, max(31, w - 30)) }
            if d.act != .leave { t = clamp(t, 24, max(25, w - 24)) }
            let dx = t - d.relX
            if abs(dx) < 5 || d.actT > d.actDur {
                if d.act == .carry { setAct(d, .sit) }
                else if d.act == .home { setAct(d, .enter) }
                else if d.act == .leave { d.fading = true }
                else { nextAct(d) }
            } else {
                d.dir = sgn(dx)
                move = d.dir * min(d.speed, abs(dx) / dt)
            }
            if d.act == .walk { sinkTo = 0.45 }
            // pencerenin kenarına gelince atlayarak ayrılır
            if d.act == .leave, g.cap != nil, d.dir > 0 ? d.relX > w - 22 : d.relX < 22 {
                d.surface = nil; d.leaving = true; d.air = 0
                d.vx = d.dir * d.speed * 1.05 + (g.cap?.velocity.dx ?? 0)
                d.vy = -430
                return
            }
            if d.act == .leave, g.cap == nil, d.relX < -50 || d.relX > w + 50 { d.fading = true }
        case .fetch:
            guard let b = ball, b.free else { nextAct(d); break }
            if b.surface == s {
                let t = clamp(b.x - g.x0, 10, w - 10)
                if abs(b.x - d.x) < 18 { pickUp(d, b); break }
                d.dir = sgn(t - d.relX)
                move = d.dir * min(d.speed, abs(t - d.relX) / dt)
            } else if b.surface == nil {
                // havadaki topun altına koşar, yetişebilecekse zıplayıp havada yakalar
                let t = clamp(b.x - g.x0 + b.vx * 0.15, 24, w - 24)
                let up = d.y - b.y
                if abs(b.x - d.x) < 70, up > 30, up < 190, b.vy > -250 {
                    let T: CGFloat = 0.28
                    leap(d, toX: b.x + b.vx * T, toY: b.y + b.vy * T + 0.5 * gravity * T * T + 32, T: T)
                    d.dir = sgn(b.x - d.x) == 0 ? d.dir : sgn(b.x - d.x)
                    return
                }
                if abs(t - d.relX) > 3 { d.dir = sgn(t - d.relX); move = d.dir * min(d.speed, abs(t - d.relX) / dt) }
            } else if let bs = b.surface, let bg = ground(bs) {
                // top başka bir yüzeyde: oraya atlar
                let rel = clamp(b.x - bg.x0, 20, bg.w - 20)
                let tx = bg.x0 + rel, ty = groundY(bg, rel, sink: 0.35)
                let dist = hypot(tx - d.x, ty - d.y)
                // önce kenara doğru biraz koşar, sonra atlar
                d.dir = sgn(tx - d.x)
                if dist < 900 || g.cap == nil {
                    leap(d, toX: tx, toY: ty, T: clamp(dist / 650, 0.45, 0.95))
                    d.home = 0
                    return
                }
                move = d.dir * d.speed
            }
            if d.actT > d.actDur { b.fresh = false; nextAct(d) }
        case .sit:
            sinkTo = 0.75
            d.faceCam = true
            if Int(d.actT / 1.3) % 2 == 1 { d.tongue = false } else { d.tongue = true }
            if d.petLeft > 0 { d.tongue = true; d.actDur = max(d.actDur, d.actT + 0.9) }   // sevilirken kalkmaz
            if d.actT > d.actDur {
                if d.hasBall {
                    dropBall(d)
                    setAct(d, .bow)                 // topu bırakıp "hadi at!" der
                } else { nextAct(d) }
            }
        case .bow:
            sinkTo = 0.6
            if d.actT > d.actDur { nextAct(d) }
        case .dig:
            sinkTo = 0.55
            if let cap = g.cap { digSnow(d, cap, g, dt) }
            if d.actT > d.actDur { nextAct(d) }
        case .spin:
            // kendi kuyruğunu kovalar gibi döner
            if d.actT - d.spinFlip > 0.17 { d.spinFlip = d.actT; d.dir = -d.dir }
            d.gait = (d.gait + dt * 4.5).truncatingRemainder(dividingBy: 1)
            if d.actT > d.actDur { nextAct(d) }
        case .hop:
            nextAct(d)
        case .enter:
            // kapıdan içeri girer, karanlıkta kaybolur
            d.alpha = max(0, 1 - d.actT / d.actDur)
            d.gait = (d.gait + dt * 2).truncatingRemainder(dividingBy: 1)
            if d.actT > d.actDur { setAct(d, .inside) }
        case .inside:
            d.alpha = 0
            if let k = kennel { emitZ(d, at: CGPoint(x: k.x + 6, y: k.y - Kennel.doorTop + 12), dt) }
            if let b = ball, b.fresh, b.free { d.actDur = min(d.actDur, d.actT + 0.6) }   // top atılınca uyanır
            if d.actT > d.actDur { setAct(d, .peek) }
        case .peek:
            // kapıdan başını çıkarıp kameraya bakar
            sinkTo = 0
            d.faceCam = true
            if d.petLeft > 0 { d.actDur = max(d.actDur, d.actT + 0.9) }
            if d.actT > d.actDur {
                d.inKennel = false
                d.age = 0
                d.life = rnd(35, 70)
                nextAct(d)
            }
        case .lie:
            sinkTo = 0
            emitZ(d, at: CGPoint(x: d.x + d.dir * 22, y: d.y - 30), dt)
            if d.actT > d.actDur { setAct(d, .bow) }         // uyanınca gerinir
        case .play:
            // kimse atmasa da topla kendi kendine oynar: burnuyla iter, havaya atar, peşinden koşar
            guard let b = ball, b.free, !b.fresh else { nextAct(d); break }
            if b.surface == s {
                if abs(b.x - d.x) < 18 {
                    d.playLeft -= 1
                    b.surface = nil
                    if Bool.random() {
                        b.vx = d.dir * rnd(170, 400); b.vy = -rnd(90, 260)
                    } else {
                        b.vx = d.dir * rnd(30, 120); b.vy = -rnd(380, 540)
                    }
                    if d.playLeft <= 0 { setAct(d, .bow); break }
                } else {
                    let t = clamp(b.x - g.x0, 10, w - 10)
                    d.dir = sgn(t - d.relX)
                    move = d.dir * min(d.speed, abs(t - d.relX) / dt)
                }
            } else if b.surface == nil {
                let t = clamp(b.x - g.x0, 24, w - 24)
                if abs(t - d.relX) > 3 { d.dir = sgn(t - d.relX); move = d.dir * min(d.speed, abs(t - d.relX) / dt) }
            } else { nextAct(d); break }
            if d.actT > d.actDur { nextAct(d) }
        }

        d.relX += move * dt
        if abs(move) > 1 {
            let rate: CGFloat = (d.act == .walk ? 42 : 60) * DogArt.scale     // büyük köpeğin adımı da uzun
            d.gait = (d.gait + dt * abs(move) / rate).truncatingRemainder(dividingBy: 1)
        }
        d.sink += (sinkTo - d.sink) * min(1, dt * 6)
        d.x = g.x0 + d.relX
        d.y = groundY(g, d.relX, sink: d.sink)
        if case .window(let id) = s { d.home = id } else { d.home = 0 }
        var target: CGFloat = 0
        if let cap = g.cap, !d.faceCam {
            let hf = capHeight(cap, at: d.relX + d.dir * 12), hb = capHeight(cap, at: d.relX - d.dir * 12)
            target = clamp(-atan((hf - hb) / 24), -0.35, 0.35)
        }
        d.pitch += (target - d.pitch) * min(1, dt * 12)
        if abs(move) > 200, let cap = g.cap, let win = g.win { kick(d, cap, win, dt) }
    }

    func airborne(_ d: Dog, _ dt: CGFloat) {
        let prevY = d.y
        d.vy += gravity * dt
        d.x += d.vx * dt
        d.y += d.vy * dt
        d.air += dt
        d.pitch += (clamp(atan2(d.vy, abs(d.vx) + 1) * 0.45, -0.5, 0.5) - d.pitch) * min(1, dt * 10)
        if d.act == .hop, d.spinFlip > 0, d.vy > -60, d.vy < 60 { d.spinFlip = 0; d.dir = -d.dir }

        // karın içinden çıkarken kar fışkırtır
        if !d.burst, d.vy < 0, d.home != 0, let g = ground(.window(d.home)), let cap = g.cap, let w = g.win,
           d.y < g.y + 40 {
            d.burst = true
            burstSnow(cap, w, at: d.x - g.x0, strength: 0.75, span: 14)
        }
        // havada topu yakalar
        if !d.hasBall, let b = ball, b.free {
            let m = mouthPoint(d)
            if hypot(m.x - b.x, m.y - b.y) < 22 * DogArt.scale { pickUp(d, b) }
        }
        if d.vy > 0, let (s, sy) = surfaceHit(x: d.x, prevY: prevY, y: d.y, sink: 0.35, allow: { w in
            !(d.leaving && (w.id == d.home || d.age > d.life))
        }) {
            guard let g = ground(s) else { return }
            let impact = d.vy
            d.surface = s
            d.air = 0
            d.relX = d.x - g.x0
            d.y = sy
            d.sink = 0.35
            if let cap = g.cap, let w = g.win {
                burstSnow(cap, w, at: d.relX, strength: Float(clamp(impact / 2400, 0.25, 0.7)), span: 9)
            }
            if case .window(let id) = s { d.home = id } else { d.home = 0 }
            if d.leaving {
                d.leaving = false
                if g.cap == nil { setAct(d, .leave); return }
            }
            nextAct(d)
            return
        }
        if d.air > 2.6 || d.y > desktop.maxY + 90 { d.fading = true }
    }

    // MARK: Top

    func mouthPoint(_ d: Dog) -> CGPoint {
        let m = DogArt.shared.mouth[clamp(d.frame, 0, DogArt.shared.mouth.count - 1)]
        let s = DogArt.scale
        // tuval merkezine göre (y aşağı), önce döndür sonra yöne göre aynala
        let vx = (m.x - DogArt.canvas.width / 2) * s, vy = -(m.y - DogArt.canvas.height / 2) * s
        let c = cos(d.pitch), sn = sin(d.pitch)
        var rx = vx * c - vy * sn
        let ry = vx * sn + vy * c
        if !d.faceCam { rx *= d.dir }
        let center = CGPoint(x: d.x, y: d.y - DogArt.feetFromTop + DogArt.size.height / 2)
        return CGPoint(x: center.x + rx, y: center.y + ry)
    }

    func pickUp(_ d: Dog, _ b: Ball) {
        b.inMouth = true
        b.fresh = false
        b.surface = nil
        d.hasBall = true
        d.life = max(d.life, d.age + 14)
        if d.surface != nil { setAct(d, .carry) }
    }

    func dropBall(_ d: Dog) {
        guard d.hasBall, let b = ball else { d.hasBall = false; return }
        d.hasBall = false
        b.inMouth = false
        b.vx = d.dir * rnd(20, 70)
        b.vy = -rnd(60, 140)
    }

    // MARK: Kar

    /// Ön patilerle kar kazar: önünde çukur açılır, kar arkasına ve üstünden savrulur.
    func digSnow(_ d: Dog, _ cap: SnowCap, _ g: Ground, _ dt: CGFloat) {
        guard let w = g.win else { return }
        let n = cap.heights.count
        let c0 = Int((d.relX + d.dir * 13) / colW)
        let rate = Float(70 * dt)
        var removed: Float = 0
        for j in -4...4 {
            let c = c0 + j
            guard c >= 0 && c < n else { continue }
            let t = min(cap.heights[c], rate * (1 - Float(abs(j)) / 5))
            cap.heights[c] -= t
            removed += t
        }
        guard removed > 0 else { return }
        cap.lastTouch = time
        d.kickAcc += CGFloat(removed) * colW
        var emitted = 0
        while d.kickAcc >= d.kickNeed && emitted < 3 && chunks.count < 3000 {
            d.kickAcc -= d.kickNeed
            chunks.append(Chunk(x: d.x + d.dir * rnd(6, 14),
                                y: g.y - CGFloat(cap.heights[clamp(c0, 0, n - 1)]) - rnd(2, 6),
                                vx: -d.dir * rnd(70, 230), vy: -rnd(260, 470),
                                r: clamp(sqrt(d.kickNeed / .pi) * 1.05, 1.1, 4.5),
                                ignore: w.id, ignoreFor: Double.random(in: 0...1) < 0.25 ? 5 : 0.35))
            d.kickNeed = rnd(8, 24)
            emitted += 1
        }
    }

    /// Arka patiler karı kazıyıp geriye savurur; topakların bir kısmı yığına geri düşer, bir kısmı uçup gider.
    func kick(_ d: Dog, _ cap: SnowCap, _ w: Win, _ dt: CGFloat) {
        let n = cap.heights.count
        let rear = d.relX - d.dir * 14
        let c0 = Int(rear / colW)
        let rate = Float(110 * dt)
        var removed: Float = 0
        for j in -6...6 {
            let c = c0 + j
            guard c >= 0 && c < n else { continue }
            let t = min(cap.heights[c], rate * (1 - Float(abs(j)) / 7))
            cap.heights[c] -= t
            removed += t
        }
        guard removed > 0 else { return }
        cap.lastTouch = time
        d.kickAcc += CGFloat(removed) * colW
        var emitted = 0
        while d.kickAcc >= d.kickNeed && emitted < 4 && chunks.count < 3000 {
            d.kickAcc -= d.kickNeed
            let r = clamp(sqrt(d.kickNeed / .pi) * 1.05, 1.1, 5)
            let away = Double.random(in: 0...1) < 0.35
            chunks.append(Chunk(x: w.frame.minX + rear + rnd(-4, 4),
                                y: w.frame.minY - CGFloat(cap.heights[clamp(c0, 0, n - 1)]) - rnd(1, 5),
                                vx: -d.dir * rnd(60, 300) + d.dir * d.speed * 0.15, vy: rnd(-400, -130),
                                r: r, ignore: w.id, ignoreFor: away ? 5 : 0.12))
            d.kickNeed = rnd(10, 32)
            emitted += 1
        }
    }

    func burstSnow(_ cap: SnowCap, _ w: Win, at rel: CGFloat, strength: Float, span: Int) {
        let n = cap.heights.count
        let c0 = Int(rel / colW)
        var acc: CGFloat = 0
        for j in -span...span {
            let c = c0 + j
            guard c >= 0 && c < n else { continue }
            let t = cap.heights[c] * strength * (1 - Float(abs(j)) / Float(span + 1))
            cap.heights[c] -= t
            acc += CGFloat(t) * colW
        }
        cap.lastTouch = time
        var emitted = 0
        let up = CGFloat(strength)
        while acc > 6 && emitted < 40 && chunks.count < 3000 {
            let a = min(acc, rnd(8, 30))
            acc -= a
            chunks.append(Chunk(x: w.frame.minX + rel + rnd(-CGFloat(span) * 1.6, CGFloat(span) * 1.6),
                                y: w.frame.minY - rnd(2, 16),
                                vx: rnd(-200, 200), vy: -rnd(200, 560) * (0.5 + up * 0.6),
                                r: clamp(sqrt(a / .pi) * 1.05, 1.1, 5), ignore: w.id, ignoreFor: 0.25))
            emitted += 1
        }
    }

    /// Köpeği gizleyen alanlar: arkasından çıktığı / üstünde durduğu pencere ve öndekiler, ayrıca zeminin altı.
    func dogOccluders() -> [CGRect] {
        guard let d = dog else { return [] }
        var out: [CGRect] = []
        if d.home != 0, let i = wins.firstIndex(where: { $0.id == d.home }) {
            out += (0...i).map { wins[$0].frame }
        }
        return out
    }

    func frameFor(_ d: Dog) -> Int {
        let A = DogArt.shared
        /// adım döngüsündeki (gait 0…1 bir adım) kare
        func cyc(_ fs: [Int], _ g: CGFloat) -> Int { fs[((Int(g * CGFloat(fs.count)) % fs.count) + fs.count) % fs.count] }
        if d.surface == nil { return A.jump }
        switch d.act {
        case .peek:
            return A.front(blink: d.blinkLeft > 0 || d.petLeft > 0, tongue: d.tongue, tilt: d.tilt,
                           wag: Int(d.actT * (d.petLeft > 0 ? 14 : 9)) & 1)
        case .lie: return A.lie[Int(d.actT * 0.7) & 1]
        case .enter, .inside: return cyc(A.walk, d.gait)
        case .home, .carry: return d.speed < 130 ? cyc(A.walk, d.gait) : cyc(A.run, d.gait)
        case .sit:
            return A.front(blink: d.blinkLeft > 0 || d.petLeft > 0, tongue: d.tongue && !d.hasBall, tilt: d.tilt,
                           wag: Int(d.actT * (d.petLeft > 0 ? 14 : 9)) & 1)
        case .bow: return A.bow[Int(d.actT * 7) & 1]
        case .dig: return A.dig[Int(d.actT * 10) & 1]
        case .walk: return cyc(A.walk, d.gait)
        default: return cyc(A.run, d.gait)
        }
    }
}

// MARK: - Fareyle dokunma

struct Heart {
    var x: CGFloat; var y: CGFloat; var vx: CGFloat; var age: CGFloat = 0; var size: CGFloat
    var kind = 0                              // 0 kalp, 1 uyku "Z"si
    var life: CGFloat { kind == 1 ? 2.4 : 1.5 }
}

extension Snow {
    /// İmleç köpeğin üstünde gezinirken çağrılır: durur, oturur, gözlerini kapatıp keyiflenir; okşadıkça kalp çıkar.
    func petDog(moved: CGFloat) {
        guard let d = dog, !d.fading, d.surface != nil, d.alpha > 0.5 else { return }
        if [.fetch, .carry, .enter, .inside].contains(d.act) || d.act == .leave && d.alpha < 1 { return }
        if d.act == .peek {
            d.petLeft = 0.6
            d.heartAcc += moved
            if d.heartAcc > 45 { d.heartAcc = 0; addHeart(d) }
            return
        }
        d.leaving = false
        d.life = max(d.life, d.age + 12)
        if d.act != .sit { setAct(d, .sit); d.tilt = Bool.random() }
        d.petLeft = 0.6
        d.heartAcc += moved
        if d.heartAcc > 45 {
            d.heartAcc = 0
            addHeart(d)
        }
    }

    /// Tıklama: sevinçle zıplayıp havada döner.
    func pokeDog() {
        guard let d = dog, !d.fading, d.alpha > 0.5, ![.enter, .inside].contains(d.act) else { return }
        d.life = max(d.life, d.age + 12)
        addHeart(d); addHeart(d)
        if d.surface != nil, !d.hasBall {
            d.inKennel = false
            setAct(d, .hop)
            d.spinFlip = 1
        }
    }

    func addHeart(_ d: Dog) {
        guard hearts.count < 30 else { return }
        let top = d.y - DogArt.feetFromTop + 2
        hearts.append(Heart(x: d.x + rnd(-14, 14) * DogArt.scale, y: top + rnd(0, 8), vx: rnd(-18, 18), size: rnd(0.8, 1.15)))
    }

    func stepHearts(_ dt: CGFloat) {
        var i = 0
        while i < hearts.count {
            hearts[i].age += dt
            if hearts[i].kind == 1 {
                hearts[i].y -= 20 * dt
                hearts[i].x += (hearts[i].vx + sin(hearts[i].age * 3) * 6) * dt
            } else {
                hearts[i].y -= (46 - hearts[i].age * 10) * dt
                hearts[i].x += (hearts[i].vx + sin(hearts[i].age * 7) * 12) * dt
            }
            if hearts[i].age > hearts[i].life { hearts.swapAt(i, hearts.count - 1); hearts.removeLast() } else { i += 1 }
        }
    }

    static let heartImage: CGImage = {
        let px: CGFloat = 4, w: CGFloat = 14
        let ctx = CGContext(data: nil, width: Int(w * px), height: Int(w * px), bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 7, y: 1.5))
        p.addCurve(to: CGPoint(x: 1, y: 8.5), control1: CGPoint(x: 4, y: 4), control2: CGPoint(x: 1, y: 5.5))
        p.addArc(center: CGPoint(x: 4, y: 9), radius: 3, startAngle: .pi, endAngle: 0.15, clockwise: true)
        p.addArc(center: CGPoint(x: 10, y: 9), radius: 3, startAngle: .pi - 0.15, endAngle: 0, clockwise: true)
        p.addCurve(to: CGPoint(x: 7, y: 1.5), control1: CGPoint(x: 13, y: 5.5), control2: CGPoint(x: 10, y: 4))
        p.closeSubpath()
        ctx.addPath(p)
        ctx.setStrokeColor(CGColor(red: 0.45, green: 0.05, blue: 0.12, alpha: 0.8)); ctx.setLineWidth(1.4)
        ctx.strokePath()
        ctx.addPath(p)
        ctx.setFillColor(CGColor(red: 0.96, green: 0.27, blue: 0.40, alpha: 1)); ctx.fillPath()
        ctx.addEllipse(in: CGRect(x: 3, y: 8.6, width: 2, height: 1.6))
        ctx.setFillColor(CGColor(gray: 1, alpha: 0.7)); ctx.fillPath()
        return ctx.makeImage()!
    }()
}

// MARK: - Kulübe

extension Snow {
    /// Uyurken belli aralıklarla "Z" çıkar.
    func emitZ(_ d: Dog, at p: CGPoint, _ dt: CGFloat) {
        d.zIn -= dt
        guard d.zIn <= 0, hearts.count < 30 else { return }
        d.zIn = rnd(0.9, 1.3)
        hearts.append(Heart(x: p.x, y: p.y, vx: rnd(8, 16), size: rnd(0.7, 1.05), kind: 1))
    }

    /// Köpeği kulübesinde başlatır: ya içeride uyuyordur ya da kapıdan başını çıkarır.
    func spawnHomeDog(sleeping: Bool) {
        guard let k = kennel, k.floor < floors.count else { return }
        let f = floors[k.floor]
        let d = Dog(x: k.x, y: f.y, dir: Bool.random() ? 1 : -1)
        d.surface = .floor(k.floor)
        d.relX = k.x - f.minX
        d.alpha = 0
        dog = d
        if sleeping {
            setAct(d, .inside)
            d.actDur = rnd(2.5, 6)
        } else {
            setAct(d, .peek)
        }
    }

    /// Top kulübenin yanında hazır bekler.
    func spawnRestingBall() {
        guard let k = kennel, k.floor < floors.count else { return }
        let f = floors[k.floor]
        let gap = Kennel.size.width / 2 + 30
        var x = k.x - gap
        if x < f.minX + 30 { x = k.x + gap }
        let b = Ball(x: x, y: f.y - Ball.r)
        b.surface = .floor(k.floor)
        b.rel = x - f.minX
        b.fresh = false
        ball = b
    }

    /// Kulübeyi ana ekranın zeminine kurar, köpeği ve topu hazırlar.
    func setUpKennel() {
        guard !floors.isEmpty else { return }
        let f = floors[0]
        let w = f.maxX - f.minX
        kennel = Kennel(floor: 0, x: f.minX + (w * 0.8).rounded(), y: f.y)
        hearts = []
        chunks = []
        spawnHomeDog(sleeping: true)
        spawnRestingBall()
        ballRespawn = 0
    }

    func tearDownKennel() {
        kennel = nil
        dog = nil
        ball = nil
        hearts = []
    }

    func keepBall() {
        guard kennel != nil, ball == nil else { ballRespawn = 0; return }
        if ballRespawn == 0 { ballRespawn = time + 6 } else if time >= ballRespawn { spawnRestingBall(); ballRespawn = 0 }
    }
}
