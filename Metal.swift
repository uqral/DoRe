// DoRe — Metal çizici: kar taneleri GPU'da formülle hesaplanır (CPU her karede yalnızca birkaç sayı gönderir).

import AppKit
import Metal
import QuartzCore
import simd

private let snowShaderSource = """
#include <metal_stdlib>
using namespace metal;

struct VOut {
    float4 pos [[position]];
    float2 p;
    float r;
    float a;
    float halo;
};

static float hsh(uint x) {
    x ^= x >> 16; x *= 0x7feb352du; x ^= x >> 15; x *= 0x846ca68bu; x ^= x >> 16;
    return float(x) * (1.0 / 4294967296.0);
}

constant float2 corners[4] = { float2(-1, -1), float2(1, -1), float2(-1, 1), float2(1, 1) };

// u[0] = (genişlik, yükseklik, zaman, rüzgâr kayması)
// u[1] = (yoğunluk, tane sayısı, yağışın başladığı an, durduğu an)
// u[2] = odak alanlarının gizlenme miktarları, u[3] = (odak alanı sayısı, pencere sayısı, -, -)
// u[4..7] = odak alanları (x, y, w, h), u[8..23] = kar konan pencereler
static float focusFactor(constant float4* u, float2 p) {
    float f = 1.0;
    uint n = uint(u[3].x);
    for (uint k = 0; k < n; k++) {
        float4 r = u[4 + k];
        float2 d = max(max(r.xy - p, p - (r.xy + r.zw)), float2(0.0));
        float inside = 1.0 - smoothstep(0.0, 10.0, length(d));
        f *= 1.0 - u[2][k] * inside;
    }
    return f;
}

static bool landed(constant float4* u, float2 p) {
    uint n = uint(u[3].y);
    for (uint k = 0; k < n; k++) {
        float4 r = u[8 + k];
        if (p.x >= r.x && p.x < r.x + r.z && p.y >= r.y && p.y < r.y + r.w) return true;
    }
    return false;
}

static VOut makeQuad(float2 c, float r, float a, float halo, uint vid, float2 size) {
    VOut o;
    float R = r + 2.0;
    float2 q = corners[vid] * R;
    float2 p = c + q;
    o.pos = float4(p.x / size.x * 2.0 - 1.0, 1.0 - p.y / size.y * 2.0, 0.0, 1.0);
    o.p = q; o.r = r; o.a = a; o.halo = halo;
    return o;
}

static VOut offscreenVertex() {
    VOut o;
    o.pos = float4(-9.0, -9.0, 0.0, 1.0);
    o.p = float2(0.0); o.r = 0.0; o.a = 0.0; o.halo = 0.0;
    return o;
}

vertex VOut flakeVertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant float4* u [[buffer(0)]]) {
    float2 size = u[0].xy;
    float time = u[0].z;
    if (iid >= uint(u[1].y) || hsh(iid * 4241u + 19u) >= u[1].x) return offscreenVertex();
    float b = floor(hsh(iid * 7919u + 17u) * 6.0);
    float d = (b + 0.5) / 6.0;
    float vy = 34.0 + d * 72.0 + (hsh(iid * 31u + 3u) - 0.5) * 16.0;
    float T = (size.y + 44.0) / vy;
    float off = hsh(iid * 131u + 7u) * T;
    float tt = time + off;
    float cyc = floor(tt / T);
    float start = cyc * T - off;
    if (start < u[1].z || start > u[1].w) return offscreenVertex();
    float y = -22.0 + vy * (tt - cyc * T);
    uint ci = uint(int(cyc) + 100000);
    float W = size.x + 60.0;
    float sway = 8.0 + 22.0 * hsh(iid * 977u + 11u);
    float freq = 0.5 + 1.1 * hsh(iid * 1663u + 5u);
    float ph = 6.2831853 * hsh(iid * 3571u + 13u);
    float x = hsh((iid * 2654435761u) ^ (ci * 40503u + 1u)) * W + u[0].w * (0.4 + b / 5.0) + sway / freq * sin(time * freq + ph);
    x = x - floor(x / W) * W - 30.0;
    float2 p = float2(x, y);
    if (b >= 2.0 && landed(u, p)) return offscreenVertex();     // yakındaki taneler pencerelerin karına kondu
    float f = focusFactor(u, p);
    if (f < 0.004) return offscreenVertex();
    return makeQuad(p, 0.9 + d * 2.5, (0.55 + b / 5.0 * 0.45) * f, 0.2 * f, vid, size);
}

vertex VOut spriteVertex(uint vid [[vertex_id]], uint iid [[instance_id]], constant float4* u [[buffer(0)]],
                         const device float4* s [[buffer(1)]]) {
    float4 q = s[iid];
    return makeQuad(q.xy, q.z, 1.0, q.w, vid, u[0].xy);
}

fragment float4 snowFragment(VOut in [[stage_in]]) {
    float d = length(in.p);
    float core = 1.0 - smoothstep(in.r - 0.55, in.r + 0.55, d);
    float dh = length(in.p - float2(0.0, 0.45));
    float halo = (1.0 - smoothstep(in.r + 0.2, in.r + 1.5, dh)) * in.halo;
    float ca = core * in.a;
    float ha = halo * (1.0 - ca);
    float3 col = float3(0.985, 0.99, 1.0) * ca + float3(0.05, 0.1, 0.25) * ha;
    return float4(col, ca + ha);
}
"""

final class MetalShared {
    static let shared: MetalShared? = MetalShared()
    let device: MTLDevice
    let queue: MTLCommandQueue
    let flakePipe: MTLRenderPipelineState
    let spritePipe: MTLRenderPipelineState

    private init?() {
        guard let dev = MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue() else { return nil }
        do {
            let lib = try dev.makeLibrary(source: snowShaderSource, options: nil)
            func pipe(_ vfn: String) throws -> MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.vertexFunction = lib.makeFunction(name: vfn)
                d.fragmentFunction = lib.makeFunction(name: "snowFragment")
                let ca = d.colorAttachments[0]!
                ca.pixelFormat = .bgra8Unorm
                ca.isBlendingEnabled = true
                ca.rgbBlendOperation = .add
                ca.alphaBlendOperation = .add
                ca.sourceRGBBlendFactor = .one
                ca.sourceAlphaBlendFactor = .one
                ca.destinationRGBBlendFactor = .oneMinusSourceAlpha
                ca.destinationAlphaBlendFactor = .oneMinusSourceAlpha
                return try dev.makeRenderPipelineState(descriptor: d)
            }
            flakePipe = try pipe("flakeVertex")
            spritePipe = try pipe("spriteVertex")
        } catch {
            NSLog("DoRe: Metal kurulamadı: \(error)")
            return nil
        }
        device = dev
        queue = q
    }

    static func flakeCount(_ size: CGSize) -> Int { Int(Snow.perPxMax * size.width * size.height / 70) }

    static func uniforms(_ snow: Snow, origin: CGPoint, size: CGSize) -> [SIMD4<Float>] {
        var u = [SIMD4<Float>](repeating: .zero, count: 24)
        u[0] = SIMD4(Float(size.width), Float(size.height), Float(snow.time - snow.clockEpoch), Float(snow.windX))
        func rel(_ t: Double) -> Float { Float(clamp(t - snow.clockEpoch, -1e7, 1e7)) }
        u[1] = SIMD4(Float(snow.density), Float(flakeCount(size)), rel(snow.snowStart), rel(snow.snowStop))
        var nf = 0
        for fd in snow.fades where fd.hide > 0 && !fd.rect.isNull && nf < 4 {
            let r = fd.rect.offsetBy(dx: -origin.x, dy: -origin.y)
            u[4 + nf] = SIMD4(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height))
            u[2][nf] = Float(smooth01(fd.hide))
            nf += 1
        }
        let screen = CGRect(origin: .zero, size: size)
        var nw = 0
        for w in snow.wins where w.target && nw < 16 {
            guard let cap = snow.caps[w.id] else { continue }
            let mean = CGFloat(cap.area) / max(1, w.frame.width)
            let r = CGRect(x: w.frame.minX - origin.x, y: w.frame.minY - mean - origin.y,
                           width: w.frame.width, height: w.frame.height + mean)
            guard r.intersects(screen) else { continue }
            u[8 + nw] = SIMD4(Float(r.minX), Float(r.minY), Float(r.width), Float(r.height))
            nw += 1
        }
        u[3] = SIMD4(Float(nf), Float(nw), 0, 0)
        return u
    }

    /// Düşen topakları (x, y, r, gölge) olarak yazar.
    static func fillSprites(_ snow: Snow, origin: CGPoint, size: CGSize, into p: UnsafeMutablePointer<SIMD4<Float>>, capacity: Int) -> Int {
        var k = 0
        for c in snow.chunks {
            let x = c.x - origin.x, y = c.y - origin.y
            guard x > -14, y > -14, x < size.width + 14, y < size.height + 14 else { continue }
            if k >= capacity - 1 { break }
            p[k] = SIMD4(Float(x), Float(y), Float(c.r), 0.2); k += 1
            if c.r > 2.5 {
                p[k] = SIMD4(Float(x + c.r * 0.45), Float(y - c.r * 0.3), Float(c.r * 0.7), 0.1); k += 1
            }
        }
        return k
    }

    func encode(_ cmd: MTLCommandBuffer, target: MTLTexture, uniforms: [SIMD4<Float>],
                sprites: MTLBuffer?, spriteCount: Int, flakeCount: Int) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cmd.makeRenderCommandEncoder(descriptor: rp) else { return }
        uniforms.withUnsafeBytes { raw in enc.setVertexBytes(raw.baseAddress!, length: raw.count, index: 0) }
        if spriteCount > 0, let sprites {
            enc.setRenderPipelineState(spritePipe)
            enc.setVertexBuffer(sprites, offset: 0, index: 1)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: spriteCount)
        }
        if flakeCount > 0 {
            enc.setRenderPipelineState(flakePipe)
            enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: flakeCount)
        }
        enc.endEncoding()
    }

    /// Demo için: ekran dışı bir dokuya çizip görüntü olarak döndürür.
    func renderOffscreen(_ snow: Snow, size: CGSize, scale: CGFloat) -> CGImage? {
        let w = Int(size.width * scale), h = Int(size.height * scale)
        let td = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: w, height: h, mipmapped: false)
        td.usage = [.renderTarget]
        td.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let tex = device.makeTexture(descriptor: td), let cmd = queue.makeCommandBuffer() else { return nil }
        let cap = 8192
        guard let buf = device.makeBuffer(length: cap * MemoryLayout<SIMD4<Float>>.stride, options: .storageModeShared) else { return nil }
        let n = MetalShared.fillSprites(snow, origin: .zero, size: size,
                                        into: buf.contents().bindMemory(to: SIMD4<Float>.self, capacity: cap), capacity: cap)
        encode(cmd, target: tex, uniforms: MetalShared.uniforms(snow, origin: .zero, size: size),
               sprites: buf, spriteCount: n, flakeCount: snow.flakesMaybeVisible ? MetalShared.flakeCount(size) : 0)
        if td.storageMode == .managed, let blit = cmd.makeBlitCommandEncoder() {
            blit.synchronize(resource: tex); blit.endEncoding()
        }
        cmd.commit()
        cmd.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        tex.getBytes(&bytes, bytesPerRow: w * 4, from: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0)
        let ctx = bytes.withUnsafeMutableBytes { raw in
            CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: rgb,
                      bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue)?.makeImage()
        }
        return ctx
    }
}

/// Bir ekranın Metal katmanı.
final class MetalSnow {
    let layer = CAMetalLayer()
    let shared: MetalShared
    private var buffers: [MTLBuffer] = []
    private var bufIndex = 0
    private let inflight = DispatchSemaphore(value: 3)
    private var blankFrames = 0
    static let maxSprites = 4096

    init?(scale: CGFloat) {
        guard let s = MetalShared.shared else { return nil }
        shared = s
        layer.device = s.device
        layer.pixelFormat = .bgra8Unorm
        layer.isOpaque = false
        layer.framebufferOnly = true
        layer.contentsScale = Settings.metalScale ?? scale
        layer.maximumDrawableCount = 3
        layer.allowsNextDrawableTimeout = true
        for _ in 0..<3 {
            guard let b = s.device.makeBuffer(length: MemoryLayout<SIMD4<Float>>.stride * MetalSnow.maxSprites,
                                              options: .storageModeShared) else { return nil }
            buffers.append(b)
        }
    }

    func render(_ snow: Snow, origin: CGPoint) {
        let size = layer.bounds.size
        guard size.width > 1, size.height > 1 else { return }
        let ds = CGSize(width: (size.width * layer.contentsScale).rounded(), height: (size.height * layer.contentsScale).rounded())
        if layer.drawableSize != ds { layer.drawableSize = ds }

        guard inflight.wait(timeout: .now()) == .success else { return }      // GPU geride kaldıysa bu kareyi atla
        let buf = buffers[bufIndex]
        let spriteCount = MetalShared.fillSprites(snow, origin: origin, size: size,
                                                  into: buf.contents().bindMemory(to: SIMD4<Float>.self, capacity: MetalSnow.maxSprites),
                                                  capacity: MetalSnow.maxSprites)
        let flakes = snow.flakesMaybeVisible ? MetalShared.flakeCount(size) : 0
        // Çizecek bir şey yoksa boş kareyi bir kez gönderip dur: GPU ve WindowServer boşta kalır.
        if spriteCount == 0 && flakes == 0 {
            if blankFrames >= 2 { inflight.signal(); return }
            blankFrames += 1
        } else {
            blankFrames = 0
        }
        guard let drawable = layer.nextDrawable(), let cmd = shared.queue.makeCommandBuffer() else { inflight.signal(); return }
        shared.encode(cmd, target: drawable.texture, uniforms: MetalShared.uniforms(snow, origin: origin, size: size),
                      sprites: buf, spriteCount: spriteCount, flakeCount: flakes)
        let sem = inflight
        cmd.addCompletedHandler { _ in sem.signal() }
        cmd.present(drawable)
        cmd.commit()
        bufIndex = (bufIndex + 1) % buffers.count
    }
}
