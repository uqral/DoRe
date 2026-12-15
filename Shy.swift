// DoRe — önizlemede yoldan çekilme. Masaüstünde dışarıdaki köpek pencerelerin önünde çizilir, bu yüzden yazılan ya
// da okunan yeri örtebilir. İmleç üstüne gelince (okşanmak yerine) ya da klavyede yazı yazılırken öndeki pencereyi
// örtüyorsa oradan kaçar: hiçbir pencereyi örtmeyen en yakın boş yere koşar, yoksa kulübesine (pencerelerin
// arkasında) girer. Kaçtıktan sonra ve yazı sürdükçe bir süre (`shyUntil`) yerinden pek kıpırdamaz.
// Kilit ekranında devre dışıdır: orada okşanır.

import AppKit

extension Snow {
    /// Köpeğin ekranda kapladığı alan (Quartz, saydam kenarlar hariç; okşama paneliyle aynı), ayakları (x, y)'deyken.
    func dogBody(x: CGFloat, y: CGFloat) -> CGRect {
        let s = DogPanel.size
        return CGRect(x: x - s.width / 2, y: y - 3 - s.height, width: s.width, height: s.height)
    }

    /// Önizlemede köpek bir pencerenin içeriğini örtüyor mu (`only` verilirse yalnızca o pencereyi).
    func dogCovers(_ d: Dog, only: CGWindowID? = nil) -> Bool {
        guard !lockMode, d.alpha > 0.3, !dogLow(d) else { return false }
        let body = dogBody(x: d.x, y: d.y)
        // üstünde durduğu pencere ve öndekiler köpeği örter; köpek yalnızca arkadakilerin görünen yerini örter
        var front = 0
        if d.home != 0, let i = wins.firstIndex(where: { $0.id == d.home }) { front = i + 1 }
        guard front < wins.count else { return false }
        for i in front..<wins.count where only == nil || wins[i].id == only {
            let r = wins[i].frame.intersection(body)
            guard !r.isNull, r.width * r.height > body.width * body.height * 0.08 else { continue }
            if !covered(CGPoint(x: r.midX, y: r.midY), before: front) { return true }
        }
        return false
    }

    /// Her adımda: yazı yazılıyorsa ya da imleç üstündeyse ve bir şeyi örtüyorsa köpeği yoldan çeker.
    func updateShy() {
        guard !lockMode, let d = dog else { return }
        let typing = keyIdle < 0.5
        if typing { shyUntil = max(shyUntil, time + 4) }      // yazı sürdükçe sakin durur, üstüne gelmez
        guard d.surface != nil, !d.fading, !d.scared else { return }
        if typing, dogCovers(d, only: focusID == 0 ? nil : focusID) {
            shyUntil = time + 8
            shoo(d, from: nil)
            return
        }
        // imleç üstüne geldi: oyuncak getirirken ya da oyuncak elde tutulurken oyun sürüyor, kaçmaz
        guard dogBody(x: d.x, y: d.y).contains(mouse), ![.fetch, .carry].contains(d.act),
              !toys.contains(where: { $0.held }), dogCovers(d) else { return }
        shyUntil = time + 5
        shoo(d, from: mouse)
    }

    /// Köpeği yoldan çeker: pencereleri örtmeyen en yakın boş yere, yoksa kulübesine koşar. Dönen: kaçtı mı.
    @discardableResult
    func shoo(_ d: Dog, from cursor: CGPoint?) -> Bool {
        guard d.surface != nil, !d.fading, !floors.isEmpty else { return false }
        if d.scared { d.speed = max(d.speed, 420); return true }
        var fi = floorIndex(at: d.x) ?? 0
        if case .floor(let i)? = d.surface { fi = i }
        let f = floors[min(fi, floors.count - 1)]
        // imlecin öbür yanındaki yerler: oraya giderken yine imlecin altından geçer
        func cost(_ x: CGFloat) -> CGFloat {
            var c = abs(x - d.x)
            if let m = cursor, sgn(x - d.x) == sgn(m.x - d.x), abs(x - d.x) > abs(m.x - d.x) { c += 700 }
            return c
        }
        var best: (x: CGFloat, c: CGFloat)?
        var x = f.minX + 50
        while x <= f.maxX - 50 {
            defer { x += 16 }
            if let m = cursor, abs(x - m.x) < 170 { continue }
            let body = dogBody(x: x, y: f.y).insetBy(dx: 6, dy: 6)
            guard !wins.contains(where: { $0.frame.intersects(body) }) else { continue }
            let c = cost(x)
            if best == nil || c < best!.c { best = (x, c) }
        }
        d.scared = true
        d.focus = nil
        d.pending = nil
        let k = kennel(onFloor: fi) ?? kennel(for: d)
        if let k, best == nil || best!.c > cost(k.x) + 250 {
            setAct(d, .home)                         // kulübe pencerelerin arkasında: içeri girince hiçbir şeyi örtmez
        } else {
            let away: CGFloat = cursor.map { $0.x > d.x ? -1 : 1 } ?? d.dir
            d.fleeX = best?.x ?? clamp(d.x + away * 420, f.minX + 50, f.maxX - 50)
            setAct(d, .flee)
        }
        return true
    }
}
