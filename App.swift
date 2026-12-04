// DoRe — uygulama, zamanlama ve menü.
// Yalnızca kilit ekranında çalışır: ekran kilitlenince köpek ve kulübesi belirir, kilit açılınca her şey kapanır
// (pencere yok, zamanlayıcı yok, hesap yok).

import AppKit
import QuartzCore
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    let snow = Snow(analytic: false)
    var overlays: [(OverlayWindow, OverlayView)] = []
    var statusItem: NSStatusItem!
    var link: CADisplayLink?
    var last = CACurrentMediaTime()
    var frameNo = 0
    let defaults = UserDefaults.standard
    var enabled = true                  // kilit ekranında köpek
    var preview = false                 // masaüstünde önizleme
    var lockScene = false               // sahne kilit ekranında mı
    var ballPanel: BallPanel?
    var dogPanel: DogPanel?
    private var pauseReasons = Set<String>()
    var activity: NSObjectProtocol?     // sahne açıkken macOS uygulamayı yavaşlatmasın (App Nap)
    static let stripHeight: CGFloat = 420

    var enabledItem: NSMenuItem!, previewItem: NSMenuItem!, loginItem: NSMenuItem!

    var currentFPS = 0
    var lastAction: Double = -10
    var sceneActive: Bool { !overlays.isEmpty }

    /// Köpek koşarken ya da top uçarken 60 kare, sakinken 30, uyurken 20.
    func wantedFPS() -> Int {
        if let f = Settings.fpsOverride { return f }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return 30 }
        let calm: [DogAct] = [.sit, .bow, .lie, .inside, .peek]
        let dogFast = snow.dog.map { d in d.surface == nil || !calm.contains(d.act) } ?? false
        if dogFast || snow.ball?.moving == true { lastAction = snow.time }
        if snow.time - lastAction < 1.0 { return 60 }
        if let d = snow.dog, d.act == .inside || d.act == .lie, snow.hearts.allSatisfy({ $0.kind == 1 }) { return 20 }
        return 30
    }

    func applyFPS(_ f: Int) {
        guard let l = link, f != currentFPS else { return }
        currentFPS = f
        let ff = Float(f)
        l.preferredFrameRateRange = CAFrameRateRange(minimum: ff, maximum: ff, preferred: ff)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        Settings.renderer = .layers
        defaults.register(defaults: ["lockDog": true])
        enabled = defaults.bool(forKey: "lockDog")
        // kar efekti kapalı: yalnızca köpek
        snow.snowing = false
        snow.snowStop = -1e9
        snow.density = 0
        snow.intensity = 0
        snow.autoDog = false
        buildMenu()

        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        let wc = NSWorkspace.shared.notificationCenter
        wc.addObserver(self, selector: #selector(screensSlept), name: NSWorkspace.screensDidSleepNotification, object: nil)
        wc.addObserver(self, selector: #selector(screensWoke), name: NSWorkspace.screensDidWakeNotification, object: nil)
        wc.addObserver(self, selector: #selector(sessionOff), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        wc.addObserver(self, selector: #selector(sessionOn), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        let dc = DistributedNotificationCenter.default()
        dc.addObserver(self, selector: #selector(locked), name: NSNotification.Name("com.apple.screenIsLocked"), object: nil)
        dc.addObserver(self, selector: #selector(unlocked), name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        // Kilit açıkken başka hiçbir şey çalışmaz.
        if Settings.env["KAR_PREVIEW"] != nil { togglePreview() }      // ölçüm / test için
    }

    // MARK: Sahne

    func startScene(lock: Bool) {
        stopScene()
        lockScene = lock
        snow.lockMode = true
        snow.wins = []
        snow.caps = [:]
        buildOverlays()
        snow.setUpKennel()
        makePanels()
        // Arka plandaki uygulamalar kilit ekranında kısılır: sahne süresince tam hızda kalsın.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                                                         reason: "DoRe kilit ekranında")
        startLink()
    }

    func stopScene() {
        link?.invalidate()
        link = nil
        for (w, _) in overlays { w.orderOut(nil) }
        overlays.removeAll()
        for p in [ballPanel as NSPanel?, dogPanel] { p?.orderOut(nil) }
        ballPanel = nil
        dogPanel = nil
        snow.tearDownKennel()
        snow.lockMode = false
        lockScene = false
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    func buildOverlays() {
        for (w, _) in overlays { w.orderOut(nil) }
        overlays.removeAll()
        guard let mainH = NSScreen.screens.first?.frame.height else { return }
        var desktop = CGRect.null
        for screen in NSScreen.screens {
            // Sahne ekranın altında geçer: tam ekran yerine yalnızca alt şeridi kaplayan pencere
            // (WindowServer'ın birleştirdiği alan küçülür).
            let sf = screen.frame
            let bottom = lockScene ? sf.minY : screen.visibleFrame.minY
            let f = NSRect(x: sf.minX, y: sf.minY, width: sf.width,
                           height: min(sf.height, bottom - sf.minY + AppDelegate.stripHeight))
            let origin = CGPoint(x: f.minX, y: mainH - f.maxY)
            desktop = desktop.union(CGRect(origin: origin, size: f.size))

            let win = OverlayWindow(contentRect: f, styleMask: .borderless, backing: .buffered, defer: false)
            win.isOpaque = false
            win.backgroundColor = .clear
            win.hasShadow = false
            win.ignoresMouseEvents = true
            win.canBecomeVisibleWithoutLogin = true
            win.level = lockScene ? NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1) : .statusBar
            win.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenAuxiliary]
            win.isReleasedWhenClosed = false
            let view = OverlayView(frame: NSRect(origin: .zero, size: f.size), origin: origin, snow: snow,
                                   scale: screen.backingScaleFactor)
            win.contentView = view
            win.setFrame(f, display: false)
            win.orderFrontRegardless()
            overlays.append((win, view))
        }
        // Kilit ekranında görünmek için pencereler en üst seviyedeki ayrı bir alana (space) taşınır.
        if lockScene { SkyLight.moveToLockSpace(overlays.map { $0.0 }) }
        snow.desktop = desktop
        snow.menuBars = []
        snow.floors = NSScreen.screens.map { screen in
            let f = screen.frame
            // kilit ekranında ekranın alt kenarı, önizlemede Dock'un üstü
            let bottom = lockScene ? f.minY + 6 : screen.visibleFrame.minY
            return Floor(minX: f.minX, maxX: f.maxX, y: mainH - bottom)
        }
    }

    /// Topu tutmak ve köpeğe dokunmak için iki küçük görünmez panel. Kilit ekranının alanından çıkmasınlar diye
    /// hep açık kalırlar; gerekmediğinde ekran dışına alınıp tıklamayı geçirirler.
    func makePanels() {
        let b = BallPanel(snow: snow), d = DogPanel(snow: snow)
        for p in [b as NSPanel, d] {
            p.level = lockScene ? NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 2)
                                : NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
            p.canBecomeVisibleWithoutLogin = true
            p.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            p.ignoresMouseEvents = true
            p.orderFrontRegardless()
        }
        if lockScene { SkyLight.moveToLockSpace([b, d]) }
        ballPanel = b
        dogPanel = d
    }

    func place(_ p: NSPanel?, at o: NSPoint?) {
        guard let p else { return }
        if let o {
            if p.ignoresMouseEvents { p.ignoresMouseEvents = false }
            if p.frame.origin != o { p.setFrameOrigin(o) }
        } else if !p.ignoresMouseEvents {
            p.ignoresMouseEvents = true
            p.setFrameOrigin(NSPoint(x: -10000, y: -10000))
        }
    }

    /// Paneller yalnızca imleç yakınındayken taşınır: her karede pencere taşımak WindowServer'ı yorar.
    func updatePanels() {
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        let m = snow.mouse
        func near(_ x: CGFloat, _ y: CGFloat) -> Bool { abs(m.x - x) < 160 && abs(m.y - y) < 160 }
        // top
        if let b = snow.ball, b.held || (b.free && near(b.x, b.y)) {
            if !b.held { place(ballPanel, at: NSPoint(x: (b.x - 17).rounded(), y: (mainH - b.y - 17).rounded())) }
        } else {
            place(ballPanel, at: nil)
        }
        // köpek: ayakların hemen üstünden başlar
        if let d = snow.dog, !d.fading, d.alpha > 0.5, near(d.x, d.y - 25),
           snow.desktop.contains(CGPoint(x: d.x, y: d.y - 20)) {
            let cx = d.x + (d.faceCam ? 4 : d.dir * 6)
            place(dogPanel, at: NSPoint(x: (cx - DogPanel.size.width / 2).rounded(), y: (mainH - d.y + 3).rounded()))
        } else {
            place(dogPanel, at: nil)
        }
    }

    /// Ekranın yenilenme anına bağlı zamanlayıcı; yalnızca sahne açıkken vardır.
    func startLink() {
        link?.invalidate()
        link = nil
        guard !overlays.isEmpty, let screen = NSScreen.screens.first else { return }
        // ekrana bağlı zamanlayıcı: pencere kilit perdesinin "arkasında" sayılsa bile yavaşlamaz
        let l = screen.displayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        l.isPaused = !pauseReasons.isEmpty
        link = l
        currentFPS = 0
        applyFPS(wantedFPS())
        last = CACurrentMediaTime()
    }

    @objc func screensChanged() {
        guard sceneActive else { return }
        startScene(lock: lockScene)
    }

    func setPaused(_ reason: String, _ on: Bool) {
        if on { pauseReasons.insert(reason) } else { pauseReasons.remove(reason) }
        let paused = !pauseReasons.isEmpty
        link?.isPaused = paused
        if !paused { last = CACurrentMediaTime() }
    }
    @objc func screensSlept() { setPaused("screen", true) }
    @objc func screensWoke() { setPaused("screen", false) }
    @objc func sessionOff() { setPaused("session", true) }
    @objc func sessionOn() { setPaused("session", false) }

    @objc func locked() {
        preview = false
        guard enabled else { stopScene(); return }
        startScene(lock: true)
    }
    @objc func unlocked() {
        // kilit açılınca hiçbir şey kalmaz
        preview = false
        stopScene()
    }

    @objc func tick(_ l: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0, now - last))
        last = now
        frameNo += 1
        snow.time += dt
        snow.dragging = false
        let mp = NSEvent.mouseLocation
        snow.mouse = CGPoint(x: mp.x, y: (NSScreen.screens.first?.frame.height ?? 0) - mp.y)
        snow.step(CGFloat(dt))
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for (_, v) in overlays { v.update(frameNo: frameNo) }
        CATransaction.commit()
        updatePanels()
        applyFPS(wantedFPS())
        if Settings.debug, frameNo % 120 == 0 {
            let d = snow.dog
            print(String(format: "t=%.0f fps=%d köpek=%@ top=%@", snow.time, currentFPS,
                         d.map { "\($0.act)" } ?? "-", snow.ball.map { "\($0.moving)" } ?? "-"))
            fflush(stdout)
        }
    }

    // MARK: Menü

    func buildMenu() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let img = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "DoRe") {
            img.isTemplate = true
            statusItem.button?.image = img
        } else {
            statusItem.button?.title = "🐾"
        }

        let menu = NSMenu()
        menu.delegate = self
        enabledItem = item("Kilit ekranında köpek", #selector(toggleEnabled), "")
        menu.addItem(enabledItem)
        previewItem = item("Önizle (masaüstünde)", #selector(togglePreview), "p")
        menu.addItem(previewItem)
        menu.addItem(.separator())
        for text in ["Ekran kilitlenince köpek kulübesinden çıkar", "Topu fareyle tutup fırlatabilirsin",
                     "Köpeği okşa ya da ona tıkla"] {
            let hint = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }
        menu.addItem(.separator())
        loginItem = item("Oturum açılışında başlat", #selector(toggleLogin), "")
        menu.addItem(loginItem)
        menu.addItem(item("Çıkış", #selector(quit), "q"))
        statusItem.menu = menu
    }

    func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        enabledItem.state = enabled ? .on : .off
        previewItem.state = preview ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc func toggleEnabled() {
        enabled.toggle()
        defaults.set(enabled, forKey: "lockDog")
    }
    @objc func togglePreview() {
        preview.toggle()
        if preview { startScene(lock: false) } else { stopScene() }
    }
    @objc func toggleLogin() {
        do {
            if SMAppService.mainApp.status == .enabled { try SMAppService.mainApp.unregister() }
            else { try SMAppService.mainApp.register() }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Oturum açılışı ayarlanamadı"
            alert.informativeText = "Uygulamayı Uygulamalar klasörüne taşıyıp tekrar deneyin.\n\(error.localizedDescription)"
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
    @objc func quit() { NSApp.terminate(nil) }
}

// MARK: - Kilit ekranı

/// Kilit ekranının üstünde görünebilmek için pencereleri en üst seviyedeki ayrı bir "space"e taşır
/// (Dynamic Island benzeri uygulamaların kullandığı SkyLight yolu). Bulunamazsa sessizce vazgeçer.
enum SkyLight {
    typealias MainConn = @convention(c) () -> Int32
    typealias SpaceCreate = @convention(c) (Int32, Int32, UInt64) -> UInt64
    typealias SetLevel = @convention(c) (Int32, UInt64, Int32) -> Int32
    typealias ShowSpaces = @convention(c) (Int32, CFArray) -> Int32
    typealias AddWindows = @convention(c) (Int32, UInt64, CFArray, Int32) -> Int32
    static let handle = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    static var space: UInt64 = 0
    static func sym<T>(_ name: String, _ t: T.Type) -> T? {
        guard let h = handle, let p = dlsym(h, name) else { return nil }
        return unsafeBitCast(p, to: t)
    }
    @discardableResult
    static func moveToLockSpace(_ windows: [NSWindow]) -> Bool {
        guard let conn = sym("SLSMainConnectionID", MainConn.self),
              let create = sym("SLSSpaceCreate", SpaceCreate.self),
              let setLevel = sym("SLSSpaceSetAbsoluteLevel", SetLevel.self),
              let show = sym("SLSShowSpaces", ShowSpaces.self),
              let add = sym("SLSSpaceAddWindowsAndRemoveFromSpaces", AddWindows.self) else { return false }
        let cid = conn()
        if space == 0 {
            space = create(cid, 1, 0)
            guard space != 0 else { return false }
            _ = setLevel(cid, space, 400)
            _ = show(cid, [NSNumber(value: space)] as CFArray)
        }
        _ = add(cid, space, windows.map { NSNumber(value: $0.windowNumber) } as CFArray, 7)
        return true
    }
}
