// DoRe — kendi kendini güncelleme.
// Info.plist'teki `DOREUpdateURL` adresindeki update.json'a bakar: açılıştan kısa süre sonra, sonra günde bir
// (saat başı "son denetimden 24 saat geçti mi" diye sorar; Mac uykudan uyansa da gün atlanmaz), ya da menüden.
// Yeni sürüm varsa zip'i indirir, Ed25519 imzasını `DOREUpdateKey` ile doğrular (imzayı yalnızca geliştiricinin
// bilgisayarındaki gizli anahtar atabilir), uygulamayı yerinde değiştirir ve yeniden başlatır.
// Kilit ekranındayken kurulum yapılmaz; kilit açılınca kurulur. Önizleme açıkken kurulabilir (yeniden açılınca sürer).
// Yayımlamak için: ./release.sh <sürüm> "notlar" (README → "Güncelleme gönderme").

import AppKit
import CryptoKit

struct UpdateInfo: Decodable {
    let version: String
    let build: Int
    let url: String
    let signature: String
    let notes: String?
}

final class Updater {
    static let shared = Updater()

    let manifestURL: URL? = (Bundle.main.object(forInfoDictionaryKey: "DOREUpdateURL") as? String)
        .flatMap { $0.isEmpty ? nil : URL(string: $0) }
    let publicKey: Curve25519.Signing.PublicKey? = (Bundle.main.object(forInfoDictionaryKey: "DOREUpdateKey") as? String)
        .flatMap { Data(base64Encoded: $0) }
        .flatMap { try? Curve25519.Signing.PublicKey(rawRepresentation: $0) }
    var currentBuild: Int { Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 }
    var currentVersion: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?" }

    /// menüde gösterilen durum satırı
    private(set) var status = ""
    var onStatus: (() -> Void)?
    /// kilit ekranı sahnesi yokken true (kurulum o zaman yapılır)
    var canInstall: () -> Bool = { true }

    private var busy = false
    private var ready: (app: URL, info: UpdateInfo)?
    private var timer: Timer?
    private let lastCheckKey = "lastUpdateCheck"
    private let interval: TimeInterval = 24 * 3600

    var enabled: Bool { manifestURL != nil && publicKey != nil }

    func start() {
        guard enabled else { return }
        let delay = Double(Settings.env["DORE_UPDATE_DELAY"] ?? "") ?? 20
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { self.check(manual: false) }
        timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in self?.checkIfDue() }
        timer?.tolerance = 600
    }

    /// Günde bir denetim: son başarılı denetimden bu yana 24 saat geçtiyse.
    func checkIfDue() {
        let last = UserDefaults.standard.double(forKey: lastCheckKey)
        if Date().timeIntervalSince1970 - last >= interval { check(manual: false) }
        else { installIfReady() }
    }

    private func setStatus(_ s: String) {
        if !s.isEmpty { NSLog("DoRe güncelleme: %@", s) }
        status = s
        onStatus?()
    }

    func check(manual: Bool) {
        guard enabled, let url = manifestURL else {
            if manual { setStatus("Güncelleme adresi ayarlanmamış") }
            return
        }
        if ready != nil {
            if manual, !canInstall() { setStatus("Yeni sürüm hazır: kilit açılınca kurulacak") }
            installIfReady()
            return
        }
        guard !busy else { return }
        busy = true
        if manual { setStatus("Güncellemeler denetleniyor…") }
        let req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        URLSession.shared.dataTask(with: req) { data, response, _ in
            let ok = (response as? HTTPURLResponse).map { (200..<300).contains($0.statusCode) } ?? true
            DispatchQueue.main.async { self.gotManifest(ok ? data : nil, manual: manual) }
        }.resume()
    }

    private func gotManifest(_ data: Data?, manual: Bool) {
        guard let data, let info = try? JSONDecoder().decode(UpdateInfo.self, from: data) else {
            busy = false
            if manual { setStatus("Güncelleme sunucusuna ulaşılamadı") }
            return
        }
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: lastCheckKey)
        guard info.build > currentBuild else {
            busy = false
            setStatus(manual ? "DoRe güncel" : "")
            return
        }
        guard let zipURL = URL(string: info.url) else { busy = false; return }
        setStatus("Yeni sürüm \(info.version) indiriliyor…")
        URLSession.shared.downloadTask(with: zipURL) { file, _, _ in
            // indirilen dosya bu blok bitince silinir: hemen kalıcı bir yere al
            var kept: URL?
            if let file {
                let dst = FileManager.default.temporaryDirectory.appendingPathComponent("DoRe-\(info.build).zip")
                try? FileManager.default.removeItem(at: dst)
                if (try? FileManager.default.moveItem(at: file, to: dst)) != nil { kept = dst }
            }
            DispatchQueue.main.async { self.downloaded(kept, info) }
        }.resume()
    }

    private func downloaded(_ zip: URL?, _ info: UpdateInfo) {
        busy = false
        guard let zip, let data = try? Data(contentsOf: zip), let key = publicKey,
              let sig = Data(base64Encoded: info.signature) else {
            setStatus("Güncelleme indirilemedi")
            return
        }
        guard key.isValidSignature(sig, for: data) else {
            setStatus("Güncellemenin imzası tutmadı, kurulmadı")
            try? FileManager.default.removeItem(at: zip)
            return
        }
        // uygulamanın durduğu diskte geçici bir klasöre aç (yerine koyma aynı diskte olmalı)
        let dest = Bundle.main.bundleURL
        guard let tmp = try? FileManager.default.url(for: .itemReplacementDirectory, in: .userDomainMask,
                                                     appropriateFor: dest, create: true) else {
            setStatus("Güncelleme açılamadı"); return
        }
        let unzip = Process()
        unzip.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unzip.arguments = ["-x", "-k", zip.path, tmp.path]
        try? unzip.run(); unzip.waitUntilExit()
        try? FileManager.default.removeItem(at: zip)
        guard unzip.terminationStatus == 0,
              let app = (try? FileManager.default.contentsOfDirectory(at: tmp, includingPropertiesForKeys: nil))?
                .first(where: { $0.pathExtension == "app" }),
              let b = Bundle(url: app), b.bundleIdentifier == Bundle.main.bundleIdentifier,
              Int(b.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0 > currentBuild else {
            setStatus("Güncelleme dosyası bozuk")
            return
        }
        ready = (app, info)
        setStatus(canInstall() ? "Sürüm \(info.version) kuruluyor…" : "Sürüm \(info.version) hazır: kilit açılınca kurulacak")
        installIfReady()
    }

    /// Hazır bir güncelleme varsa ve sahne kapalıysa kurar.
    func installIfReady() {
        guard let (app, info) = ready, canInstall() else { return }
        let dest = Bundle.main.bundleURL
        if dest.path.contains("/AppTranslocation/") || dest.path.hasPrefix("/Volumes/") {
            setStatus("Güncelleme için DoRe'yi Uygulamalar klasörüne taşıyın")
            return
        }
        do {
            _ = try FileManager.default.replaceItemAt(dest, withItemAt: app)
        } catch {
            // macOS "Uygulama Yönetimi" izni vermediyse: hazır sürüm saklanır, sahne bir dahaki kapanışta yeniden denenir
            setStatus("Sürüm \(info.version) kurulamadı: Sistem Ayarları › Gizlilik ve Güvenlik › Uygulama Yönetimi'nden DoRe'ye izin verin")
            NSLog("DoRe güncelleme: \(error)")
            return
        }
        ready = nil
        // indirilen dosyaya karantina işareti konmaz; yine de temizle ki macOS yeniden onay istemesin
        let x = Process()
        x.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        x.arguments = ["-dr", "com.apple.quarantine", dest.path]
        try? x.run(); x.waitUntilExit()
        // yeni sürümü aç, bu süreci kapat
        let relaunch = Process()
        relaunch.executableURL = URL(fileURLWithPath: "/bin/sh")
        relaunch.arguments = ["-c", "sleep 1; /usr/bin/open \"$0\"", dest.path]
        try? relaunch.run()
        NSApp.terminate(nil)
    }
}
