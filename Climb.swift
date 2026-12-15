// DoRe — pencerelerde gezinme (yalnızca masaüstü önizlemesinde): köpek Dock'un üstünden bir pencerenin üst kenarına
// sıçrar, orada koşar, oturur, uyur; pencereden pencereye atlar, sonra kenardan zemine iner. Üstünde durduğu pencere
// sürüklenince onunla birlikte gider, sert sallanırsa ürküp atlar, pencere kapanırsa düşer. Öndeki pencereler onu örter.

import AppKit

extension Snow {
    /// O x'te ekranın kullanılabilir üst kenarı (menü çubuğunun altı).
    func topLimit(at x: CGFloat) -> CGFloat {
        for s in screens where x >= s.minX && x < s.maxX { return s.minY }
        return desktop.minY
    }

    func floorIndex(at x: CGFloat) -> Int? { floors.firstIndex { x >= $0.minX && x < $0.maxX } }

    /// Köpek bu pencerenin üst kenarında x'e konabilir mi: üstünde boşluk var, menü çubuğuna çarpmaz,
    /// öndeki pencereler orayı örtmüyor.
    func perchOK(_ i: Int, x: CGFloat) -> Bool {
        let f = wins[i].frame
        guard x >= f.minX + 36, x <= f.maxX - 36 else { return false }
        guard f.minY - topLimit(at: x) >= DogArt.feetFromTop * 0.85 else { return false }
        for dx in [-38, 0, 38] as [CGFloat] {
            for dy in [4, -6, -30, -58] as [CGFloat] where covered(CGPoint(x: x + dx, y: f.minY + dy), before: i) {
                return false
            }
        }
        return true
    }

    /// Atlanacak bir pencere kenarı seçer (yakın olanlar daha olası). Dönen: pencere ve pencerenin soluna göre konum.
    func pickPerch(_ d: Dog) -> (CGWindowID, CGFloat)? {
        var cur: CGWindowID = 0
        if case .window(let id)? = d.surface { cur = id }
        var cands: [(CGWindowID, CGFloat, CGFloat)] = []
        for (i, w) in wins.enumerated() where w.target && w.id != cur && w.frame.width >= 160 {
            let up = d.y - w.frame.minY
            guard up < 520, up > -1500 else { continue }
            let n = max(2, Int(w.frame.width / 110))
            for k in 0..<n {
                let x = w.frame.minX + 40 + (w.frame.width - 80) * (CGFloat(k) + 0.5) / CGFloat(n)
                guard abs(x - d.x) < 950, perchOK(i, x: x) else { continue }
                cands.append((w.id, x - w.frame.minX, 0.15 + 1 / (1 + abs(x - d.x) / 260)))
            }
        }
        guard !cands.isEmpty else { return nil }
        var r = rnd(0, cands.reduce(0) { $0 + $1.2 })
        for c in cands { if r <= c.2 { return (c.0, c.1) }; r -= c.2 }
        return (cands[0].0, cands[0].1)
    }

    /// İnişte yukarıdan gelsin diye uçuş süresini hesaplayarak sıçrar (yüksek kenarlara da yetişir).
    func jump(_ d: Dog, toX: CGFloat, toY: CGFloat) {
        let up = d.y - toY
        var T = max(0.38, abs(toX - d.x) / 720)
        // yukarı sıçrayışta tepe noktası hedefin epey üstünde olsun: köpek kenara yukarıdan iner
        // (adım adım hesap da her karede biraz yükseklik kaybettirir)
        if up > 0 { T = max(T, sqrt(up / (0.3 * gravity))) } else { T = max(T, sqrt(-2 * up / gravity) * 1.08) }
        T = min(T, 1.4)
        let aim = up > 0 ? toY - 0.5 * gravity * T / 60 - 4 : toY
        leap(d, toX: toX, toY: aim, T: T)
        d.home = 0
        d.inKennel = false
    }

    /// .climb: hedef pencereyi seçer, sıçrayacağı yere doğru koşar. Uygun pencere yoksa false.
    func startClimb(_ d: Dog) -> Bool {
        guard let s = d.surface, let g = ground(s), let (id, rel) = pickPerch(d),
              let w = wins.first(where: { $0.id == id }) else { return false }
        d.jumpTo = (.window(id), rel)
        let tx = w.frame.minX + rel
        let side: CGFloat = tx >= d.x ? 1 : -1
        let dist = abs(tx - d.x)
        // biraz koşup sıçrar; hedef hemen üstündeyse olduğu yerden
        let runUp = dist < 60 ? 0 : min(dist - 40, rnd(70, 190))
        d.target = clamp(tx - side * runUp - g.x0, 24, max(25, g.w - 24))
        d.speed = rnd(250, 330)
        d.actDur = 6
        d.crouch = false
        return true
    }

    /// Gidilecek yerin x'i (pencereden inerken hangi kenara gideceğini seçmek için).
    func goalX(_ d: Dog) -> CGFloat? {
        switch d.pending {
        case .home?: return kennel(for: d)?.x
        case .toBowl?: return (d.bowl ?? bowlFor(d))?.x
        case .fetch?: return d.focus?.x
        case .flee?: return d.fleeX
        default: return nil
        }
    }

    /// .descend: pencerenin kenarına (ya da başka ekrandaysa zeminin ucuna) yürür; oradan aşağı atlar.
    func startDescend(_ d: Dog) -> Bool {
        guard let s = d.surface, let g = ground(s) else { return false }
        var right: Bool
        switch s {
        case .window:
            let goal = goalX(d) ?? (d.x + rnd(-300, 300))
            right = goal > g.x0 + g.w / 2
            let lx = right ? g.x0 + g.w + 50 : g.x0 - 50
            if floorIndex(at: lx) == nil { right.toggle() }
        case .floor(let i):
            guard let k = d.toFloor, k != i, k < floors.count else { return false }
            if adjacentFloors(i, k) {
                right = floors[k].minX >= floors[i].maxX - 1
            } else {
                // yan yana değil: öbür ekrana doğru olan kenardan çıkar (üst üsteyse yakın kenardan)
                let dc = (floors[k].minX + floors[k].maxX) / 2 - (floors[i].minX + floors[i].maxX) / 2
                right = abs(dc) > 1 ? dc > 0 : d.relX > g.w / 2
            }
        }
        d.descendRight = right
        d.target = right ? g.w - 12 : 12
        d.speed = d.scared ? rnd(380, 440) : d.pending == .toBowl ? rnd(280, 340) : rnd(200, 290)
        d.actDur = 12
        return true
    }

    /// Kenara varınca: pencereden aşağıdaki zemine ya da yandaki ekranın zeminine atlar.
    func leapDown(_ d: Dog, _ g: Ground) {
        let right = d.descendRight
        var lx: CGFloat, ty: CGFloat
        switch d.surface {
        case .window(let id)?:
            lx = right ? g.x0 + g.w + 46 : g.x0 - 46
            let fi = floorIndex(at: lx) ?? 0
            guard fi < floors.count else { return }
            lx = clamp(lx, floors[fi].minX + 30, floors[fi].maxX - 30)
            ty = floors[fi].y
            d.ignoreWin = id
        default:
            guard let k = d.toFloor, k < floors.count else { return }
            if case .floor(let i)? = d.surface, !adjacentFloors(i, k) {
                // ekranlar yan yana değil: kenardan çıkıp öbür ekrandaki kulübesinden başını uzatır
                travelFloor = k
                setAct(d, .leave)
                d.target = right ? g.w + 80 : -80
                d.speed = rnd(260, 320)
                return
            }
            lx = right ? floors[k].minX + 70 : floors[k].maxX - 70
            ty = floors[k].y
        }
        d.dir = right ? 1 : -1
        jump(d, toX: lx, toY: ty)
    }
}
