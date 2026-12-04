// DoRe — gerçekçi görseller. Codex'in ürettiği resimlerden `Art/prepare.swift` ile hazırlanır, uygulama paketinin
// Resources klasöründen okunur. Dosyalar yoksa (ör. elle derlenmiş bir ikili) uygulama eski çizimlere döner.

import AppKit

struct RealArt {
    struct Info: Decodable {
        struct KennelInfo: Decodable { let size: [Double]; let doorHalf: Double; let doorTop: Double; let doorBottom: Double }
        let pxPerPt: Double
        let scale: Double?              // köpeğin ekrandaki büyüklüğü (tuval birimi başına pt)
        let canvas: [Double]
        let count: Int
        let groups: [String: [Int]]
        let mouth: [[Double]]
        let kennel: KennelInfo
    }

    let info: Info
    let atlas: CGImage
    let kennelBack: CGImage
    let kennelFront: CGImage
    let ball: CGImage?
    let icon: CGImage?
    /// oyuncaklar ve mama kabı: Art/prepare.swift pt başına `objPx` piksel yazar
    let objects: [String: CGImage]
    static let objPx: CGFloat = 3

    static let shared: RealArt? = load()

    static func image(_ name: String) -> CGImage? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "png"),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(src, 0, nil)
    }

    private static func load() -> RealArt? {
        guard let url = Bundle.main.url(forResource: "dore", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let info = try? JSONDecoder().decode(Info.self, from: data),
              let atlas = image("dore_atlas"), let kb = image("kennel_back"), let kf = image("kennel_front"),
              info.mouth.count == info.count, atlas.width % info.count == 0 else { return nil }
        var objects: [String: CGImage] = [:]
        for name in ["rope", "frisbee", "bone", "bowl_empty", "bowl_full"] { objects[name] = image(name) }
        return RealArt(info: info, atlas: atlas, kennelBack: kb, kennelFront: kf, ball: image("ball"), icon: image("dore_icon"),
                       objects: objects)
    }

    func group(_ name: String) -> [Int] { info.groups[name] ?? [] }
    /// Hazır bir nesne görseli ve ekrandaki boyutu (pt).
    func object(_ name: String) -> (CGImage, CGSize)? {
        guard let img = objects[name] else { return nil }
        return (img, CGSize(width: CGFloat(img.width) / RealArt.objPx, height: CGFloat(img.height) / RealArt.objPx))
    }
    var kennelSize: CGSize { CGSize(width: info.kennel.size[0], height: info.kennel.size[1]) }
}
