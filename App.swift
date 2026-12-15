// DoRe — uygulama, zamanlama ve menü.
// Ekran kilitlenince köpek, kulübesi, mama kabı ve oyuncakları belirir; kilit açılınca her şey kapanır (pencere yok,
// zamanlayıcı yok, hesap yok). Menüden açılan masaüstü önizlemesinde eşyalar duvar kâğıdının üstünde durur, köpek
// pencerelerin üstünde gezinir ve pencereden pencereye zıplar.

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
    var preview = false                 // masaüstünde önizleme (ayar: kalıcı; kilitten sonra ve yeniden açılışta geri gelir)
    var lockScene = false               // sahne kilit ekranında mı
    var toyPanel: ToyPanel?
    var dogPanel: DogPanel?
    var bowlPanel: BowlPanel?
    var lastPoll: Double = -1
    private var pauseReasons = Set<String>()
    var activity: NSObjectProtocol?     // sahne açıkken macOS uygulamayı yavaşlatmasın (App Nap)
    static let stripHeight: CGFloat = 420
    /// Önizlemede eşyaların katmanı: duvar kâğıdının hemen üstü, masaüstündeki dosyaların altı.
    static let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) - 1)
    /// Önizlemede eşyaların tıklama panelleri: masaüstü dosyalarının katmanının üstü, bütün pencerelerin altı
    /// (bir pencere mama kabının üstündeyse tıklama pencereye gider).
    static let desktopPanelLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    /// Önizlemede köpeğin katmanı: pencerelerin üstü, menülerin ve bildirimlerin altı.
    static let dogLevel = NSWindow.Level.floating
    static let dogPanelLevel = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 1)

    var enabledItem: NSMenuItem!, previewItem: NSMenuItem!, loginItem: NSMenuItem!
    var updateStatusItem: NSMenuItem!
    var hideMenu: NSMenu?
    var alreadyOpenNote: NSMenuItem?        // "DoRe zaten açık" (ikinci açılış denemesinde menünün başında)
    var screenRects: [CGRect] = []          // ekranların tam alanı (Quartz)
    var overlayScreen: [Int] = []           // her bindirme penceresinin ekranı (screenRects sırası)
    var hiddenScreens = Set<Int>()          // önizlemede tam ekran uygulama yüzünden gizlenen ekranlar
    var blacklisted = false                 // önizlemede kara listedeki uygulama önde: her şey gizli

    var currentFPS = 0
    var lastAction: Double = -10
    var sceneActive: Bool { !overlays.isEmpty }

    /// Köpek koşarken ya da top uçarken 60 kare, sakinken 30, uyurken 20.
    func wantedFPS() -> Int {
        if let f = Settings.fpsOverride { return f }
        if ProcessInfo.processInfo.isLowPowerModeEnabled { return 30 }
        let calm: [DogAct] = [.sit, .bow, .lie, .inside, .peek, .eat, .chew]
        let dogFast = snow.dog.map { d in d.surface == nil || !calm.contains(d.act) } ?? false
        if dogFast || snow.toys.contains(where: { $0.moving }) { lastAction = snow.time }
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
        setUpHiding()
        buildMenu()
        listenForSecondLaunch()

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
        // Kilit açıkken önizleme kapalıysa başka hiçbir şey çalışmaz. Önizleme açık bırakılarak çıkıldıysa geri gelir.
        if Settings.env["KAR_PREVIEW"] != nil || defaults.bool(forKey: "preview") {      // KAR_PREVIEW: ölçüm / test için
            preview = true
            startScene(lock: false)
        }

        // güncelleme: açılışta ve günde bir denetlenir; kilit ekranındayken kurulmaz (kilit açılınca kurulur).
        // Önizleme açıkken kurulabilir: uygulama yeniden açılınca önizleme kaldığı yerden sürer.
        let up = Updater.shared
        up.canInstall = { [weak self] in !((self?.sceneActive ?? true) && (self?.lockScene ?? true)) }
        up.onStatus = { [weak self] in self?.refreshUpdateItem() }
        up.start()
    }

    // MARK: Sahne

    func startScene(lock: Bool) {
        stopScene()
        lockScene = lock
        snow.lockMode = lock
        snow.wins = []
        snow.caps = [:]
        buildOverlays()
        if !lock { snow.poll(); lastPoll = snow.time }
        resetHiding()
        snow.setUpKennel()
        makePanels()
        // Arka plandaki uygulamalar kilit ekranında kısılır: sahne süresince tam hızda kalsın.
        activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep, .latencyCritical],
                                                         reason: "DoRe kilit ekranında")
        startLink()
        if !lock { updateFullscreen(); refreshHiding() }
    }

    func stopScene() {
        link?.invalidate()
        link = nil
        for (w, _) in overlays { w.orderOut(nil) }
        overlays.removeAll()
        for p in [toyPanel as NSPanel?, dogPanel, bowlPanel] { p?.orderOut(nil) }
        toyPanel = nil
        dogPanel = nil
        bowlPanel = nil
        snow.wins = []
        snow.caps = [:]
        snow.tearDownKennel()
        resetHiding()
        snow.lockMode = false
        lockScene = false
        if let a = activity { ProcessInfo.processInfo.endActivity(a); activity = nil }
    }

    func buildOverlays() {
        for (w, _) in overlays { w.orderOut(nil) }
        overlays.removeAll()
        guard let mainH = NSScreen.screens.first?.frame.height else { return }
        var desktop = CGRect.null
        screenRects = []
        overlayScreen = []
        for screen in NSScreen.screens {
            let sf = screen.frame
            let si = screenRects.count
            screenRects.append(CGRect(x: sf.minX, y: mainH - sf.maxY, width: sf.width, height: sf.height))
            // Eşyalar ekranın altında durur: tam ekran yerine yalnızca alt şeridi kaplayan pencere
            // (WindowServer'ın birleştirdiği alan küçülür).
            let bottom = lockScene ? sf.minY : screen.visibleFrame.minY
            let strip = NSRect(x: sf.minX, y: sf.minY, width: sf.width,
                               height: min(sf.height, bottom - sf.minY + AppDelegate.stripHeight))
            // kilit ekranında tek pencere; önizlemede eşyalar masaüstünde (pencerelerin arkasında), köpek tam ekranda üstte
            let parts: [(OverlayView.Part, NSRect, NSWindow.Level)] = lockScene
                ? [(.all, strip, NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 1))]
                : [(.scenery, strip, AppDelegate.desktopLevel), (.dog, sf, AppDelegate.dogLevel)]
            for (part, f, level) in parts {
                let origin = CGPoint(x: f.minX, y: mainH - f.maxY)
                if part != .scenery { desktop = desktop.union(CGRect(origin: origin, size: f.size)) }
                let win = OverlayWindow(contentRect: f, styleMask: .borderless, backing: .buffered, defer: false)
                win.isOpaque = false
                win.backgroundColor = .clear
                win.hasShadow = false
                win.ignoresMouseEvents = true
                win.canBecomeVisibleWithoutLogin = true
                win.level = level
                win.collectionBehavior = sceneBehavior
                win.isReleasedWhenClosed = false
                let view = OverlayView(frame: NSRect(origin: .zero, size: f.size), origin: origin, snow: snow,
                                       scale: screen.backingScaleFactor, part: part)
                win.contentView = view
                win.setFrame(f, display: false)
                win.orderFrontRegardless()
                overlays.append((win, view))
                overlayScreen.append(si)
            }
        }
        // Kilit ekranında görünmek için pencereler en üst seviyedeki ayrı bir alana (space) taşınır.
        if lockScene { SkyLight.moveToLockSpace(overlays.map { $0.0 }) }
        snow.desktop = desktop
        snow.menuBars = []
        snow.screens = NSScreen.screens.map { s in
            let v = s.visibleFrame
            return CGRect(x: v.minX, y: mainH - v.maxY, width: v.width, height: v.height)
        }
        snow.floors = NSScreen.screens.map { screen in
            let f = screen.frame
            // kilit ekranında ekranın alt kenarı, önizlemede Dock'un üstü
            let bottom = lockScene ? f.minY + 6 : screen.visibleFrame.minY
            return Floor(minX: f.minX, maxX: f.maxX, y: mainH - bottom)
        }
    }

    /// Oyuncakları tutmak, köpeğe dokunmak ve mama kabına tıklamak için üç küçük görünmez panel. Kilit ekranının
    /// alanından çıkmasınlar diye hep açık kalırlar; gerekmediğinde ekran dışına alınıp tıklamayı geçirirler.
    func makePanels() {
        let t = ToyPanel(snow: snow), d = DogPanel(snow: snow), b = BowlPanel(snow: snow)
        for p in [t as NSPanel, d, b] {
            p.level = lockScene ? NSWindow.Level(rawValue: Int(CGShieldingWindowLevel()) + 2)
                                : p === b ? AppDelegate.desktopPanelLevel : AppDelegate.dogPanelLevel
            p.canBecomeVisibleWithoutLogin = true
            p.collectionBehavior = sceneBehavior
            p.setFrameOrigin(NSPoint(x: -10000, y: -10000))
            p.ignoresMouseEvents = true
            p.orderFrontRegardless()
        }
        if lockScene { SkyLight.moveToLockSpace([t, d, b]) }
        toyPanel = t
        dogPanel = d
        bowlPanel = b
    }

    /// Önizlemede panelin seviyesi çizildiği katmana uysun: masaüstündeki eşyalarınki pencerelerin altında kalır.
    func setLevel(_ p: NSPanel?, low: Bool) {
        guard !lockScene, let p else { return }
        let want = low ? AppDelegate.desktopPanelLevel : AppDelegate.dogPanelLevel
        if p.level != want { p.level = want }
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

    /// Sahne pencerelerinin alan davranışı: önizlemede tam ekranda gizlenecekse tam ekran alanlarına girmezler.
    var sceneBehavior: NSWindow.CollectionBehavior {
        var b: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if lockScene || !hideFullscreen { b.insert(.fullScreenAuxiliary) }
        return b
    }

    /// Paneller yalnızca imleç yakınındayken taşınır: her karede pencere taşımak WindowServer'ı yorar.
    func updatePanels() {
        if mouseOnHiddenScreen {
            for p in [toyPanel as NSPanel?, dogPanel, bowlPanel] { place(p, at: nil) }
            return
        }
        let mainH = NSScreen.screens.first?.frame.height ?? 0
        let m = snow.mouse
        func near(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat = 160) -> Bool { abs(m.x - x) < r && abs(m.y - y) < r }
        // oyuncak: elde olan ya da imlece en yakın olan (köpeğin ağzındakini de almak mümkün)
        let held = snow.toys.first { $0.held }
        let cand = held ?? snow.toys.filter { ($0.free || $0.inMouth) && $0.alpha > 0.5 && near($0.x, $0.y) }
            .min { hypot($0.x - m.x, $0.y - m.y) < hypot($1.x - m.x, $1.y - m.y) }
        if let t = cand {
            toyPanel?.target(t)
            if !t.held {
                let s = ToyPanel.size(t.kind)
                setLevel(toyPanel, low: snow.toyLow(t))
                place(toyPanel, at: NSPoint(x: (t.x - s.width / 2).rounded(), y: (mainH - t.y - s.height / 2).rounded()))
            }
        } else {
            place(toyPanel, at: nil)
        }
        // mama kabı (imlece en yakın olanı; her ekranda bir tane)
        if let b = snow.bowls.filter({ near($0.x, $0.y - Bowl.size.height / 2) })
            .min(by: { abs($0.x - m.x) < abs($1.x - m.x) }) {
            bowlPanel?.bowl = b
            let s = BowlPanel.size
            place(bowlPanel, at: NSPoint(x: (b.x - s.width / 2).rounded(), y: (mainH - b.y - 6).rounded()))
        } else {
            place(bowlPanel, at: nil)
        }
        // köpek: ayakların hemen üstünden başlar
        if let d = snow.dog, !d.fading, d.alpha > 0.5, near(d.x, d.y - 25),
           snow.desktop.contains(CGPoint(x: d.x, y: d.y - 20)) {
            setLevel(dogPanel, low: d.inKennel)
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
        // önizleme açıksa kilit süresince durur (ayarı korunur), kilit açılınca geri gelir
        guard enabled else { stopScene(); return }
        startScene(lock: true)
    }
    @objc func unlocked() {
        // kilit açılınca kilit sahnesi kapanır; önizleme açık bırakıldıysa masaüstüne geri döner
        stopScene()
        Updater.shared.installIfReady()          // hazır güncelleme varsa şimdi kurulur, uygulama yeniden açılır
        if preview { startScene(lock: false) }
    }

    @objc func tick(_ l: CADisplayLink) {
        let now = CACurrentMediaTime()
        let dt = min(0.05, max(0, now - last))
        last = now
        frameNo += 1
        snow.time += dt
        // önizlemede pencereleri saniyede 10 kez (biri sürüklenirken her karede) okur: köpek üstlerinde gezinir
        snow.dragging = !lockScene && NSEvent.pressedMouseButtons & 1 != 0
        if !lockScene, snow.dragging || snow.time - lastPoll > 0.1 {
            snow.poll()
            lastPoll = snow.time
            updateFullscreen()
            // yazı yazılıyorsa köpek önündeki pencereden çekilir (izin gerektirmez: yalnızca son basışın zamanı okunur)
            snow.keyIdle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
        }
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
            print(String(format: "t=%.0f fps=%d köpek=%@ hareket=%@", snow.time, currentFPS,
                         d.map { "\($0.act)" } ?? "-", "\(snow.toys.filter { $0.moving }.count) oyuncak, \(snow.wins.count) pencere"))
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
        menu.addItem(makeHideMenuItem())
        menu.addItem(.separator())
        for text in ["Ekran kilitlenince köpek kulübesinden çıkar", "Mama kabına tıkla: mama dökülür",
                     "Top, halat, frizbi, kemik: tutup fırlat", "Köpeği okşa ya da ona tıkla",
                     "Önizlemede pencerelerin üstüne zıplar"] {
            let hint = NSMenuItem(title: text, action: nil, keyEquivalent: "")
            hint.isEnabled = false
            menu.addItem(hint)
        }
        menu.addItem(.separator())
        loginItem = item("Oturum açılışında başlat", #selector(toggleLogin), "")
        menu.addItem(loginItem)
        menu.addItem(.separator())
        let version = NSMenuItem(title: "Sürüm \(Updater.shared.currentVersion)", action: nil, keyEquivalent: "")
        version.isEnabled = false
        menu.addItem(version)
        updateStatusItem = NSMenuItem(title: "", action: nil, keyEquivalent: "")
        updateStatusItem.isEnabled = false
        updateStatusItem.isHidden = true
        menu.addItem(updateStatusItem)
        menu.addItem(item("Güncellemeleri denetle", #selector(checkUpdates), "u"))
        menu.addItem(.separator())
        menu.addItem(item("Çıkış", #selector(quit), "q"))
        statusItem.menu = menu
    }

    func item(_ title: String, _ action: Selector, _ key: String) -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    func menuDidClose(_ menu: NSMenu) { removeAlreadyOpenNote(from: menu) }

    /// Açıkken Finder'dan / Launchpad'den yeniden açılınca macOS yeni kopya başlatmaz, buraya haber verir.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        secondLaunch()
        return false
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === hideMenu { rebuildHideMenu(); return }
        enabledItem.state = enabled ? .on : .off
        previewItem.state = preview ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    func refreshUpdateItem() {
        let s = Updater.shared.status
        updateStatusItem?.title = s
        updateStatusItem?.isHidden = s.isEmpty
    }
    @objc func checkUpdates() { Updater.shared.check(manual: true) }

    @objc func toggleEnabled() {
        enabled.toggle()
        defaults.set(enabled, forKey: "lockDog")
    }
    @objc func togglePreview() {
        preview.toggle()
        defaults.set(preview, forKey: "preview")
        if preview { startScene(lock: false) } else { stopScene(); DispatchQueue.main.async { Updater.shared.installIfReady() } }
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

    typealias CopySpaces = @convention(c) (Int32) -> Unmanaged<CFArray>?
    /// O an tam ekran alanı (space) gösteren ekranların kimlikleri (büyük harf UUID). "Ekranlar ayrı alanlar
    /// kullansın" kapalıysa macOS tek kayıt verir, kimliği "Main" olur: o zaman bütün ekranlar sayılır.
    static func fullscreenDisplays() -> Set<String> {
        guard let conn = sym("SLSMainConnectionID", MainConn.self),
              let copy = sym("SLSCopyManagedDisplaySpaces", CopySpaces.self),
              let list = copy(conn())?.takeRetainedValue() as? [[String: Any]] else { return [] }
        var out = Set<String>()
        for d in list {
            guard let id = d["Display Identifier"] as? String,
                  let cur = d["Current Space"] as? [String: Any],
                  (cur["type"] as? Int) == 4 else { continue }      // 4: tam ekran uygulama alanı
            out.insert(id.uppercased())
        }
        return out
    }

    /// Ekranın alan listesindeki kimliği.
    static func displayID(_ s: NSScreen) -> String? {
        guard let n = s.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let u = CGDisplayCreateUUIDFromDisplayID(n.uint32Value)?.takeRetainedValue(),
              let str = CFUUIDCreateString(nil, u) else { return nil }
        return (str as String).uppercased()
    }
}
