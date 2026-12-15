// DoRe — önizlemede gizlenme (kilit ekranını etkilemez):
// • Tam ekran: bir uygulama tam ekrandayken (ya da bir pencere ekranı tümüyle kaplarken: oyun, video) o ekranda
//   DoRe ve eşyaları görünmez; öbür ekranlarda sahne sürer. Bindirme pencerelerinde `.fullScreenAuxiliary` de
//   olmadığı için macOS onları tam ekran alanlarına zaten taşımaz; pencere listesi ise kalan durumları yakalar.
// • Kara liste: seçilen uygulamalar öndeyken (odaktayken) önizleme tümüyle gizlenir ve durur (işlemci harcamaz).
// Ayarlar menüdeki "Önizlemede gizle" bölümündedir.

import AppKit
import UniformTypeIdentifiers

extension AppDelegate {
    var hideFullscreen: Bool {
        get { defaults.bool(forKey: "hideFullscreen") }
        set { defaults.set(newValue, forKey: "hideFullscreen") }
    }
    /// öndeyken DoRe'nin gizlendiği uygulamalar (bundle id)
    var hiddenApps: [String] {
        get { defaults.stringArray(forKey: "hiddenApps") ?? [] }
        set { defaults.set(newValue, forKey: "hiddenApps") }
    }

    func setUpHiding() {
        defaults.register(defaults: ["hideFullscreen": true])
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(frontAppChanged),
                                                          name: NSWorkspace.didActivateApplicationNotification, object: nil)
    }

    @objc func frontAppChanged() { refreshHiding() }

    /// Önizlemede öndeki uygulama kara listedeyse her şey gizlenir ve sahne durur.
    func refreshHiding() {
        let front = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
        let b = sceneActive && !lockScene && (front.map { hiddenApps.contains($0) } ?? false)
        if b != blacklisted {
            blacklisted = b
            setPaused("blacklist", b)
        }
        applyVisibility()
    }

    /// Tam ekran uygulama gösteren ya da bir pencerenin tümüyle kapladığı ekranlar.
    func updateFullscreen() {
        var s = Set<Int>()
        if !lockScene && hideFullscreen {
            // 1) macOS'un tam ekran alanı: çentikli ekranlarda tam ekran pencere çentiğin altından başlar, ekranı
            //    birebir kaplamaz; bu yüzden alanın türüne bakılır.
            let fs = SkyLight.fullscreenDisplays()
            if !fs.isEmpty {
                for (i, screen) in NSScreen.screens.enumerated() where i < screenRects.count {
                    if fs.contains("MAIN") || SkyLight.displayID(screen).map(fs.contains) == true { s.insert(i) }
                }
            }
            // 2) tam ekran alanı açmadan ekranı kaplayan pencereler (bazı oyunlar, oynatıcılar)
            for (i, r) in screenRects.enumerated() where snow.wins.contains(where: { w in
                abs(w.frame.minX - r.minX) < 1 && abs(w.frame.minY - r.minY) < 1
                    && abs(w.frame.width - r.width) < 1 && abs(w.frame.height - r.height) < 1
            }) {
                s.insert(i)
            }
        }
        if s != hiddenScreens {
            hiddenScreens = s
            applyVisibility()
        }
    }

    func applyVisibility() {
        for (k, (w, _)) in overlays.enumerated() {
            let i = k < overlayScreen.count ? overlayScreen[k] : -1
            let a: CGFloat = blacklisted || hiddenScreens.contains(i) ? 0 : 1
            if w.alphaValue != a { w.alphaValue = a }
        }
        if blacklisted { for p in [toyPanel as NSPanel?, dogPanel, bowlPanel] { place(p, at: nil) } }
    }

    /// İmleç gizli bir ekrandaysa tıklama panelleri hiçbir şeyi yakalamasın.
    var mouseOnHiddenScreen: Bool {
        if blacklisted { return true }
        return hiddenScreens.contains { $0 < screenRects.count && screenRects[$0].contains(snow.mouse) }
    }

    func resetHiding() {
        hiddenScreens = []
        if blacklisted { blacklisted = false; setPaused("blacklist", false) }
    }

    // MARK: Menü: "Önizlemede gizle"

    func makeHideMenuItem() -> NSMenuItem {
        let it = NSMenuItem(title: "Önizlemede gizle", action: nil, keyEquivalent: "")
        let m = NSMenu()
        m.delegate = self
        hideMenu = m
        it.submenu = m
        return it
    }

    /// Alt menü her açılışta yeniden kurulur (öndeki uygulama o an bilinir).
    func rebuildHideMenu() {
        guard let m = hideMenu else { return }
        m.removeAllItems()
        let fs = item("Tam ekran uygulamalarda gizle", #selector(toggleHideFullscreen), "")
        fs.state = hideFullscreen ? .on : .off
        m.addItem(fs)
        m.addItem(.separator())
        let head = NSMenuItem(title: "Bu uygulamalar öndeyken DoRe gözükmez:", action: nil, keyEquivalent: "")
        head.isEnabled = false
        m.addItem(head)
        let apps = hiddenApps
        if apps.isEmpty {
            let none = NSMenuItem(title: "Henüz uygulama yok", action: nil, keyEquivalent: "")
            none.isEnabled = false
            m.addItem(none)
        }
        for id in apps {
            let x = item(appName(id), #selector(removeHiddenApp(_:)), "")
            x.representedObject = id
            x.state = .on
            x.image = appIcon(id)
            x.toolTip = "Listeden çıkarmak için tıklayın"
            m.addItem(x)
        }
        m.addItem(.separator())
        if let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier,
           id != Bundle.main.bundleIdentifier, !apps.contains(id) {
            let x = item("Öndeki uygulamayı ekle: \(front.localizedName ?? appName(id))", #selector(addHiddenApp(_:)), "")
            x.representedObject = id
            x.image = appIcon(id)
            m.addItem(x)
        }
        m.addItem(item("Uygulama seç…", #selector(pickHiddenApp), ""))
    }

    func appName(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        let n = FileManager.default.displayName(atPath: url.path)
        return n.hasSuffix(".app") ? String(n.dropLast(4)) : n
    }

    func appIcon(_ id: String) -> NSImage? {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        let img = NSWorkspace.shared.icon(forFile: url.path)
        img.size = NSSize(width: 16, height: 16)
        return img
    }

    @objc func toggleHideFullscreen() {
        hideFullscreen.toggle()
        // pencerelerin tam ekran alanlarına girip girmeyeceği kurulurken belirlenir: önizlemeyi yeniden kur
        if sceneActive && !lockScene { startScene(lock: false) }
    }

    @objc func addHiddenApp(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String, !hiddenApps.contains(id) else { return }
        hiddenApps.append(id)
        refreshHiding()
    }

    @objc func removeHiddenApp(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        hiddenApps.removeAll { $0 == id }
        refreshHiding()
    }

    @objc func pickHiddenApp() {
        let p = NSOpenPanel()
        p.title = "DoRe'nin gizleneceği uygulamaları seçin"
        p.prompt = "Ekle"
        p.allowedContentTypes = [.application]
        p.allowsMultipleSelection = true
        p.canChooseDirectories = false
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        NSApp.activate(ignoringOtherApps: true)
        guard p.runModal() == .OK else { return }
        var apps = hiddenApps
        for url in p.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier, !apps.contains(id) {
                apps.append(id)
            }
        }
        hiddenApps = apps
        refreshHiding()
    }
}
