# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Proje

DoRe: macOS 14+ menü çubuğu uygulaması (`LSUIElement`). Ekran kilitlenince ekranın altında karlı bir kulübe ve
içinde yaşayan bir Cavalier King Charles köpeği belirir; kilit açılınca her şey kapanır. Xcode projesi yok, paket
yöneticisi yok: düz `swiftc` ile derlenen tek modül. Kod yorumları, menü metinleri ve README Türkçedir; bu dili koru.

Klasör, uygulama ve çalıştırılabilir `DoRe`, bundle id `com.local.dore`. Proje eskiden masaüstünde pencerelerin
üstüne kar yağdıran bir uygulamaydı; `KAR_*` ortam değişkenleri ve `Snow` gibi adlar o dönemden kalmadır.

## Komutlar

```bash
./build.sh                       # build/DoRe.app'i derler, simgeyi üretir, ad-hoc imzalar
open build/DoRe.app
./dist.sh                        # arm64+x86_64 derler, dist/DoRe-<sürüm>.dmg üretir (DMG rehberi: Kurulum/Önce Beni Oku.txt)

# Görsel doğrulama (test paketi ve linter yok, doğrulama bununla yapılır):
build/DoRe.app/Contents/MacOS/DoRe --demo "$TMPDIR/kopek-demo"     # kilit sahnesini oynatıp 12 adlı PNG kaydeder
build/DoRe.app/Contents/MacOS/DoRe --dogsheet "$TMPDIR/kopek.png"  # köpeğin tüm karelerini tek görselde gösterir
KAR_PREVIEW=1 KAR_DEBUG=1 build/DoRe.app/Contents/MacOS/DoRe        # açılışta masaüstü önizlemesi + durum satırları
```

Bir davranışı ya da çizimi değiştirdikten sonra `--demo` / `--dogsheet` çıktısındaki PNG'leri açıp bak. Demo
senaryosu `Demo.swift` içindedir (uyuma → kapıdan bakma → dışarı çıkma → top atma/getirme → okşama → kulübeye dönüş);
yeni bir davranış eklersen oraya da bir adım ve anlık görüntü ekle.

Diğer ortam değişkenleri (`Common.swift` → `Settings`): `KAR_FPS=30|60` kare hızını sabitler, `KAR_SCALE`,
`KAR_RENDERER`, `KAR_POLL` (bu son ikisi eski kar simülasyonu içindir; uygulama ve demo çiziciyi `.layers`'a zorlar).

## Derleme hakkında dikkat

- `build.sh` kaynak dosyaları **tek tek** listeler. Yeni bir `.swift` dosyası eklersen `swiftc` satırına da ekle.
- `old/` (eski sürümler) ve `make_icon.swift` (eski bağımsız simge betiği) derlenmez. Simge artık uygulamanın
  kendisi tarafından üretilir: `DoRe --icon <klasör.iconset>` (`main.swift`), `build.sh` bunu çağırır.

## Mimari

**Tek dünya nesnesi: `Snow` (`Sim.swift`).** Tüm sahne durumu (köpek, top, kulübe, kalpler, zeminler, fare konumu,
zaman) bu sınıftadır. Köpek (`Dog.swift`), top (`Ball.swift`), okşama/kalpler ve kulübe kurulumu (`setUpKennel`,
`tearDownKennel`) `extension Snow` olarak ayrı dosyalara dağıtılmıştır. `Snow.step(dt)` tek simülasyon adımıdır;
hem canlı uygulama hem `--demo` onu çağırır. `Snow` içindeki pencere okuma, `SnowCap` kar yığınları ve kar tanesi
kodu eski masaüstü kar efektine aittir ve kapalıdır (`snowing = false`, `density = 0`, `autoDog = false`).

**Uygulama döngüsü (`App.swift` → `AppDelegate`).** `com.apple.screenIsLocked` / `screenIsUnlocked` dağıtılmış
bildirimleriyle `startScene(lock:)` / `stopScene()` çağrılır. Sahne yokken pencere, zamanlayıcı ve hesap yoktur;
bu temel bir tasarım kuralıdır (README'deki "CPU %0"). Sahne açıkken ekrana bağlı bir `CADisplayLink` `tick`'i
sürer: zaman ilerler → `snow.step` → her ekranın `OverlayView.update` → küçük panellerin yeri güncellenir → kare
hızı uyarlanır (`wantedFPS`: hareket varken 60, sakinken 30, uyurken 20).

**Kilit ekranında görünme.** Pencereler `CGShieldingWindowLevel() + 1` seviyesinde, `canBecomeVisibleWithoutLogin`
ile açılır ve `SkyLight.moveToLockSpace` ile özel SkyLight API'si (`dlopen` + `dlsym`) üzerinden en üst seviyede
ayrı bir space'e taşınır. Bu özel bir arayüzdür; semboller bulunamazsa sessizce vazgeçilir. Önizleme modu
(`lock: false`) aynı sahneyi masaüstünde `.statusBar` seviyesinde, Dock'un üstünde gösterir.

**Çizim (`Overlay.swift`).** Her ekran için ekranın alt şeridini (420 pt) kaplayan, fareyi geçiren saydam bir
`OverlayWindow` + `OverlayView` vardır. Çizim Core Animation katmanlarıyla yapılır; her karede yeniden çizim yok:
- Görseller gerçekçidir: `RealArt.swift` paketin Resources klasöründen `dore_atlas.png` + `dore.json` (kare grupları,
  ağız noktaları, kulübe ölçüleri), `kennel_back/front.png`, `ball.png`, `dore_icon.png` okur. Bunlar Codex'in
  ürettiği `Art/src/*.png` resimlerinden `Art/prepare.swift` ile üretilir (README → "Gerçekçi görseller"); yeni poz =
  Codex'e pembe zeminde yeni resim ürettirmek + `prepare.swift`'in sonundaki `add(...)` listesine eklemek. Dosyalar
  yoksa her şey eski çizim koduna döner (`DogArt` çizimleri, `Kennel.drawnBack/Front`, `Ball.drawnImage`).
- `DogArt` (`DogArt.swift`) tüm kareleri tek bir atlas `CGImage`'da tutar. Kare değişince
  yalnızca `contentsRect` değişir; yön `transform` ile ayna çevrilir (kameraya bakan karelerde çevrilmez).
  `Snow.frameFor(dog)` davranıştan kare indeksini seçer. Yeni poz eklemek = `DogArt.init`'e kare eklemek +
  `frameFor`'da kullanmak.
- Kulübe (`Kennel.swift`) iki önceden çizilmiş görüntüdür: arka (kapının karanlık içi) ve ön (duvarlar). Köpek
  `inKennel` olunca katmanı ikisinin arasına alınır, böylece yalnızca kapıdan görünür.

**Fare etkileşimi (`Ball.swift`).** Bindirme pencereleri tıklamayı geçirir; tutma/fırlatma ve okşama için iki küçük
görünmez panel (`BallPanel`, `DogPanel`) vardır. Bunlar hep açık kalır (kilit ekranının space'inden düşmesinler
diye), gerekmediğinde ekran dışına (-10000) itilir ve yalnızca imleç yakınındayken taşınır; her karede pencere
taşımak WindowServer'ı yorar.

**Köpek davranışı (`Dog.swift`).** `DogAct` durumlarından oluşan bir durum makinesi: `setAct` bir duruma girer,
`nextAct` süre dolunca sıradakini seçer, `grounded` / `airborne` her adımda fiziği ve duruma özgü işi yapar.
Kulübe döngüsü: `inside` → `peek` → dışarı → oyun/oturma/yatma → `home` → `enter` → `inside`.

## Koordinatlar

Simülasyon (`Snow`, `Dog`, `Ball`) Quartz global koordinatları kullanır: sol üst köşe orijin, y **aşağı** doğru.
AppKit pencereleri sol alt orijinlidir; dönüşüm `mainH` (ilk ekranın yüksekliği) ile yapılır (`mainH - y`).
`DogArt` ve `Kennel` tuvalleri y **yukarı**dır (köpek tuvali 100×70 birim, ayaklar alttan 7 birim yukarıda). Köpek
ekranda `DogArt.scale` katı büyüklükte çizilir (gerçekçi atlasta `dore.json` → `scale`, şu an 1.5; boyu değiştirmek için
`Art/prepare.swift` içindeki `dogScale`'i değiştirip görselleri yeniden üret, kulübe de onunla büyür). Bir konum
hatası görürsen önce hangi uzayda olduğuna bak.
