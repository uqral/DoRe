// DoRe — köpeğin kulübesi. İki katman halinde çizilir: arkada kapının karanlık içi, önde duvarlar.
// Köpek ikisinin arasına girince kapıdan görünür, duvarların arkasında kalır.

import AppKit
import CoreText

struct Kennel {
    var floor: Int
    var x: CGFloat              // kapının ortası (Quartz)
    var y: CGFloat              // zemin çizgisi
    static let size = RealArt.shared?.kennelSize ?? CGSize(width: 140, height: 122)
    static let doorHalf: CGFloat = RealArt.shared.map { CGFloat($0.info.kennel.doorHalf) } ?? 25
    /// kapının tepesinin zeminden yüksekliği (pt)
    static let doorTop: CGFloat = RealArt.shared.map { CGFloat($0.info.kennel.doorTop) } ?? 61
    /// kapının alt eşiğinin kulübe resminin altından yüksekliği (pt): kulübe bu kadar aşağı oturur ki eşik zemine denk gelsin
    static let doorBottom: CGFloat = RealArt.shared.map { CGFloat($0.info.kennel.doorBottom) } ?? 0

    static let back: CGImage = RealArt.shared?.kennelBack ?? drawnBack
    static let front: CGImage = RealArt.shared?.kennelFront ?? drawnFront

    static let drawnBack: CGImage = draw { ctx in
        let door = doorPath()
        ctx.addPath(door)
        ctx.setFillColor(CGColor(red: 0.13, green: 0.07, blue: 0.05, alpha: 1))
        ctx.fillPath()
        // içerideki yastık
        ctx.addPath(DogArt.ellipse(70, 5, 24, 5))
        ctx.setFillColor(CGColor(red: 0.45, green: 0.20, blue: 0.22, alpha: 1))
        ctx.fillPath()
    }

    static let drawnFront: CGImage = draw { ctx in
        let wood = CGColor(red: 0.66, green: 0.33, blue: 0.20, alpha: 1)
        let woodDark = CGColor(red: 0.45, green: 0.21, blue: 0.13, alpha: 1)
        let roofC = CGColor(red: 0.30, green: 0.36, blue: 0.48, alpha: 1)
        let line = DogArt.line

        // gövde
        let body = CGPath(rect: CGRect(x: 16, y: 1, width: 108, height: 68), transform: nil)
        ctx.addPath(body); ctx.setFillColor(wood); ctx.fillPath()
        ctx.saveGState()
        ctx.addPath(body); ctx.clip()
        ctx.setStrokeColor(woodDark); ctx.setLineWidth(1)
        for y in stride(from: 12, to: 69, by: 11) {
            ctx.move(to: CGPoint(x: 16, y: CGFloat(y))); ctx.addLine(to: CGPoint(x: 124, y: CGFloat(y)))
        }
        ctx.strokePath()
        ctx.restoreGState()
        ctx.addPath(body); ctx.setStrokeColor(line); ctx.setLineWidth(2.2); ctx.strokePath()

        // çatı
        let roof = CGMutablePath()
        roof.move(to: CGPoint(x: 2, y: 60))
        roof.addLine(to: CGPoint(x: 70, y: 112))
        roof.addLine(to: CGPoint(x: 138, y: 60))
        roof.addLine(to: CGPoint(x: 128, y: 55))
        roof.addLine(to: CGPoint(x: 70, y: 98))
        roof.addLine(to: CGPoint(x: 12, y: 55))
        roof.closeSubpath()
        let gable = CGMutablePath()
        gable.move(to: CGPoint(x: 16, y: 66)); gable.addLine(to: CGPoint(x: 70, y: 101)); gable.addLine(to: CGPoint(x: 124, y: 66))
        gable.closeSubpath()
        ctx.addPath(gable); ctx.setFillColor(wood); ctx.fillPath()
        ctx.addPath(roof); ctx.setFillColor(roofC); ctx.fillPath()
        ctx.addPath(roof); ctx.setStrokeColor(line); ctx.setLineWidth(2.2); ctx.strokePath()

        // çatıdaki kar (kış teması)
        let snow = CGMutablePath()
        snow.move(to: CGPoint(x: 0, y: 59))
        snow.addQuadCurve(to: CGPoint(x: 70, y: 117), control: CGPoint(x: 30, y: 92))
        snow.addQuadCurve(to: CGPoint(x: 140, y: 59), control: CGPoint(x: 110, y: 92))
        snow.addQuadCurve(to: CGPoint(x: 131, y: 57), control: CGPoint(x: 137, y: 54))
        snow.addQuadCurve(to: CGPoint(x: 124, y: 60), control: CGPoint(x: 128, y: 52))
        snow.addLine(to: CGPoint(x: 70, y: 106))
        snow.addLine(to: CGPoint(x: 32, y: 74))
        snow.addQuadCurve(to: CGPoint(x: 24, y: 68), control: CGPoint(x: 29, y: 63))
        snow.addLine(to: CGPoint(x: 16, y: 62))
        snow.addQuadCurve(to: CGPoint(x: 0, y: 59), control: CGPoint(x: 7, y: 53))
        snow.closeSubpath()
        ctx.addPath(snow); ctx.setFillColor(snowWhite); ctx.fillPath()
        ctx.addPath(snow); ctx.setStrokeColor(CGColor(red: 0.55, green: 0.65, blue: 0.82, alpha: 1)); ctx.setLineWidth(1.2); ctx.strokePath()

        // kapı deliği (saydam) ve çerçevesi
        let door = doorPath()
        ctx.saveGState()
        ctx.setBlendMode(.clear)
        ctx.addPath(door); ctx.fillPath()
        ctx.restoreGState()
        ctx.addPath(door); ctx.setStrokeColor(woodDark); ctx.setLineWidth(4); ctx.strokePath()
        ctx.addPath(door); ctx.setStrokeColor(line); ctx.setLineWidth(1.4); ctx.strokePath()

        // kapının üstünde isim tabelası
        let plate = CGPath(roundedRect: CGRect(x: 53, y: 70, width: 34, height: 13), cornerWidth: 3, cornerHeight: 3, transform: nil)
        ctx.addPath(plate); ctx.setFillColor(CGColor(red: 0.97, green: 0.90, blue: 0.74, alpha: 1)); ctx.fillPath()
        ctx.addPath(plate); ctx.setStrokeColor(line); ctx.setLineWidth(1.1); ctx.strokePath()
        let font = CTFontCreateWithName("AvenirNext-Bold" as CFString, 9.5, nil)
        let text = NSAttributedString(string: "DoRe", attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(red: 0.45, green: 0.21, blue: 0.13, alpha: 1)])
        let tl = CTLineCreateWithAttributedString(text)
        let tb = CTLineGetBoundsWithOptions(tl, .useOpticalBounds)
        ctx.textPosition = CGPoint(x: 70 - tb.width / 2 - tb.minX, y: 76.5 - tb.height / 2 - tb.minY)
        CTLineDraw(tl, ctx)

        // dibinde biriken kar
        ctx.setFillColor(snowWhite)
        ctx.addPath(DogArt.ellipse(22, 2, 14, 5)); ctx.addPath(DogArt.ellipse(118, 2, 16, 6)); ctx.fillPath()
    }

    static func doorPath() -> CGPath {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 70 - doorHalf, y: 0))
        p.addLine(to: CGPoint(x: 70 - doorHalf, y: 36))
        p.addArc(center: CGPoint(x: 70, y: 36), radius: doorHalf, startAngle: .pi, endAngle: 0, clockwise: true)
        p.addLine(to: CGPoint(x: 70 + doorHalf, y: 0))
        p.closeSubpath()
        return p
    }

    static func draw(_ body: (CGContext) -> Void) -> CGImage {
        let px: CGFloat = 2
        let ctx = CGContext(data: nil, width: Int(size.width * px), height: Int(size.height * px), bitsPerComponent: 8,
                            bytesPerRow: 0, space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        ctx.setLineJoin(.round); ctx.setLineCap(.round)
        body(ctx)
        return ctx.makeImage()!
    }

    /// "Z" harfi (uykudayken kapıdan / başının üstünden çıkar).
    static let zImage: CGImage = {
        let px: CGFloat = 4, w: CGFloat = 12
        let ctx = CGContext(data: nil, width: Int(w * px), height: Int(w * px), bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: px, y: px)
        ctx.setLineJoin(.round); ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 2.5, y: 9.5)); ctx.addLine(to: CGPoint(x: 9.5, y: 9.5))
        ctx.addLine(to: CGPoint(x: 2.5, y: 2.5)); ctx.addLine(to: CGPoint(x: 9.5, y: 2.5))
        ctx.setStrokeColor(CGColor(red: 0.12, green: 0.18, blue: 0.35, alpha: 0.9)); ctx.setLineWidth(3.6); ctx.strokePath()
        ctx.move(to: CGPoint(x: 2.5, y: 9.5)); ctx.addLine(to: CGPoint(x: 9.5, y: 9.5))
        ctx.addLine(to: CGPoint(x: 2.5, y: 2.5)); ctx.addLine(to: CGPoint(x: 9.5, y: 2.5))
        ctx.setStrokeColor(CGColor(red: 0.92, green: 0.95, blue: 1, alpha: 1)); ctx.setLineWidth(1.8); ctx.strokePath()
        return ctx.makeImage()!
    }()
}
