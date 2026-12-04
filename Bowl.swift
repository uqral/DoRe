// DoRe — mama kabı: kulübenin yanında durur. Tıklayınca mama dolar; köpek nerede olursa olsun (kulübede uyurken bile)
// koşup gelir, kabın başında yer, bitirince dudaklarını yalayıp mutlu mutlu oturur. Kap uzun süre boş kalırsa
// ara sıra gelip başını yana eğerek bakar.

import AppKit

final class Bowl {
    var floor: Int
    var x: CGFloat                      // kabın ortası (Quartz)
    var y: CGFloat                      // zemin çizgisi
    var food: CGFloat = 0               // 0 boş … 1 dolu
    var shown: CGFloat = 0              // ekranda görünen doluluk (dolarken yumuşakça artar)
    var emptiedAt: Double = -1e9
    var beggedAt: Double = -1e9
    init(floor: Int, x: CGFloat, y: CGFloat) { self.floor = floor; self.x = x; self.y = y }

    static let size: CGSize = RealArt.shared?.object("bowl_empty")?.1 ?? CGSize(width: 50, height: 26)
    static let empty: CGImage = RealArt.shared?.object("bowl_empty")?.0 ?? drawn(full: false)
    static let full: CGImage = RealArt.shared?.object("bowl_full")?.0 ?? drawn(full: true)

    static func drawn(full: Bool) -> CGImage {
        Toy.draw(CGSize(width: 50, height: 26)) { ctx in
            let green = CGColor(red: 0.08, green: 0.36, blue: 0.20, alpha: 1)
            if full {
                ctx.setFillColor(CGColor(red: 0.55, green: 0.33, blue: 0.16, alpha: 1))
                ctx.fillEllipse(in: CGRect(x: 7, y: 13, width: 36, height: 12))
                ctx.setFillColor(CGColor(red: 0.42, green: 0.24, blue: 0.11, alpha: 1))
                for (x, y) in [(14, 19), (22, 22), (30, 20), (37, 18), (19, 16), (27, 15)] as [(CGFloat, CGFloat)] {
                    ctx.fillEllipse(in: CGRect(x: x, y: y, width: 4.5, height: 3.5))
                }
            }
            ctx.setFillColor(green)
            let body = CGMutablePath()
            body.move(to: CGPoint(x: 2, y: 16)); body.addLine(to: CGPoint(x: 48, y: 16))
            body.addLine(to: CGPoint(x: 44, y: 2)); body.addLine(to: CGPoint(x: 6, y: 2)); body.closeSubpath()
            ctx.addPath(body); ctx.fillPath()
            ctx.setStrokeColor(CGColor(red: 0.96, green: 0.93, blue: 0.84, alpha: 1)); ctx.setLineWidth(2)
            ctx.strokeEllipse(in: CGRect(x: 3, y: 12, width: 44, height: 8))
        }
    }
}

extension Snow {
    /// Her kulübenin solunda, kapının biraz uzağında bir kap durur.
    func setUpBowl() {
        bowls = kennels.compactMap { k in
            guard k.floor < floors.count else { return nil }
            let f = floors[k.floor]
            var x = k.x - Kennel.size.width / 2 - Bowl.size.width / 2 - 26
            if x < f.minX + 40 { x = k.x + Kennel.size.width / 2 + Bowl.size.width / 2 + 26 }
            return Bowl(floor: k.floor, x: x, y: f.y)
        }
    }

    /// Kabı doldurur ve köpeği çağırır (kap başka ekrandaysa köpek oraya geçer).
    func fillBowl(_ b: Bowl) {
        guard b.food < 0.9 else { return }
        b.food = 1
        guard let d = dog, !d.fading else { return }
        switch d.act {
        case .eat, .toBowl: return
        case .inside: d.actDur = min(d.actDur, d.actT + 0.4)            // uyanıp kapıdan bakar, sonra çıkar
        case .peek: d.actDur = min(d.actDur, d.actT + 0.5)
        case .enter: break
        default:
            d.bowl = b
            guard d.surface != nil else { d.pending = .toBowl; return }  // havadaysa inince gider
            dropToy(d)
            d.focus = nil
            setAct(d, .toBowl)
        }
    }

    /// Köpeğin kabın başında durduğu yer: ağzı kabın ortasına gelsin.
    func bowlStand(_ b: Bowl, side: CGFloat) -> CGFloat {
        let A = DogArt.shared
        let m = A.mouth[clamp(A.eat[0], 0, A.mouth.count - 1)]
        let reach = (m.x - DogArt.canvas.width / 2) * DogArt.scale
        return b.x - side * (reach - Bowl.size.width * 0.12)
    }

    func stepBowl(_ dt: CGFloat) {
        for b in bowls { b.shown += (b.food - b.shown) * min(1, dt * (b.food > b.shown ? 5 : 3)) }
    }
}

// MARK: - Mama kabına tıklamak için görünmez küçük pencere

final class BowlPanel: NSPanel {
    static var size: NSSize { NSSize(width: (Bowl.size.width + 8).rounded(), height: (Bowl.size.height + 8).rounded()) }
    init(snow: Snow) {
        view = BowlView(snow: snow)
        super.init(contentRect: NSRect(origin: .zero, size: BowlPanel.size),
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
    let view: BowlView
    /// panelin üstünde durduğu kap
    var bowl: Bowl? { get { view.bowl } set { view.bowl = newValue } }
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class BowlView: NSView {
    unowned let snow: Snow
    var bowl: Bowl?
    init(snow: Snow) {
        self.snow = snow
        super.init(frame: NSRect(origin: .zero, size: BowlPanel.size))
        wantsLayer = true
        layer?.backgroundColor = CGColor(gray: 0, alpha: 0.01)     // tamamen saydam olursa tıklama geçer
        layer?.cornerRadius = 12
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .cursorUpdate],
                                       owner: self, userInfo: nil))
    }
    required init?(coder: NSCoder) { fatalError() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func cursorUpdate(with event: NSEvent) { NSCursor.pointingHand.set() }
    override func mouseDown(with event: NSEvent) { if let b = bowl { snow.fillBowl(b) } }
}
