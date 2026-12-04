// DoRe — tek kopya: uygulama ikinci kez açılırsa yeni kopya kapanır, açık olan kopya menüsünü "DoRe zaten açık"
// satırıyla açar (pati simgesi görünmüyorsa bir uyarı gösterir). Yeni açılan sürüm çalışandan daha yeniyse
// (ör. güncelleme sonrası elle açıldıysa) eskisini kapatıp onun yerine geçer.
// Test için ikinci kopyaya izin: DORE_ALLOW_SECOND=1

import AppKit

enum SingleInstance {
    static let notice = Notification.Name("com.local.dore.zatenAcik")

    static func build(of url: URL?) -> Int {
        guard let url, let b = Bundle(url: url) else { return 0 }
        return Int(b.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
    }

    /// Çalışan kopya eski mi: sürümü küçükse ya da açıldıktan sonra diskteki dosyası değiştirildiyse
    /// (uygulama yerinde güncellenmiş ama eski süreç açık kalmış).
    static func isOutdated(_ o: NSRunningApplication, than mine: Int) -> Bool {
        if build(of: o.bundleURL) < mine { return true }
        guard let launched = o.launchDate, let exe = o.executableURL,
              let mod = (try? exe.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        else { return false }
        return mod > launched.addingTimeInterval(1)
    }

    /// Başka bir DoRe açıksa: daha eskiyse kapatır ve devam eder; değilse ona haber verip bu kopyayı kapatır.
    static func ensure() {
        guard Settings.env["DORE_ALLOW_SECOND"] == nil, let id = Bundle.main.bundleIdentifier else { return }
        let me = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: id).filter { $0.processIdentifier != me }
        guard !others.isEmpty else { return }
        let mine = build(of: Bundle.main.bundleURL)
        if others.allSatisfy({ isOutdated($0, than: mine) }) {
            // eski sürüm açık kalmış: onu kapatıp yerine geç
            for o in others { o.terminate() }
            let deadline = Date().addingTimeInterval(3)
            while others.contains(where: { !$0.isTerminated }) && Date() < deadline {
                RunLoop.current.run(until: Date().addingTimeInterval(0.1))
            }
            for o in others where !o.isTerminated { o.forceTerminate() }
            return
        }
        DistributedNotificationCenter.default().postNotificationName(notice, object: nil, userInfo: nil,
                                                                     deliverImmediately: true)
        exit(0)
    }
}

extension AppDelegate {
    func listenForSecondLaunch() {
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(secondLaunch),
                                                            name: SingleInstance.notice, object: nil)
    }

    /// Biri DoRe'yi yeniden açmaya çalıştı: açık olduğunu söyle, menüyü aç.
    @objc func secondLaunch() {
        DispatchQueue.main.async { [self] in
            guard let button = statusItem?.button, let menu = statusItem.menu else { return }
            if let w = button.window, w.occlusionState.contains(.visible) {
                let note = NSMenuItem(title: "DoRe zaten açık 🐾", action: nil, keyEquivalent: "")
                note.isEnabled = false
                menu.insertItem(note, at: 0)
                menu.insertItem(.separator(), at: 1)
                alreadyOpenNote = note
                button.performClick(nil)
            } else {
                // pati simgesi görünmüyor (menü çubuğu dolu ya da gizli): uyarıyla bildir
                let a = NSAlert()
                a.messageText = "DoRe zaten açık"
                a.informativeText = "DoRe menü çubuğunda pati simgesiyle çalışıyor. Ayarlar için o simgeye tıklayın."
                NSApp.activate(ignoringOtherApps: true)
                a.runModal()
            }
        }
    }

    /// Menü kapanınca "zaten açık" satırını kaldırır.
    func removeAlreadyOpenNote(from menu: NSMenu) {
        guard let note = alreadyOpenNote, menu.index(of: note) >= 0 else { return }
        let i = menu.index(of: note)
        menu.removeItem(at: i)
        if i < menu.numberOfItems, menu.item(at: i)?.isSeparatorItem == true { menu.removeItem(at: i) }
        alreadyOpenNote = nil
    }
}
