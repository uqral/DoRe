// DoRe — çevrimdışı görsel test: DoRe --demo <klasör>
// Kilit ekranı sahnesini (kulübe, köpek, mama kabı, oyuncaklar) sahte bir ekranda oynatıp karelerini PNG olarak
// kaydeder; sonra masaüstü önizlemesini sahte pencerelerle oynatır (köpek pencerelere zıplar, aralarında atlar).

import AppKit
import QuartzCore

func runDemo(_ dir: String, renderer: RendererKind) {
    try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
    Settings.renderer = .layers
    let snow = Snow(analytic: false)
    snow.desktop = CGRect(x: 0, y: 0, width: 1200, height: 420)
    snow.snowing = false
    snow.snowStop = -1e9
    snow.density = 0
    snow.autoDog = false
    snow.lockMode = true
    snow.floors = [Floor(minX: 0, maxX: 1200, y: 410)]
    snow.screens = [CGRect(x: 0, y: 0, width: 1200, height: 420)]
    snow.setUpKennel()
    var views = [OverlayView(frame: NSRect(origin: .zero, size: snow.desktop.size), origin: .zero, snow: snow, scale: 1)]
    var frameNo = 0
    var log: [String] = []

    func snapshot(_ name: String) {
        let W = snow.desktop.width, H = snow.desktop.height
        let ctx = CGContext(data: nil, width: Int(W), height: Int(H), bitsPerComponent: 8, bytesPerRow: 0, space: rgb,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // kilit ekranı / duvar kâğıdı gibi koyu bir degrade
        let g = CGGradient(colorsSpace: rgb, colors: [CGColor(red: 0.10, green: 0.14, blue: 0.28, alpha: 1),
                                                      CGColor(red: 0.30, green: 0.36, blue: 0.52, alpha: 1)] as CFArray,
                           locations: [0, 1])!
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: H), options: [])
        frameNo += 10
        CATransaction.begin(); CATransaction.setDisableActions(true)
        for v in views { v.update(frameNo: frameNo) }
        CATransaction.commit()
        for (i, v) in views.enumerated() {
            // önizlemede: eşyalar (ilk görünüm) → pencereler (arkadan öne) → köpek
            if i == 1 {
                for w in snow.wins.reversed() {
                    let r = CGRect(x: w.frame.minX, y: H - w.frame.maxY, width: w.frame.width, height: w.frame.height)
                    ctx.setFillColor(CGColor(gray: 0.96, alpha: 1)); ctx.fill(r)
                    ctx.setFillColor(CGColor(gray: 0.84, alpha: 1)); ctx.fill(CGRect(x: r.minX, y: r.maxY - 28, width: r.width, height: 28))
                    for (k, c) in [(0, (1.0, 0.37, 0.34)), (1, (1.0, 0.75, 0.2)), (2, (0.2, 0.8, 0.3))] {
                        ctx.setFillColor(CGColor(red: c.0, green: c.1, blue: c.2, alpha: 1))
                        ctx.fillEllipse(in: CGRect(x: r.minX + 12 + CGFloat(k) * 20, y: r.maxY - 20, width: 12, height: 12))
                    }
                    ctx.setStrokeColor(CGColor(gray: 0.6, alpha: 1)); ctx.stroke(r, width: 1)
                }
            }
            ctx.saveGState()
            ctx.translateBy(x: v.origin.x, y: H - v.origin.y - v.bounds.height)     // birden çok ekranda her biri kendi yerine
            v.root.render(in: ctx)
            ctx.restoreGState()
        }
        let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
        try? rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(dir)/\(name).png"))
        let d = snow.dog
        log.append("\(name): köpek=\(d.map { "\($0.act)" } ?? "-") yüzey=\(d?.surface.map { "\($0)" } ?? "havada") "
                   + "ağzında=\(d?.toy.map { "\($0.kind)" } ?? "-") mama=\(snow.bowls.map { String(format: "%.2f", $0.food) }.joined(separator: "/"))")
    }

    let dt: CGFloat = 1.0 / 60
    func run(_ seconds: Double) {
        for _ in 0..<Int(seconds * 60) { snow.time += Double(dt); snow.step(dt) }
    }
    func runUntil(_ limit: Double, _ cond: () -> Bool) {
        var t = 0.0
        while t < limit && !cond() { run(1.0 / 30); t += 1.0 / 30 }
    }
    func act(_ a: DogAct) { if let d = snow.dog { snow.setAct(d, a) } }

    // MARK: Kilit ekranı
    run(2.5); snapshot("01_kulubede_uyuyor")
    runUntil(10) { snow.dog?.act == .peek }
    run(0.6); snapshot("02_kapidan_bakiyor")
    runUntil(5) { snow.dog?.act != .peek }
    run(0.8); snapshot("03_disari_cikti")
    snow.dog?.life = 999                  // senaryo bitene kadar kulübeye kendiliğinden dönmesin
    act(.lie); snow.dog?.actDur = 30
    run(2.5); snapshot("04_disarida_uyuyor")
    if let d = snow.dog { d.focus = snow.toy(.ball); snow.setAct(d, .play); d.focus = snow.toy(.ball); d.actDur = 30 }
    run(1.2); snapshot("05_topla_oynuyor")
    run(1.0); snapshot("06_topla_oynuyor_2")
    // kullanıcı topu atar
    snow.mouse = CGPoint(x: 250, y: 300)
    if let b = snow.toy(.ball) { snow.throwToy(b, at: CGPoint(x: 400, y: 330), velocity: CGVector(dx: 520, dy: -650)) }
    run(0.5); snapshot("07_top_atildi")
    runUntil(8) { snow.dog?.toy != nil }
    snapshot("08_topu_yakaladi")
    runUntil(8) { snow.dog.map { $0.act == .sit && $0.toy != nil } ?? false }
    run(0.5); snapshot("09_topu_getirdi")
    // okşama
    runUntil(5) { snow.dog?.surface != nil && snow.dog?.toy == nil }
    for _ in 0..<40 { snow.petDog(moved: 9); run(1.0 / 30) }
    snapshot("10_oksama")

    // mama: kabı doldurunca koşup gelir, yer, yalanır
    snow.fillBowl(snow.bowls[0])
    if snow.dog?.act != .toBowl, let d = snow.dog { snow.setAct(d, .toBowl) }
    run(0.4); snapshot("11_mamaya_kosuyor")
    runUntil(8) { snow.dog?.act == .eat }
    run(1.5); snapshot("12_mama_yiyor")
    runUntil(12) { snow.dog?.act != .eat }
    run(0.6); snapshot("13_mamayi_bitirdi")

    // halat: ağzına alıp sallar, savurur
    if let d = snow.dog, let r = snow.toy(.rope) {
        runUntil(4) { d.surface != nil }
        snow.setAct(d, .play); d.focus = r; d.playLeft = 2
        runUntil(10) { d.act == .shake }
        run(0.5); snapshot("14_halati_salliyor")
        runUntil(4) { d.act != .shake }
        run(0.15); snapshot("15_halati_savurdu")
    }
    // frizbi: atınca süzülür, köpek havada yakalar
    runUntil(8) { snow.dog?.surface != nil && snow.dog?.toy == nil }
    if let f = snow.toy(.frisbee) {
        snow.mouse = CGPoint(x: 900, y: 300)
        snow.throwToy(f, at: CGPoint(x: 200, y: 260), velocity: CGVector(dx: 640, dy: -240))
        run(0.6); snapshot("16_frizbi_ucuyor")
        runUntil(6) { snow.dog?.toy === f }
        snapshot("17_frizbiyi_yakaladi")
        runUntil(10) { snow.dog?.toy == nil }
    }
    // kemik: yatıp kemirir
    runUntil(6) { snow.dog?.surface != nil }
    if let d = snow.dog, let b = snow.toy(.bone) {
        snow.setAct(d, .play); d.focus = b
        runUntil(12) { d.act == .chew }
        run(1.0); snapshot("18_kemik_kemiriyor")
    }
    // kulübeye döner
    if let d = snow.dog { snow.dropToy(d); snow.setAct(d, .home); d.speed = 280 }
    runUntil(10) { snow.dog?.act == .enter }
    run(0.25); snapshot("19_kulubeye_giriyor")
    run(2.5); snapshot("20_yine_uyuyor")

    // MARK: Masaüstü önizlemesi: pencereler
    snow.tearDownKennel()
    snow.lockMode = false
    snow.desktop = CGRect(x: 0, y: 0, width: 1400, height: 880)
    snow.floors = [Floor(minX: 0, maxX: 1400, y: 820)]
    snow.screens = [CGRect(x: 0, y: 25, width: 1400, height: 795)]
    snow.wins = [Win(id: 11, frame: CGRect(x: 520, y: 330, width: 480, height: 360), target: true),
                 Win(id: 12, frame: CGRect(x: 120, y: 470, width: 520, height: 300), target: true),
                 Win(id: 13, frame: CGRect(x: 820, y: 170, width: 440, height: 300), target: true)]
    snow.setUpKennel()
    views = [OverlayView(frame: NSRect(origin: .zero, size: snow.desktop.size), origin: .zero, snow: snow, scale: 1, part: .scenery),
             OverlayView(frame: NSRect(origin: .zero, size: snow.desktop.size), origin: .zero, snow: snow, scale: 1, part: .dog)]
    runUntil(12) { snow.dog.map { $0.act != .inside && $0.act != .peek } ?? false }
    snow.dog?.life = 999
    run(0.5); snapshot("21_masaustu")
    func climb(to id: CGWindowID) {
        guard let d = snow.dog else { return }
        runUntil(6) { d.surface != nil }
        snow.setAct(d, .climb)
        if let (s, _) = d.jumpTo, s != .window(id), let i = snow.wins.firstIndex(where: { $0.id == id }) {
            let f = snow.wins[i].frame
            d.jumpTo = (.window(id), f.width / 2)
        }
        runUntil(8) { d.surface == nil }
        run(0.2); snapshot("22_\(id)_zipliyor")
        runUntil(4) { d.surface != nil }
        if let d = snow.dog, d.surface != nil { snow.setAct(d, .sit); d.actDur = 5 }      // biraz otursun
        run(0.5)
    }
    climb(to: 12); snapshot("23_pencerede")
    climb(to: 11); snapshot("24_ikinci_pencerede")
    climb(to: 13); snapshot("25_ucuncu_pencerede")
    // pencere sürüklenir: köpek üstünde gider
    for k in 0..<30 {
        let f = snow.wins[2].frame
        snow.wins[2] = Win(id: 13, frame: f.offsetBy(dx: -6, dy: 2), target: true)
        if k % 3 == 0 { snow.winsVersion &+= 1 }
        run(1.0 / 30)
    }
    snapshot("26_pencereyle_gidiyor")
    // mama dökülünce pencereden iner, kabına koşar
    snow.fillBowl(snow.bowls[0])
    runUntil(12) { snow.dog?.act == .eat }
    run(1); snapshot("27_inip_mama_yiyor")
    // yoldan çekilme (Shy.swift): alttaki sohbet penceresinin yazı alanını örterken yazı yazılınca / imleç gelince kaçar
    snow.wins.insert(Win(id: 14, frame: CGRect(x: 200, y: 520, width: 800, height: 300), target: true), at: 0)
    snow.focusID = 14
    func sitOnChat() {
        guard let d = snow.dog else { return }
        d.surface = .floor(0); d.relX = 600; d.x = 600; d.y = 820; d.home = 0
        d.inKennel = false; d.alpha = 1; d.bowl = nil; d.pending = nil
        snow.setAct(d, .sit); d.actDur = 30
        run(0.3)
    }
    runUntil(15) { snow.dog?.act != .eat }
    sitOnChat(); snapshot("27a_yazi_alanini_ortuyor")
    snow.keyIdle = 0
    run(0.35); snapshot("27b_yazarken_kaciyor")
    snow.keyIdle = .infinity
    runUntil(6) { snow.dog.map { !$0.scared } ?? true }
    run(0.4); snapshot("27c_bos_yere_cekildi")
    snow.shyUntil = 0
    sitOnChat()
    if let d = snow.dog { snow.mouse = CGPoint(x: d.x + 10, y: d.y - 40) }
    run(0.35); snapshot("27d_imlecten_kaciyor")
    runUntil(6) { snow.dog.map { !$0.scared } ?? true }
    run(0.4); snapshot("27e_imlecten_uzakta")
    snow.mouse = .zero
    snow.wins.removeFirst()
    snow.focusID = 0

    // MARK: Birden çok ekran (kilit ekranı): her ekranda kulübe, kap, oyuncaklar; köpek ekranlar arasında gezer
    func screensScene(_ rects: [CGRect]) {
        snow.tearDownKennel()
        snow.lockMode = true
        snow.wins = []
        snow.desktop = rects.reduce(CGRect.null) { $0.union($1) }
        snow.floors = rects.map { Floor(minX: $0.minX, maxX: $0.maxX, y: $0.maxY - 10) }
        snow.screens = rects
        snow.setUpKennel()
        views = rects.map { OverlayView(frame: NSRect(origin: .zero, size: $0.size), origin: $0.origin, snow: snow, scale: 1) }
        runUntil(12) { snow.dog.map { $0.act != .inside && $0.act != .peek && $0.surface != nil } ?? false }
        snow.dog?.life = 999
    }
    func onFloor(_ i: Int) -> Bool { if case .floor(let k)? = snow.dog?.surface { return k == i }; return false }
    // yan yana iki ekran: kenardan öbürüne atlar
    screensScene([CGRect(x: 0, y: 0, width: 1000, height: 420), CGRect(x: 1000, y: 0, width: 1000, height: 420)])
    run(0.5); snapshot("28_iki_ekran")
    if let d = snow.dog { d.toFloor = 1; snow.setAct(d, .descend) }
    runUntil(10) { snow.dog?.surface == nil }
    run(0.25); snapshot("29_obur_ekrana_atliyor")
    runUntil(6) { onFloor(1) }
    if let d = snow.dog { snow.setAct(d, .sit); d.actDur = 5 }
    run(0.6); snapshot("30_obur_ekranda")
    // ilk ekrandaki kaba mama dökülünce geri atlayıp gelir
    snow.fillBowl(snow.bowls[0])
    runUntil(15) { snow.dog?.act == .eat }
    run(1); snapshot("31_ilk_ekranda_mama_yiyor")
    // ikinci ekrandaki topu atınca o ekrana geçip getirir
    runUntil(15) { snow.dog?.act != .eat }
    if let b = snow.toys.first(where: { $0.kind == .ball && $0.home == 1 }) {
        snow.throwToy(b, at: CGPoint(x: 1500, y: 250), velocity: CGVector(dx: 200, dy: -300))
    }
    runUntil(15) { snow.dog?.toy != nil }
    run(0.3); snapshot("32_obur_ekrandaki_topu_yakaladi")
    // aralarında boşluk olan iki ekran: kenardan çıkıp öbüründeki kulübesinden çıkar
    screensScene([CGRect(x: 0, y: 0, width: 900, height: 420), CGRect(x: 1100, y: 0, width: 900, height: 420)])
    if let d = snow.dog { d.toFloor = 1; snow.setAct(d, .descend) }
    runUntil(15) { snow.dog?.act == .leave }
    run(0.6); snapshot("33_kenardan_cikiyor")
    runUntil(10) { snow.dog?.act == .peek }
    run(0.8); snapshot("34_obur_kulubeden_bakiyor")
    runUntil(10) { onFloor(1) && snow.dog?.act != .peek }
    run(1); snapshot("35_obur_ekranda_geziyor")

    // MARK: Parkur (geniş ekran): engelden atlar, slalom yapar, tünelden geçer, tahterevallide yürür
    screensScene([CGRect(x: 0, y: 0, width: 1800, height: 420)])
    if let d = snow.dog, let c = snow.courses.first {
        c.tilt = 1; c.tiltTarget = 1          // tahterevallinin sağ ucu yerde: sağdan sola koşar (önce engel)
        func at(_ k: ObstacleKind) -> Bool { d.agility?.current?.kind == k }
        snow.setAct(d, .agility)
        run(0.3); snapshot("36_parkur")
        runUntil(10) { d.surface == nil }
        run(0.22); snapshot("37_engelden_atliyor")
        runUntil(10) { at(.slalom) && d.agility?.stage == 1 }
        run(0.45); snapshot("38_slalom")
        run(0.28); snapshot("39_slalom_2")
        runUntil(10) { at(.tunnel) && d.x < (c.items.first { $0.kind == .tunnel }?.x1 ?? 0) + 25 }
        snapshot("40_tunele_giriyor")
        run(0.3); snapshot("41_tunelin_icinde")
        runUntil(10) { d.x < (c.items.first { $0.kind == .tunnel }?.x0 ?? 0) - 15 }
        snapshot("42_tunelden_cikiyor")
        runUntil(10) { at(.seesaw) && d.agility?.stage == 1 }
        run(0.9); snapshot("43_tahterevalliye_cikiyor")
        runUntil(10) { at(.seesaw) && d.agility?.stage == 2 }
        run(0.3); snapshot("44_tahterevalli_yatiyor")
        runUntil(10) { at(.seesaw) && d.agility?.stage == 3 }
        run(0.5); snapshot("45_tahterevalliden_iniyor")
        runUntil(10) { d.act != .agility }
        run(0.25); snapshot("46_parkur_bitti")
    }
    try? (log.joined(separator: "\n") + "\n").write(toFile: "\(dir)/durumlar.txt", atomically: true, encoding: .utf8)
    print(log.joined(separator: "\n"))
    print("demo: \(dir)")
}
