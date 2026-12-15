// DoRe — simülasyon: pencereler (önizlemede köpek üstlerinde gezinir), eski kar efektinin yığınları ve fiziği.

import AppKit

final class SnowCap {
    var heights: [Float]
    var lastSeen: Double
    var lastTouch: Double { didSet { version &+= 1 } }
    var version = 0                  // kar değişince artar; çizim katmanı yalnızca o zaman yenilenir
    var history: [Sample] = []
    var velocity = CGVector.zero     // pencerenin hızı (pt/s), yalnızca sürüklenirken
    var accel = CGVector.zero        // pencerenin ivmesi (pt/s²)
    var lastSample: Double = -10
    var slideV: CGFloat = 0          // karın pencereye göre kayma hızı
    var slideOff: CGFloat = 0
    var spillL: CGFloat = 0, spillR: CGFloat = 0          // kenardan dökülmeyi bekleyen kar (pt²)
    var needL: CGFloat = rnd(20, 60), needR: CGFloat = rnd(20, 60)
    var loose: CGFloat = 0, looseNeed: CGFloat = rnd(14, 55)
    var agitation: CGFloat = 0       // son ivme büyüklüğü (köpek ürker)
    var limit: [Float] = []          // her sütunun alabileceği en fazla kar (yumuşak omuzlar + doğal dalgalanma)
    var ceiling: Float = maxSnow     // menü çubuğuna kadar olan boşluk: kar bunun üstüne çıkmaz
    private let seeds = (0..<6).map { _ in Float.random(in: 0...(2 * .pi)) }
    init(columns: Int, now: Double) {
        heights = Array(repeating: 0, count: columns)
        lastSeen = now
        lastTouch = now
        rebuildLimits()
    }
    func rebuildLimits() {
        let n = heights.count
        let w = Float(n) * Float(colW)
        limit = (0..<n).map { c in
            let x = Float(c) * Float(colW)
            let d = min(x, w - x)
            let shoulder: Float = 34
            let edge = d >= shoulder ? 1 : sqrt(max(0, d) / shoulder)
            let wave = 0.86 + 0.07 * sin(x / 97 + seeds[0]) + 0.05 * sin(x / 41 + seeds[1]) + 0.025 * sin(x / 13 + seeds[2])
            if ceiling < 3 { return 0 }
            return min(ceiling, max(0.8, maxSnow * edge * wave))
        }
    }
    var area: Float { heights.reduce(0, +) * Float(colW) }
}

final class Snow {
    var wins: [Win] = []                 // önden arkaya sıralı
    var caps: [CGWindowID: SnowCap] = [:]
    var chunks: [Chunk] = []
    var menuBars: [CGRect] = []          // menü çubuğu alanları: kar yığını buraya taşmaz
    var winsVersion = 0
    var lastWinChange: Double = 0
    var time: Double = 0
    var desktop = CGRect(x: 0, y: 0, width: 1440, height: 900)
    var dragging = false                 // fare basılı mı (pencere sürükleniyor olabilir)
    var forcePoll = false
    private var lastCleanup: Double = 0
    private var browserCache: [pid_t: Bool] = [:]

    // Odak: odaktaki pencerenin üstünde kar yağışı yumuşakça kaybolur
    var focusID: CGWindowID = 0
    var keyIdle: Double = .infinity      // son tuşa basıştan bu yana geçen süre (önizlemede; Shy.swift)
    var shyUntil: Double = 0             // o zamana dek köpek yerinden pek kıpırdamaz (yoldan çekildi / yazı yazılıyor)
    var fades: [FocusFade] = []
    private var everFocused = false
    static let fadeDuration: CGFloat = 0.38

    // Kar yağışı
    let analytic: Bool                   // true: taneler GPU'da formülle hesaplanır (Metal)
    var flakes: [Flake] = []             // yalnızca katman çizicisinde
    var spawnAcc: CGFloat = 0
    var landAcc: CGFloat = 0
    var density: CGFloat = 0.5           // 0…1, yoğunluk değişince yumuşakça kayar
    var snowStart: Double = -1e9
    var snowStop: Double = 1e9
    var clockEpoch: Double = 0           // GPU'ya giden zaman küçük kalsın diye
    static let perPxMax: CGFloat = 0.06
    static let densities: [CGFloat] = [0.27, 0.5, 1.0]
    static let flakeBuckets = 6

    var snowing = true {
        didSet {
            guard snowing != oldValue else { return }
            if snowing { snowStart = time; snowStop = 1e9 } else { snowStop = time }
        }
    }
    var browsersOnly = false { didSet { browserCache.removeAll() } }
    var intensity = 1
    var autoDog = true

    var dog: Dog?
    var nextDog: Double = 25
    var toys: [Toy] = []
    var toyRespawn: [Int: Double] = [:]  // zemin*8 + oyuncak türü → yeniden belireceği an
    var bowls: [Bowl] = []               // her ekranda bir mama kabı
    var courses: [Course] = []           // her ekranda bir parkur (Agility.swift)
    var hearts: [Heart] = []
    var kennels: [Kennel] = []           // her ekranda bir kulübe (köpek tek; ekranlar arasında gezer)
    var travelFloor: Int?                // köpek yan yana olmayan bir ekrana geçiyor: oradaki kulübeden çıkacak
    var lastDogFloor = 0
    var floors: [Floor] = []             // ekranların alt kenarı (Dock'un üstü): köpek burada da koşar
    var lockMode = false                 // kilit ekranı: pencere yok, köpek alttan gelir
    var screens: [CGRect] = []           // ekranların kullanılabilir alanları (Quartz; menü çubuğunun altı)
    var mouse = CGPoint.zero             // imlecin yeri (Quartz)

    init(analytic: Bool) { self.analytic = analytic }

    var perPx: CGFloat { Snow.perPxMax * density }
    var wind: CGFloat { let t = CGFloat(time); return 16 * sin(t * 0.05) + 9 * sin(t * 0.17 + 1.3) }
    /// Rüzgârın zamana göre integrali: GPU'daki tanelerin yatay kayması.
    var windX: CGFloat { CGFloat(-320 * cos(0.05 * time) - 52.94 * cos(0.17 * time + 1.3)) }
    var flakesMaybeVisible: Bool { density > 0.01 && (snowing || time - snowStop < 70) }

    // MARK: Pencereler

    func isBrowser(_ pid: pid_t) -> Bool {
        if let v = browserCache[pid] { return v }
        let id = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
        let v = browserPrefixes.contains { id.hasPrefix($0) }
        browserCache[pid] = v
        return v
    }

    func poll() {
        if lockMode {
            if !wins.isEmpty { wins = []; winsVersion &+= 1; lastWinChange = time }
            focusID = 0
            return
        }
        guard let raw = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return }
        let me = getpid()
        var out: [Win] = []
        out.reserveCapacity(raw.count)
        for info in raw {
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != me,
                  let num = info[kCGWindowNumber as String] as? CGWindowID,
                  let bd = info[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bd as CFDictionary) else { continue }
            if let a = info[kCGWindowAlpha as String] as? Double, a < 0.05 { continue }
            if rect.width < 140 || rect.height < 90 { continue }
            let target = (!browsersOnly || isBrowser(pid)) && rect.minY > desktop.minY + 3
            out.append(Win(id: num, frame: rect, target: target, pid: pid))
        }
        if out != wins { winsVersion &+= 1; lastWinChange = time }
        wins = out
        let front = NSWorkspace.shared.frontmostApplication?.processIdentifier ?? -1
        focusID = wins.first(where: { $0.pid == front })?.id ?? 0

        let now = time
        for w in wins where w.target {
            let cap = capFor(w)
            var room = maxSnow
            for m in menuBars where m.maxX > w.frame.minX && m.minX < w.frame.maxX && m.maxY <= w.frame.minY + 1 {
                room = min(room, Float(w.frame.minY - m.maxY - 2))
            }
            if abs(room - cap.ceiling) > 0.5 {
                cap.ceiling = room
                cap.rebuildLimits()
                cap.lastTouch = now      // gevşetme adımı fazla karı sınıra indirsin
            }
            sample(cap, frame: w.frame, now: now)
        }
        // uzun süredir görünmeyen pencerelerin karını unut
        if now - lastCleanup > 60 {
            lastCleanup = now
            caps = caps.filter { now - $0.value.lastSeen < 3600 }
        }
    }

    func capFor(_ w: Win) -> SnowCap {
        let n = max(2, Int((w.frame.width / colW).rounded(.up)))
        let cap: SnowCap
        if let c = caps[w.id] { cap = c } else { cap = SnowCap(columns: n, now: time); caps[w.id] = cap }
        if cap.heights.count != n { resize(cap, to: n, frame: w.frame) }
        cap.lastSeen = time
        return cap
    }

    /// Pencere konumunu kaydeder; sürükleniyorsa hız ve ivmeyi doğrusal uydurmayla (gürültüye dayanıklı) bulur.
    func sample(_ cap: SnowCap, frame: CGRect, now: Double) {
        if let last = cap.history.last, now - last.t < 0.004 { return }
        cap.history.append(Sample(t: now, x: frame.minX, y: frame.minY))
        cap.lastSample = now
        if let k = cap.history.firstIndex(where: { $0.t >= now - 1.0 }), k > 0 { cap.history.removeFirst(k) }
        guard dragging, let v1 = fit(cap.history, from: now - 0.08, to: now) else {
            cap.velocity = .zero
            cap.accel = .zero
            return
        }
        let v0 = fit(cap.history, from: now - 0.16, to: now - 0.08) ?? v1
        let ra = CGVector(dx: (v1.dx - v0.dx) / 0.08, dy: (v1.dy - v0.dy) / 0.08)
        cap.accel = CGVector(dx: cap.accel.dx * 0.4 + ra.dx * 0.6, dy: cap.accel.dy * 0.4 + ra.dy * 0.6)
        cap.velocity = v1
    }

    func fit(_ h: [Sample], from t0: Double, to t1: Double) -> CGVector? {
        var n = 0.0, st = 0.0, stt = 0.0, sx = 0.0, sy = 0.0, stx = 0.0, sty = 0.0
        for s in h.reversed() {
            if s.t < t0 - 1e-6 { break }
            if s.t > t1 + 1e-6 { continue }
            let t = s.t - t1, x = Double(s.x), y = Double(s.y)
            n += 1; st += t; stt += t * t; sx += x; sy += y; stx += t * x; sty += t * y
        }
        guard n >= 2 else { return nil }
        let den = n * stt - st * st
        guard den > 1e-9 else { return nil }
        return CGVector(dx: CGFloat((n * stx - st * sx) / den), dy: CGFloat((n * sty - st * sy) / den))
    }

    func resize(_ cap: SnowCap, to n: Int, frame: CGRect) {
        let old = cap.heights.count
        if n > old {
            cap.heights += Array(repeating: 0, count: n - old)
        } else {
            // pencere daraldı: kenardan taşan kar aşağı dökülsün
            var lost: Float = 0
            for c in n..<old { lost += cap.heights[c] }
            cap.spillR += CGFloat(lost) * colW
            cap.heights.removeLast(old - n)
        }
        cap.rebuildLimits()
        cap.lastTouch = time
    }

    func isShaking(_ h: [Sample], now: Double) -> Bool {
        guard h.count > 4 else { return false }
        var revX = 0, revY = 0, sx = 0, sy = 0
        var travel: CGFloat = 0
        for i in 1..<h.count where h[i].t > now - 0.9 {
            let dx = h[i].x - h[i - 1].x, dy = h[i].y - h[i - 1].y
            travel += abs(dx) + abs(dy)
            if abs(dx) > 2 { let s = dx > 0 ? 1 : -1; if sx != 0 && s != sx { revX += 1 }; sx = s }
            if abs(dy) > 2 { let s = dy > 0 ? 1 : -1; if sy != 0 && s != sy { revY += 1 }; sy = s }
        }
        return max(revX, revY) >= 3 && travel > 260
    }

    // MARK: Fizik

    static let slideStatic: CGFloat = 3000    // karın kaymaya başlaması için gereken yatay ivme
    static let slideKinetic: CGFloat = 1500   // kayarken sürtünmeden gelen yavaşlama

    /// Sürüklenen pencerenin ivmesi karı etkiler:
    /// yatay ivme → kar yığını kayar ve kenardan dökülür; aşağı doğru g'den hızlı ivme → kar havada kalır;
    /// sert sallama → kar parça parça gevşeyip savrulur.
    func physics(_ cap: SnowCap, _ w: Win, _ dt: CGFloat) {
        let live = dragging && time - cap.lastSample < 0.1
        if !live { cap.accel = .zero; cap.velocity = .zero }
        if !live && cap.slideV == 0 { cap.agitation = 0; return }
        let a = cap.accel

        var v = cap.slideV
        let drive = -a.dx                       // pencere sağa hızlanırsa kar sola "kalır"
        if v != 0 || abs(drive) > Snow.slideStatic {
            v += drive * dt
            let f = Snow.slideKinetic * dt
            v = abs(v) <= f ? 0 : v - f * sgn(v)
        }
        cap.slideV = clamp(v, -1400, 1400)
        if cap.slideV != 0 {
            cap.slideOff += cap.slideV * dt
            let k = Int(cap.slideOff / colW)
            if k != 0 { shift(cap, by: k); cap.slideOff -= CGFloat(k) * colW }
        } else {
            cap.slideOff = 0
        }

        let mag = hypot(a.dx, a.dy)
        cap.agitation = mag
        var f = clamp((mag - 9000) / 45000, 0, 0.12)
        let lift = a.dy > 2200                 // pencere yerçekiminden hızlı aşağı iniyor
        if lift { f = max(f, clamp((a.dy - 2200) / 20000, 0, 0.25)) }
        if live, mag > 1500, isShaking(cap.history, now: time) { f = max(f, 0.05) }
        if f > 0 { loosen(cap, w, fraction: f * dt * 60, lift: lift) }
    }

    func shift(_ cap: SnowCap, by k: Int) {
        let n = cap.heights.count
        let m = min(abs(k), n)
        guard m > 0 else { return }
        var out: Float = 0
        if k > 0 {
            for c in (n - m)..<n { out += cap.heights[c] }
            cap.spillR += CGFloat(out) * colW
            cap.heights = Array(repeating: 0, count: m) + cap.heights[0..<(n - m)]
        } else {
            for c in 0..<m { out += cap.heights[c] }
            cap.spillL += CGFloat(out) * colW
            cap.heights = Array(cap.heights[m..<n]) + Array(repeating: 0, count: m)
        }
        cap.lastTouch = time
    }

    /// Karın bir kısmını topak topak koparır.
    func loosen(_ cap: SnowCap, _ w: Win, fraction: CGFloat, lift: Bool) {
        let total = CGFloat(cap.area)
        guard total > 4 else { return }
        cap.loose = min(total, cap.loose + total * min(fraction, 0.5))
        let n = cap.heights.count
        var emitted = 0
        while cap.loose >= cap.looseNeed && emitted < 10 && chunks.count < 3000 {
            var c = Int.random(in: 0..<n)
            for _ in 0..<4 where cap.heights[c] < 1 { c = Int.random(in: 0..<n) }
            let span = Int.random(in: 4...9)
            let lo = max(0, c - span / 2), hi = min(n, lo + span)
            let want = Float(cap.looseNeed / colW) / Float(max(1, hi - lo))
            var got: Float = 0
            for k in lo..<hi { let t = min(cap.heights[k], want); cap.heights[k] -= t; got += t }
            cap.loose -= cap.looseNeed
            cap.looseNeed = rnd(14, 55)
            emitted += 1
            let area = CGFloat(got) * colW
            guard area > 1.5 else { continue }
            let x = w.frame.minX + CGFloat(lo + hi) / 2 * colW
            let y = w.frame.minY - CGFloat(cap.heights[min(n - 1, c)]) - rnd(0, 4)
            // havada kalan kar pencerenin bir önceki hızıyla yoluna devam eder
            let base = lift ? CGVector(dx: cap.velocity.dx - cap.accel.dx * 0.06, dy: cap.velocity.dy - cap.accel.dy * 0.06)
                            : cap.velocity
            chunks.append(Chunk(x: x, y: y,
                                vx: base.dx * 0.9 + rnd(-60, 60),
                                vy: base.dy * 0.9 + (lift ? rnd(-40, 10) : rnd(-220, -30)),
                                r: clamp(sqrt(area / .pi) * 1.05, 1.1, 8), ignore: w.id, ignoreFor: 0.3))
        }
        cap.lastTouch = time
    }

    /// Kenarda biriken taşmayı küçük topaklar halinde aşağı döker.
    func emitSpill(_ cap: SnowCap, _ w: Win) {
        guard cap.spillL > 0 || cap.spillR > 0 else { return }
        let n = cap.heights.count
        for side: CGFloat in [-1, 1] {
            var acc = side < 0 ? cap.spillL : cap.spillR
            var need = side < 0 ? cap.needL : cap.needR
            var emitted = 0
            while acc >= need && emitted < 6 && chunks.count < 3000 {
                acc -= need
                let r = clamp(sqrt(need / .pi) * 1.05, 1.1, 7)
                let col = side < 0 ? min(n - 1, 3) : max(0, n - 4)
                let hh = CGFloat(cap.heights[col])
                let x = (side < 0 ? w.frame.minX : w.frame.maxX) + side * rnd(0, 3)
                chunks.append(Chunk(x: x, y: w.frame.minY - hh * 0.6 - rnd(0, 3) - r * 0.3,
                                    vx: cap.velocity.dx + cap.slideV + side * rnd(8, 55),
                                    vy: cap.velocity.dy + rnd(-40, 10), r: r, ignore: w.id, ignoreFor: 0.3))
                need = acc > 300 ? rnd(40, 90) : rnd(20, 60)
                emitted += 1
            }
            acc = min(acc, 5000)
            if side < 0 { cap.spillL = acc; cap.needL = need } else { cap.spillR = acc; cap.needR = need }
        }
    }

    // MARK: Kar birikimi

    func deposit(_ cap: SnowCap, col: Int, area: CGFloat) {
        let n = cap.heights.count
        let weights: [Float] = [1, 0.92, 0.72, 0.5, 0.3, 0.15, 0.06]
        let per = Float(area / colW) / 6.3
        let edge = min(edgeCols, n / 2)
        for k in -6...6 {
            let c = col + k
            guard c >= 0 && c < n else { continue }
            let v = cap.heights[c] + per * weights[abs(k)]
            let lim = cap.limit[c]
            if v > lim {
                let ex = CGFloat(v - lim) * colW
                if c < edge { cap.spillL += ex } else if c >= n - edge { cap.spillR += ex }
                cap.heights[c] = lim
            } else {
                cap.heights[c] = v
            }
        }
        cap.lastTouch = time
    }

    func relax(_ cap: SnowCap) {
        let n = cap.heights.count
        guard n > 1 else { return }
        let repose: Float = 0.75
        let lim = cap.limit
        let edge = min(edgeCols, n / 2)
        var sl: Float = 0, sr: Float = 0
        cap.heights.withUnsafeMutableBufferPointer { h in
            for c in 0..<(n - 1) {
                let d = h[c] - h[c + 1]
                if d > repose { let m = (d - repose) * 0.35; h[c] -= m; h[c + 1] += m }
                else if d < -repose { let m = (-d - repose) * 0.35; h[c] += m; h[c + 1] -= m }
            }
            for c in 0..<n where h[c] > lim[c] {
                let ex = h[c] - lim[c]
                h[c] = lim[c]
                if c < edge { sl += ex } else if c >= n - edge { sr += ex }
            }
        }
        cap.spillL += CGFloat(sl) * colW
        cap.spillR += CGFloat(sr) * colW
        cap.version &+= 1
    }

    func covered(_ p: CGPoint, before i: Int) -> Bool {
        var j = 0
        while j < i { if wins[j].frame.contains(p) { return true }; j += 1 }
        return false
    }

    func exposure(_ i: Int) -> CGFloat {
        let f = wins[i].frame
        var visible = 0
        for k in 0..<16 {
            let p = CGPoint(x: f.minX + (CGFloat(k) + 0.5) / 16 * f.width, y: f.minY - 2)
            if !covered(p, before: i) { visible += 1 }
        }
        return CGFloat(visible) / 16
    }

    /// Düşen bir parça bir pencerenin kar yüzeyini kestiyse oraya ekler.
    func tryLand(x: CGFloat, prevY: CGFloat, y: CGFloat, area: CGFloat, ignore: CGWindowID = 0) -> Bool {
        for i in 0..<wins.count {
            let w = wins[i]
            guard w.target, w.id != ignore, x >= w.frame.minX, x < w.frame.maxX, let cap = caps[w.id] else { continue }
            let col = min(cap.heights.count - 1, Int((x - w.frame.minX) / colW))
            let surf = w.frame.minY - CGFloat(cap.heights[col])
            let slack = 0.01 + max(0, -cap.velocity.dy) * 0.02      // yukarı çekilen pencere karı yakalar
            guard prevY < surf + slack, y >= surf else { continue }
            if covered(CGPoint(x: x, y: surf - 1), before: i) { continue }
            deposit(cap, col: col, area: area)
            return true
        }
        return false
    }

    /// Metal çizicide taneler tek tek izlenmez: aynı oranda kar rastgele yerlere "konar".
    func landStatistically(_ dt: CGFloat) {
        guard snowing else { return }
        landAcc += perPx * desktop.width * dt * (4.0 / 6.0)
        var count = 0
        while landAcc >= 1 && count < 200 {
            landAcc -= 1
            count += 1
            let r = Snow.flakeRadius(Int.random(in: 2...5))
            landAt(x: rnd(desktop.minX, desktop.maxX), area: .pi * r * r * 0.6)
        }
    }

    func landAt(x: CGFloat, area: CGFloat) {
        var best: (SnowCap, Int, CGFloat)?
        for i in wins.indices {
            let w = wins[i]
            guard w.target, x >= w.frame.minX, x < w.frame.maxX, let cap = caps[w.id] else { continue }
            let col = min(cap.heights.count - 1, Int((x - w.frame.minX) / colW))
            let surf = w.frame.minY - CGFloat(cap.heights[col])
            if let b = best, b.2 <= surf { continue }
            if covered(CGPoint(x: x, y: surf - 1), before: i) { continue }
            best = (cap, col, surf)
        }
        if let b = best { deposit(b.0, col: b.1, area: area) }
    }

    // MARK: Odak geçişi

    func updateFocus(_ dt: CGFloat) {
        if focusID != 0, !fades.contains(where: { $0.id == focusID }) {
            let r = wins.first(where: { $0.id == focusID })?.frame ?? .null
            fades.append(FocusFade(id: focusID, rect: r, hide: everFocused ? 0 : 1))
            everFocused = true
        }
        let step = dt / Snow.fadeDuration
        var i = fades.count - 1
        while i >= 0 {
            if let w = wins.first(where: { $0.id == fades[i].id }) { fades[i].rect = w.frame }
            let target: CGFloat = fades[i].id == focusID ? 1 : 0
            let h = fades[i].hide
            fades[i].hide = target > h ? min(target, h + step) : max(target, h - step)
            if fades[i].hide <= 0 && target == 0 { fades.remove(at: i) }
            i -= 1
        }
        while fades.count > 4, let k = fades.firstIndex(where: { $0.id != focusID }) { fades.remove(at: k) }
    }

    /// 1: tane tam görünür, 0: odaktaki pencerenin üstünde tamamen gizli.
    func focusFactor(_ p: CGPoint) -> CGFloat {
        var f: CGFloat = 1
        for fd in fades where fd.hide > 0 && !fd.rect.isNull {
            let r = fd.rect
            let dx = max(r.minX - p.x, p.x - r.maxX, 0), dy = max(r.minY - p.y, p.y - r.maxY, 0)
            let inside = 1 - smooth01(hypot(dx, dy) / 10)
            f *= 1 - smooth01(fd.hide) * inside
        }
        return f
    }

    // MARK: Kar yağışı (katman çizicisi)

    func makeFlake(y: CGFloat) -> Flake {
        let b = Int.random(in: 0..<Snow.flakeBuckets)
        let d = (CGFloat(b) + 0.5) / CGFloat(Snow.flakeBuckets)
        return Flake(x: rnd(desktop.minX, desktop.maxX), y: y, vy: 34 + d * 72 + rnd(-8, 8),
                     r: Snow.flakeRadius(b), bucket: b,
                     phase: rnd(0, .pi * 2), sway: rnd(8, 30), freq: rnd(0.5, 1.6))
    }
    static func flakeRadius(_ b: Int) -> CGFloat { 0.9 + (CGFloat(b) + 0.5) / CGFloat(flakeBuckets) * 2.5 }
    static func flakeAlpha(_ b: Int) -> CGFloat { 0.55 + CGFloat(b) / CGFloat(flakeBuckets - 1) * 0.45 }

    /// Ekranı baştan karla doldurur (açılışta boş görünmesin).
    func prefill() {
        guard !analytic else { return }
        let count = Int(perPx * desktop.width * desktop.height / 70)
        for _ in 0..<count { flakes.append(makeFlake(y: rnd(desktop.minY, desktop.maxY))) }
    }

    func stepFlakes(_ dt: CGFloat) {
        if snowing {
            spawnAcc += perPx * desktop.width * dt
            while spawnAcc >= 1 {
                spawnAcc -= 1
                flakes.append(makeFlake(y: desktop.minY - rnd(2, 24)))
            }
        }
        let t = CGFloat(time)
        let wind = self.wind
        var k = 0
        while k < flakes.count {
            var f = flakes[k]
            let prevY = f.y
            f.y += f.vy * dt
            let depth = CGFloat(f.bucket) / CGFloat(Snow.flakeBuckets - 1)
            f.x += (wind * (0.4 + depth) + cos(t * f.freq + f.phase) * f.sway) * dt
            if f.x < desktop.minX - 30 { f.x = desktop.maxX + 20 } else if f.x > desktop.maxX + 30 { f.x = desktop.minX - 20 }
            var dead = f.y > desktop.maxY + 10
            // uzaktaki küçük taneler pencerelere konmaz, yakındakiler kar yığınına karışır
            if !dead, f.bucket >= 2,
               tryLand(x: f.x, prevY: prevY, y: f.y, area: .pi * f.r * f.r * 0.6) {
                dead = true
            }
            if dead { flakes.swapAt(k, flakes.count - 1); flakes.removeLast() } else { flakes[k] = f; k += 1 }
        }
    }

    func stepChunks(_ dt: CGFloat) {
        var i = 0
        while i < chunks.count {
            var c = chunks[i]
            let prevY = c.y
            c.age += dt
            c.vy += gravity * dt
            c.vx *= (1 - 0.5 * dt)
            c.x += c.vx * dt
            c.y += c.vy * dt
            var dead = c.y > desktop.maxY + 40 || c.x < desktop.minX - 300 || c.x > desktop.maxX + 300
            if !dead, c.vy > 0,
               tryLand(x: c.x, prevY: prevY, y: c.y, area: .pi * c.r * c.r, ignore: c.age < c.ignoreFor ? c.ignore : 0) {
                dead = true
            }
            if dead { chunks.swapAt(i, chunks.count - 1); chunks.removeLast() } else { chunks[i] = c; i += 1 }
        }
    }

    // MARK: Ana adım

    func step(_ dt: CGFloat) {
        if time - clockEpoch > 2400 { clockEpoch += 2400 }
        let target = Snow.densities[clamp(intensity, 0, 2)]
        density += (target - density) * min(1, dt * 0.8)
        updateFocus(dt)
        if analytic { landStatistically(dt) } else { stepFlakes(dt) }
        stepChunks(dt)
        for w in wins where w.target {
            guard let cap = caps[w.id] else { continue }
            physics(cap, w, dt)
            emitSpill(cap, w)
            if time - cap.lastTouch < 3 { relax(cap) }
        }
        stepToys(dt)
        keepToys(dt)
        stepBowl(dt)
        stepCourses(dt)
        updateShy()
        updateDog(dt)
        stepHearts(dt)
    }

    func clearAll() {
        caps.removeAll()
        chunks.removeAll()
        dog = nil
        toys = []
    }
}
