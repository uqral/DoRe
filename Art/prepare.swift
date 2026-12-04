// DoRe — gerçekçi görsel hazırlayıcı (uygulamaya derlenmez).
// Codex'in düz pembe (#FF00FF) zeminde ürettiği resimleri (Art/src) alır: zemini siler, kareleri ayırır,
// köpeğin tuvaline (100×70 pt, 2 px/pt, ayaklar alttan 7 pt) hizalar ve Resources/ altına atlas + JSON yazar.
//
//   swiftc -O Art/prepare.swift -o "$TMPDIR/prepare" && "$TMPDIR/prepare" Art/src Resources

import AppKit

let args = CommandLine.arguments
let srcDir = args.count > 1 ? args[1] : "Art/src"
let outDir = args.count > 2 ? args[2] : "Resources"
let cs = CGColorSpaceCreateDeviceRGB()
let PX: CGFloat = 2                       // piksel / pt
/// Köpeğin ekrandaki büyüklüğü: tuval 100×70 birimdir, ekranda `dogScale` katı pt kaplar. Kareler retina ekranda
/// net kalsın diye birim başına `CPX` piksel çizilir. Kulübe de köpekle birlikte büyür. Uygulama ölçeği JSON'dan okur.
let dogScale: CGFloat = 1.5
let CPX = PX * dogScale
let canvasPt = CGSize(width: 100, height: 70)
let feetPt: CGFloat = 7

// MARK: Görüntü

struct Img {
    var w: Int, h: Int
    var p: [UInt8]                        // önçarpımlı RGBA, satır 0 = üst
    func a(_ x: Int, _ y: Int) -> Int { Int(p[(y * w + x) * 4 + 3]) }
    /// önçarpımsız parlaklık
    func luma(_ x: Int, _ y: Int) -> Double {
        let i = (y * w + x) * 4, al = Double(p[i + 3])
        guard al > 0 else { return 255 }
        return (0.3 * Double(p[i]) + 0.59 * Double(p[i + 1]) + 0.11 * Double(p[i + 2])) * 255 / al
    }
}

func load(_ path: String) -> Img {
    guard let ns = NSImage(contentsOfFile: path), let cg = ns.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
        fatalError("okunamadı: \(path)")
    }
    let w = cg.width, h = cg.height
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    let ptr = ctx.data!.bindMemory(to: UInt8.self, capacity: w * h * 4)
    return Img(w: w, h: h, p: Array(UnsafeBufferPointer(start: ptr, count: w * h * 4)))
}

func cgImage(_ im: Img) -> CGImage {
    var p = im.p
    return p.withUnsafeMutableBytes { buf in
        let ctx = CGContext(data: buf.baseAddress, width: im.w, height: im.h, bitsPerComponent: 8, bytesPerRow: im.w * 4,
                            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        return ctx.makeImage()!
    }
}

func save(_ img: CGImage, _ path: String) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: path))
}

/// Pembe zemini siler. Kenarda zeminle karışmış pikselleri zeminden ayırır, kalan pembeliği tüy rengine çeker.
func key(_ im: inout Img) {
    let w = im.w, h = im.h
    var a0 = [Double](repeating: 1, count: w * h)
    for k in 0..<(w * h) {
        let j = k * 4
        let m = max(0, min(Double(im.p[j]), Double(im.p[j + 2])) - Double(im.p[j + 1]))
        a0[k] = 1 - min(1, m / 235)
    }
    func nearBg(_ x: Int, _ y: Int) -> Bool {
        for dy in stride(from: -4, through: 4, by: 2) {
            for dx in stride(from: -4, through: 4, by: 2) {
                let yy = y + dy, xx = x + dx
                if yy >= 0 && yy < h && xx >= 0 && xx < w && a0[yy * w + xx] < 0.6 { return true }
            }
        }
        return false
    }
    for y in 0..<h {
        for x in 0..<w {
            let i = (y * w + x) * 4
            let r = Double(im.p[i]), g = Double(im.p[i + 1]), b = Double(im.p[i + 2])
            let m = max(0, min(r, b) - g)
            let al0 = a0[y * w + x]
            var fr = r, fg = g, fb = b
            if al0 > 0.02 && al0 < 1 { fr = (r - (1 - al0) * 255) / al0; fg = g / al0; fb = (b - (1 - al0) * 255) / al0 }
            fr = max(0, min(255, fr)); fg = max(0, min(255, fg)); fb = max(0, min(255, fb))
            if min(fr, fb) > fg { let e = min(fr, fb) - fg; fr -= e; fb -= e }
            if m > 6 && nearBg(x, y) && fr > fg + 8 {
                if fb >= fg * 0.97 && fr > fg + 70 { }                       // dil (kırmızı + mavi): dokunma
                else if fb > fg * 0.85 && fr < fg + 70 { fr = min(fr, fg + 10) } // beyaz tüy kenarındaki gül rengi hare → beyaz
                else { fg = max(fg, fr * 0.62); fb = min(fb, fg * 0.6) }       // fazla kızıl tüy ucu → zencefil
            }
            var al = max(0, min(1, (al0 - 0.12) / 0.88))
            if al < 0.03 { al = 0 }
            im.p[i] = UInt8(fr * al); im.p[i + 1] = UInt8(fg * al); im.p[i + 2] = UInt8(fb * al); im.p[i + 3] = UInt8(al * 255)
        }
    }
}

// MARK: Parçalar (her biri bir kare)

struct Blob {
    var minX: Int, minY: Int, maxX: Int, maxY: Int, area: Int
    var cx: Double { Double(minX + maxX) / 2 }
    var cy: Double { Double(minY + maxY) / 2 }
    mutating func add(_ o: Blob) {
        minX = min(minX, o.minX); minY = min(minY, o.minY); maxX = max(maxX, o.maxX); maxY = max(maxY, o.maxY); area += o.area
    }
}

/// Opak bölgeleri bulur; küçük kopuk parçaları (kuyruk ucu, tüy) en yakın büyük parçaya katar.
/// Dönen `owner[piksel]` her pikselin hangi kareye ait olduğunu söyler (-1: hiçbiri).
func split(_ im: Img, mask: (Int, Int) -> Bool) -> (owner: [Int32], blobs: [Blob]) {
    let w = im.w, h = im.h
    var label = [Int32](repeating: -1, count: w * h)
    var blobs: [Blob] = []
    var stack: [Int] = []
    for start in 0..<(w * h) where label[start] < 0 && mask(start % w, start / w) {
        let id = Int32(blobs.count)
        var b = Blob(minX: w, minY: h, maxX: 0, maxY: 0, area: 0)
        label[start] = id; stack.append(start)
        while let k = stack.popLast() {
            let x = k % w, y = k / w
            b.minX = min(b.minX, x); b.maxX = max(b.maxX, x); b.minY = min(b.minY, y); b.maxY = max(b.maxY, y); b.area += 1
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let xx = x + dx, yy = y + dy
                guard xx >= 0, xx < w, yy >= 0, yy < h else { continue }
                let n = yy * w + xx
                if label[n] < 0 && mask(xx, yy) { label[n] = id; stack.append(n) }
            }
        }
        blobs.append(b)
    }
    let maxArea = blobs.map(\.area).max() ?? 0
    var big: [Blob] = [], map = [Int32](repeating: -1, count: blobs.count)
    for (i, b) in blobs.enumerated() where b.area >= maxArea / 8 { map[i] = Int32(big.count); big.append(b) }
    let reach = max(w, h) / 25
    for (i, b) in blobs.enumerated() where map[i] < 0 && b.area >= 20 {
        for (j, g) in big.enumerated()
        where b.cx >= Double(g.minX - reach) && b.cx <= Double(g.maxX + reach) && b.cy >= Double(g.minY - reach) && b.cy <= Double(g.maxY + reach) {
            map[i] = Int32(j); big[j].add(b); break
        }
    }
    let owner = label.map { $0 < 0 ? Int32(-1) : map[Int($0)] }
    return (owner, big)
}

/// Kareleri okuma sırasına koyar: satır satır, soldan sağa.
func reading(_ blobs: [Blob], imgH: Int) -> [Int] {
    let byY = blobs.indices.sorted { blobs[$0].cy < blobs[$1].cy }
    var rows: [[Int]] = []
    for i in byY {
        if let last = rows.last?.last, blobs[i].cy - blobs[last].cy < Double(imgH) * 0.2 { rows[rows.count - 1].append(i) } else { rows.append([i]) }
    }
    return rows.flatMap { $0.sorted { blobs[$0].cx < blobs[$1].cx } }
}

/// Bir kareyi kendi pikselleriyle (komşu karelerden taşma olmadan) kırpar.
func extract(_ im: Img, _ owner: [Int32], _ id: Int, _ b: Blob) -> Img {
    let pad = 2
    let x0 = max(0, b.minX - pad), y0 = max(0, b.minY - pad), x1 = min(im.w - 1, b.maxX + pad), y1 = min(im.h - 1, b.maxY + pad)
    let w = x1 - x0 + 1, h = y1 - y0 + 1
    var out = Img(w: w, h: h, p: [UInt8](repeating: 0, count: w * h * 4))
    for y in 0..<h {
        for x in 0..<w {
            let s = (y + y0) * im.w + (x + x0)
            guard owner[s] == Int32(id) || (owner[s] < 0 && im.p[s * 4 + 3] > 0 && im.p[s * 4 + 3] < 128) else { continue }
            for c in 0..<4 { out.p[(y * w + x) * 4 + c] = im.p[s * 4 + c] }
        }
    }
    return out
}

/// Opaklığa göre ağırlık merkezi (x) ve en alt opak satır.
func anchor(_ im: Img) -> (cx: Double, bottom: Int, top: Int, left: Int, right: Int) {
    var sx = 0.0, sa = 0.0, bottom = 0, top = im.h, left = im.w, right = 0
    for y in 0..<im.h {
        for x in 0..<im.w where im.a(x, y) > 128 {
            sx += Double(x); sa += 1
            bottom = max(bottom, y); top = min(top, y); left = min(left, x); right = max(right, x)
        }
    }
    return (sa > 0 ? sx / sa : Double(im.w) / 2, bottom, top, left, right)
}

// MARK: Kareler

struct Frame { var img: CGImage; var mouth: CGPoint }

enum Facing { case side, front }

/// Bir resimdeki kareleri ayırır, ortak bir ölçekle tuvale yerleştirir.
/// `height`: kareler arasında ortanca yüksekliğin tuvaldeki karşılığı (pt).
/// `mass`: köpeğin kapladığı alanın karekökü (pt). Pozdan bağımsız bir boy ölçüsü: koşarken ve yürürken köpek aynı
/// büyüklükte kalır. `head`: burnun aranacağı dikey aralık (0 üst, 1 alt; köpeğin sınır kutusuna göre).
func frames(_ file: String, count: Int, mass: CGFloat, facing: Facing, head: ClosedRange<Double> = 0...0.55,
            lift: CGFloat = 0, breathe: Bool = false) -> [Frame] {
    var im = load("\(srcDir)/\(file)")
    key(&im)
    let (owner, blobs) = split(im) { x, y in im.a(x, y) > 128 }
    let order = reading(blobs, imgH: im.h)
    if order.count != count { print("  ! \(file): \(count) kare beklendi, \(order.count) bulundu") }
    let parts = order.prefix(count).map { extract(im, owner, $0, blobs[$0]) }
    let anchors = parts.map(anchor)
    let areas = parts.map { p in CGFloat((0..<(p.w * p.h)).reduce(0) { $0 + (p.p[$1 * 4 + 3] > 128 ? 1 : 0) }) }.sorted()
    var s = mass * CPX / areas[areas.count / 2].squareRoot()       // kaynak px → tuval px
    let maxW = (canvasPt.width - 2) * CPX, maxH = (canvasPt.height - feetPt - lift - 1) * CPX
    for a in anchors {
        s = min(s, maxW / CGFloat(a.right - a.left + 1), maxH / CGFloat(a.bottom - a.top + 1))
    }
    let hs = anchors.map { CGFloat($0.bottom - $0.top) * s / CPX }
    print("    \(file): boy \(hs.map { Int($0.rounded()) }) pt")
    var out: [Frame] = []
    for (part, a) in zip(parts, anchors) {
        let cw = Int(canvasPt.width * CPX), ch = Int(canvasPt.height * CPX)
        // ağırlık merkezi tuvalin ortasına, ama hiçbir yer tuvalden taşmasın
        var ox = canvasPt.width * CPX / 2 - CGFloat(a.cx) * s
        ox = min(max(ox, CPX - CGFloat(a.left) * s), CGFloat(cw) - CPX - CGFloat(a.right + 1) * s)
        let oy = (feetPt + lift) * CPX - CGFloat(part.h - 1 - a.bottom) * s       // y yukarı: en alt opak satır ayak çizgisine
        let src = cgImage(part)
        func draw(_ sy: CGFloat) -> CGImage {
            let ctx = CGContext(data: nil, width: cw, height: ch, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.interpolationQuality = .high
            let base = oy + CGFloat(part.h - 1 - a.bottom) * s
            ctx.draw(src, in: CGRect(x: ox, y: base - (base - oy) * sy, width: CGFloat(part.w) * s, height: CGFloat(part.h) * s * sy))
            return ctx.makeImage()!
        }
        // ağız: yandan bakışta en sağdaki koyu (burun) nokta, karşıdan bakışta ortadaki koyu bölge
        func toCanvas(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: (ox + CGFloat(x) * s) / CPX, y: (oy + CGFloat(part.h - 1) * s - CGFloat(y) * s) / CPX)
        }
        var mouth = CGPoint(x: canvasPt.width / 2 + 20, y: 30)
        switch facing {
        case .side:
            let x0 = a.left + (a.right - a.left) * 55 / 100
            let hh = Double(a.bottom - a.top)
            let y0 = a.top + Int(hh * head.lowerBound), y1 = a.top + Int(hh * head.upperBound)
            var best = -1, ys = 0.0, n = 0.0
            for x in stride(from: a.right, through: x0, by: -1) {
                for y in y0...y1 where part.a(x, y) > 200 && part.luma(x, y) < 55 {
                    if best < 0 { best = x }
                    if x >= best - 6 { ys += Double(y); n += 1 }
                }
                if best >= 0 && x < best - 6 { break }
            }
            if n > 0 {
                let nose = toCanvas(Double(best), ys / n)
                mouth = CGPoint(x: nose.x - 4, y: nose.y - 4)
            }
        case .front:
            // yüzün ortası: başın (üst kısım) solu ile sağı arası; kuyruk sağa taştığı için kutunun ortası olmaz
            let hh = a.bottom - a.top
            var fl = Int.max, frr = Int.min
            for y in (a.top + hh / 8)...(a.top + hh * 3 / 10) {
                for x in a.left...a.right where part.a(x, y) > 128 { fl = min(fl, x); frr = max(frr, x) }
            }
            let mid = (fl + frr) / 2, half = max(2, (frr - fl) / 9)
            var xs = 0.0, ys = 0.0, n = 0.0
            for y in a.top...(a.top + hh * 45 / 100) {
                for x in (mid - half)...(mid + half) where part.a(x, y) > 200 && part.luma(x, y) < 55 {
                    xs += Double(x); ys += Double(y); n += 1
                }
            }
            if n > 0 { let nose = toCanvas(xs / n, ys / n); mouth = CGPoint(x: nose.x, y: nose.y - 8) }
        }
        out.append(Frame(img: draw(1), mouth: mouth))
        if breathe { out.append(Frame(img: draw(1.03), mouth: mouth)) }
    }
    return out
}

// MARK: Kulübe

struct KennelOut { var back: CGImage, front: CGImage, size: CGSize, doorHalf: CGFloat, doorTop: CGFloat, doorBottom: CGFloat }

func kennel(_ file: String, doorWidthPt: CGFloat) -> KennelOut {
    var im = load("\(srcDir)/\(file)")
    key(&im)
    let (_, blobs) = split(im) { x, y in im.a(x, y) > 128 }
    let k = blobs.max { $0.area < $1.area }!
    // kapının karanlık içi: kulübenin alt yarısında, ortada, en büyük koyu bölge
    let (dOwner, dark) = split(im) { x, y in
        x >= k.minX && x <= k.maxX && y >= k.minY && y <= k.maxY && im.a(x, y) > 200 && im.luma(x, y) < 48
    }
    let kw = Double(k.maxX - k.minX)
    let cands = dark.enumerated().filter { _, d in
        abs(d.cx - Double(k.minX + k.maxX) / 2) < kw * 0.18 && d.maxY > k.minY + (k.maxY - k.minY) * 55 / 100
    }
    guard let (di, door) = cands.max(by: { $0.1.area < $1.1.area }) else { fatalError("kapı bulunamadı") }
    // her satırda koyu bölgenin solu ile sağı arası delik (içerideki minder vb. de dahil)
    var hole = [Bool](repeating: false, count: im.w * im.h)
    var widest = 0, doorCx = 0.0
    for y in door.minY...door.maxY {
        var l = Int.max, r = Int.min
        for x in door.minX...door.maxX where dOwner[y * im.w + x] == Int32(di) { l = min(l, x); r = max(r, x) }
        guard l <= r else { continue }
        for x in l...r { hole[y * im.w + x] = true }
        if r - l > widest { widest = r - l; doorCx = Double(l + r) / 2 }
    }
    var front = im
    for i in 0..<(im.w * im.h) where hole[i] { for c in 0..<4 { front.p[i * 4 + c] = 0 } }
    let s = doorWidthPt * PX / CGFloat(widest)
    let halfW = max(doorCx - Double(k.minX), Double(k.maxX) - doorCx) + 2
    let size = CGSize(width: (CGFloat(halfW * 2) * s / PX).rounded(.up), height: (CGFloat(k.maxY - k.minY + 1) * s / PX).rounded(.up))
    func place(_ src: Img) -> CGImage {
        let ctx = CGContext(data: nil, width: Int(size.width * PX), height: Int(size.height * PX), bitsPerComponent: 8,
                            bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        let x = size.width * PX / 2 - CGFloat(doorCx) * s
        let y = -CGFloat(src.h - 1 - k.maxY) * s
        ctx.draw(cgImage(src), in: CGRect(x: x, y: y, width: CGFloat(src.w) * s, height: CGFloat(src.h) * s))
        return ctx.makeImage()!
    }
    return KennelOut(back: place(im), front: place(front), size: size, doorHalf: CGFloat(widest) * s / PX / 2,
                     doorTop: CGFloat(k.maxY - door.minY) * s / PX, doorBottom: CGFloat(k.maxY - door.maxY) * s / PX)
}

/// Tek nesneli resmi (top, simge) kırpıp kare bir tuvale sığdırır.
func single(_ file: String, px: Int, margin: CGFloat) -> CGImage {
    var im = load("\(srcDir)/\(file)")
    key(&im)
    let (owner, blobs) = split(im) { x, y in im.a(x, y) > 128 }
    let i = blobs.indices.max { blobs[$0].area < blobs[$1].area }!
    let part = extract(im, owner, i, blobs[i])
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    let avail = CGFloat(px) * (1 - margin * 2)
    let s = avail / CGFloat(max(part.w, part.h))
    let w = CGFloat(part.w) * s, h = CGFloat(part.h) * s
    ctx.draw(cgImage(part), in: CGRect(x: (CGFloat(px) - w) / 2, y: (CGFloat(px) - h) / 2, width: w, height: h))
    return ctx.makeImage()!
}

/// Tek nesneli resmi (oyuncak) sıkı kırpar, en boyunu koruyarak `lengthPt` genişliğe, pt başına `TPX` piksele ölçekler.
/// Uygulama boyutu piksel / TPX olarak okur.
let TPX: CGFloat = 3
func object(_ file: String, lengthPt: CGFloat) -> CGImage {
    var im = load("\(srcDir)/\(file)")
    key(&im)
    let (owner, blobs) = split(im) { x, y in im.a(x, y) > 128 }
    let i = blobs.indices.max { blobs[$0].area < blobs[$1].area }!
    return fit(extract(im, owner, i, blobs[i]), widthPt: lengthPt)
}

func fit(_ part: Img, widthPt: CGFloat) -> CGImage {
    let a = anchor(part)
    let s = widthPt * TPX / CGFloat(a.right - a.left + 1)
    let w = Int((CGFloat(a.right - a.left + 1) * s).rounded(.up)) + 2, h = Int((CGFloat(a.bottom - a.top + 1) * s).rounded(.up)) + 2
    let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(cgImage(part), in: CGRect(x: 1 - CGFloat(a.left) * s, y: 1 - CGFloat(part.h - 1 - a.bottom) * s,
                                       width: CGFloat(part.w) * s, height: CGFloat(part.h) * s))
    return ctx.makeImage()!
}

/// İki nesneli resim (boş ve dolu mama kabı): soldaki ve sağdaki aynı ölçekle, alt kenarları hizalı kırpılır.
func pair(_ file: String, widthPt: CGFloat) -> (CGImage, CGImage) {
    var im = load("\(srcDir)/\(file)")
    key(&im)
    let (owner, blobs) = split(im) { x, y in im.a(x, y) > 128 }
    let two = blobs.indices.sorted { blobs[$0].area > blobs[$1].area }.prefix(2).sorted { blobs[$0].cx < blobs[$1].cx }
    let parts = two.map { extract(im, owner, $0, blobs[$0]) }
    let an = parts.map(anchor)
    let wMax = an.map { $0.right - $0.left + 1 }.max()!, hMax = an.map { $0.bottom - $0.top + 1 }.max()!
    let s = widthPt * TPX / CGFloat(wMax)
    let w = Int((CGFloat(wMax) * s).rounded(.up)) + 2, h = Int((CGFloat(hMax) * s).rounded(.up)) + 2
    func place(_ part: Img, _ a: (cx: Double, bottom: Int, top: Int, left: Int, right: Int)) -> CGImage {
        let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        let ox = (CGFloat(w) - CGFloat(a.right - a.left + 1) * s) / 2 - CGFloat(a.left) * s
        ctx.draw(cgImage(part), in: CGRect(x: ox, y: 1 - CGFloat(part.h - 1 - a.bottom) * s,
                                           width: CGFloat(part.w) * s, height: CGFloat(part.h) * s))
        return ctx.makeImage()!
    }
    return (place(parts[0], an[0]), place(parts[1], an[1]))
}

// MARK: Çalıştır

try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)
var all: [Frame] = []
var groups: [String: [Int]] = [:]
func add(_ name: String, _ fs: [Frame]) {
    groups[name] = Array(all.count..<(all.count + fs.count))
    all += fs
    print("  \(name): \(fs.count) kare")
}
print("→ kareler")
let side: CGFloat = 40           // yandan görünüşte köpeğin "kütlesi" (pt)
add("run", frames("run.png", count: 6, mass: side, facing: .side))
add("walk", frames("walk.png", count: 6, mass: side, facing: .side))
add("jump", frames("jump.png", count: 1, mass: side, facing: .side, lift: 2))
add("bow", frames("bow.png", count: 2, mass: side, facing: .side, head: 0.25...0.85))
add("dig", frames("dig.png", count: 2, mass: side, facing: .side, head: 0.3...0.95))
add("lie", frames("lie.png", count: 1, mass: side * 0.92, facing: .side, head: 0.3...1.0, breathe: true))
add("front", frames("front.png", count: 4, mass: side * 0.98, facing: .front))
add("eat", frames("eat.png", count: 2, mass: side, facing: .side, head: 0.3...1.0))
add("chew", frames("chew.png", count: 2, mass: side * 0.97, facing: .side, head: 0.0...0.7))

let cw = Int(canvasPt.width * CPX), ch = Int(canvasPt.height * CPX)
let actx = CGContext(data: nil, width: cw * all.count, height: ch, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                     bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
for (i, f) in all.enumerated() { actx.draw(f.img, in: CGRect(x: i * cw, y: 0, width: cw, height: ch)) }
save(actx.makeImage()!, "\(outDir)/dore_atlas.png")

print("→ kulübe")
let kn = kennel("kennel.png", doorWidthPt: 46 * dogScale)
save(kn.back, "\(outDir)/kennel_back.png")
save(kn.front, "\(outDir)/kennel_front.png")
print("  boyut \(kn.size), kapı yarı genişliği \(kn.doorHalf), kapı üstü \(kn.doorTop), kapı altı \(kn.doorBottom)")

print("→ top ve simge")
save(single("ball.png", px: 68, margin: 0.03), "\(outDir)/ball.png")
save(single("sit.png", px: 1024, margin: 0.02), "\(outDir)/dore_icon.png")

print("→ oyuncaklar ve mama kabı (\(Int(TPX)) px/pt)")
for (file, length) in [("rope", 56), ("frisbee", 40), ("bone", 40)] as [(String, CGFloat)] {
    if FileManager.default.fileExists(atPath: "\(srcDir)/\(file).png") { save(object("\(file).png", lengthPt: length), "\(outDir)/\(file).png") }
}
if FileManager.default.fileExists(atPath: "\(srcDir)/bowl.png") {
    let (empty, full) = pair("bowl.png", widthPt: 52)
    save(empty, "\(outDir)/bowl_empty.png")
    save(full, "\(outDir)/bowl_full.png")
}

func r1(_ v: CGFloat) -> Double { (Double(v) * 10).rounded() / 10 }
let json: [String: Any] = [
    "pxPerPt": Double(PX), "scale": Double(dogScale), "canvas": [Double(canvasPt.width), Double(canvasPt.height)], "count": all.count,
    "groups": groups,
    "mouth": all.map { [r1($0.mouth.x), r1($0.mouth.y)] },
    "kennel": ["size": [Double(kn.size.width), Double(kn.size.height)], "doorHalf": r1(kn.doorHalf),
               "doorTop": r1(kn.doorTop), "doorBottom": r1(kn.doorBottom)],
]
let data = try! JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
try! data.write(to: URL(fileURLWithPath: "\(outDir)/dore.json"))
print("✓ \(outDir)/ hazır (\(all.count) kare)")
