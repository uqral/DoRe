// DoRe — ortak sabitler, yardımcılar ve veri tipleri.

import AppKit
import QuartzCore

let colW: CGFloat = 2          // kar yükseklik haritasında bir sütunun genişliği (pt)
let maxSnow: Float = 32        // bir pencerenin üstünde birikebilecek en fazla kar (pt)
let gravity: CGFloat = 1400    // yerçekimi (pt/s²)
let edgeCols = 17              // kenardaki "omuz" bölgesi (sütun): buradan taşan kar aşağı dökülür

@inline(__always) func rnd(_ a: CGFloat, _ b: CGFloat) -> CGFloat { CGFloat.random(in: a...b) }
@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
@inline(__always) func easeOut(_ p: CGFloat) -> CGFloat { let q = clamp(p, 0, 1); return 1 - (1 - q) * (1 - q) }
@inline(__always) func smooth01(_ p: CGFloat) -> CGFloat { let q = clamp(p, 0, 1); return q * q * (3 - 2 * q) }
@inline(__always) func sgn(_ v: CGFloat) -> CGFloat { v > 0 ? 1 : (v < 0 ? -1 : 0) }

let browserPrefixes = [
    "com.apple.Safari", "com.apple.SafariTechnologyPreview",
    "com.google.Chrome", "org.chromium.Chromium",
    "org.mozilla.", "com.microsoft.edgemac", "com.brave.Browser",
    "com.operasoftware.Opera", "com.vivaldi.Vivaldi",
    "company.thebrowser.", "app.zen-browser.", "com.kagi.kagimacOS",
    "ai.perplexity.comet", "com.openai.atlas", "net.waterfox.", "org.torproject.",
]

let rgb = CGColorSpaceCreateDeviceRGB()
let snowWhite = CGColor(red: 0.985, green: 0.99, blue: 1.0, alpha: 1)

// MARK: - Çalışma ayarları (ölçüm için ortam değişkenleriyle değiştirilebilir)

enum RendererKind: String { case metal, layers }

enum Settings {
    static let env = ProcessInfo.processInfo.environment
    /// KAR_RENDERER=layers|metal  (varsayılan: layers — ölçümlerde toplam enerji en düşük;
    /// metal uygulamanın CPU'sunu azaltır ama tam ekran yüzeyi WindowServer'a daha çok iş çıkarır)
    static var renderer: RendererKind = RendererKind(rawValue: env["KAR_RENDERER"] ?? "") ?? .layers
    /// KAR_POLL=fixed → pencereleri eskisi gibi sabit 30 Hz'de oku (karşılaştırma için)
    static let fixedPolling = env["KAR_POLL"] == "fixed"
    /// KAR_FPS=30|60 → kare hızını zorla (varsayılan: sakinken 30, hareket varken 60)
    static let fpsOverride: Int? = Int(env["KAR_FPS"] ?? "")
    /// KAR_SCALE=1|2 → Metal yüzeyinin piksel yoğunluğu (varsayılan: ekranınki)
    static let debug = env["KAR_DEBUG"] != nil
    static let metalScale: CGFloat? = Double(env["KAR_SCALE"] ?? "").map { CGFloat($0) }
}

// MARK: - Önceden çizilmiş kar tanesi görüntüleri (katman çizicisi için)

final class Sprites {
    static let pad: CGFloat = 1.6
    private var cache: [Int: CGImage] = [:]
    func dot(r: CGFloat, alpha: CGFloat, halo: CGFloat) -> CGImage {
        let rq = (r * 4).rounded() / 4
        let key = Int(rq * 4) << 16 | Int(alpha * 20) << 8 | Int(halo * 20)
        if let img = cache[key] { return img }
        let side = (rq + Sprites.pad) * 2
        let px = max(2, Int((side * 2).rounded(.up)))
        let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: CGFloat(px) / side, y: CGFloat(px) / side)
        let c = side / 2, h = rq + 0.9
        ctx.setFillColor(CGColor(red: 0.05, green: 0.1, blue: 0.25, alpha: halo))
        ctx.fillEllipse(in: CGRect(x: c - h, y: c - h - 0.4, width: h * 2, height: h * 2))
        ctx.setFillColor(CGColor(red: 0.985, green: 0.99, blue: 1, alpha: alpha))
        ctx.fillEllipse(in: CGRect(x: c - rq, y: c - rq, width: rq * 2, height: rq * 2))
        let img = ctx.makeImage()!
        cache[key] = img
        return img
    }
}
let sprites = Sprites()

// MARK: - Veri tipleri

struct Flake {              // yalnızca katman çizicisinde (Metal'de taneler GPU'da hesaplanır)
    var x: CGFloat, y: CGFloat
    var vy: CGFloat
    var r: CGFloat
    var bucket: Int         // 0 = uzak (küçük, sönük) … 5 = yakın
    var phase: CGFloat
    var sway: CGFloat
    var freq: CGFloat
}

struct Chunk {              // pencereden düşen / köpeğin savurduğu kar topağı
    var x: CGFloat, y: CGFloat
    var vx: CGFloat, vy: CGFloat
    var r: CGFloat
    var age: CGFloat = 0
    var ignore: CGWindowID = 0      // kısa süre bu pencereye geri konmasın
    var ignoreFor: CGFloat = 0.45
}

struct Sample { var t: Double; var x: CGFloat; var y: CGFloat }

struct Win: Equatable {
    let id: CGWindowID
    let frame: CGRect       // Quartz global koordinatları (sol üst köşe orijin, y aşağı)
    let target: Bool        // üstünde kar birikebilir mi
    var pid: pid_t = 0
}

/// Odak değişince kar yağışının yumuşakça gizlendiği / geri geldiği pencere alanı.
struct FocusFade { var id: CGWindowID; var rect: CGRect; var hide: CGFloat }
