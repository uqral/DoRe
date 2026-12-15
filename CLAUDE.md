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
./release.sh 1.3 "notlar"        # sürümü artırır, dist.sh + imzalı zip/update.json; gh girişliyse GitHub'a yayımlar

# Görsel doğrulama (test paketi ve linter yok, doğrulama bununla yapılır):
build/DoRe.app/Contents/MacOS/DoRe --demo "$TMPDIR/kopek-demo"     # kilit sahnesi (01–20) + önizleme/pencereler (21–27) + çoklu ekran (28–35) + parkur (36–46) PNG + durumlar.txt
build/DoRe.app/Contents/MacOS/DoRe --dogsheet "$TMPDIR/kopek.png"  # köpeğin tüm karelerini tek görselde gösterir
KAR_PREVIEW=1 KAR_DEBUG=1 build/DoRe.app/Contents/MacOS/DoRe        # açılışta masaüstü önizlemesi + durum satırları
```

Bir davranışı ya da çizimi değiştirdikten sonra `--demo` / `--dogsheet` çıktısındaki PNG'leri açıp bak. Demo
senaryosu `Demo.swift` içindedir (uyuma → kapıdan bakma → dışarı çıkma → top atma/getirme → okşama → mama → halat/frizbi/kemik → kulübeye dönüş;
sonra sahte pencerelerle önizleme: pencerelere zıplama, sürüklenen pencerede gitme, inip mama yeme, yazarken ve
imleç gelince yoldan çekilme `27a–27e`);
yeni bir davranış eklersen oraya da bir adım ve anlık görüntü ekle.

Diğer ortam değişkenleri (`Common.swift` → `Settings`): `KAR_FPS=30|60` kare hızını sabitler, `KAR_SCALE`,
`KAR_RENDERER`, `KAR_POLL` (bu son ikisi eski kar simülasyonu içindir; uygulama ve demo çiziciyi `.layers`'a zorlar).

## Derleme hakkında dikkat

- `build.sh` kaynak dosyaları **tek tek** listeler. Yeni bir `.swift` dosyası eklersen `swiftc` satırına da ekle.
- `old/` (eski sürümler) ve `make_icon.swift` (eski bağımsız simge betiği) derlenmez. Simge artık uygulamanın
  kendisi tarafından üretilir: `DoRe --icon <klasör.iconset>` (`main.swift`), `build.sh` bunu çağırır.

## Mimari

**Tek dünya nesnesi: `Snow` (`Sim.swift`).** Tüm sahne durumu (köpek, top, kulübe, kalpler, zeminler, fare konumu,
zaman) bu sınıftadır. Köpek (`Dog.swift`), oyuncaklar (`Toy.swift`: `toys`,
`ToyKind` top/halat/frizbi/kemik), mama kabı (`Bowl.swift`), pencerelere çıkma (`Climb.swift`), okşama/kalpler ve kulübe kurulumu (`setUpKennel`,
`tearDownKennel`) `extension Snow` olarak ayrı dosyalara dağıtılmıştır. `Snow.step(dt)` tek simülasyon adımıdır;
hem canlı uygulama hem `--demo` onu çağırır. Pencere okuma (`wins`, `CGWindowListCopyWindowInfo`) önizlemede yeniden
kullanılır (10 Hz, fare basılıyken her kare); `SnowCap` kar yığınları ve kar tanesi
kodu eski masaüstü kar efektine aittir ve kapalıdır (`snowing = false`, `density = 0`, `autoDog = false`).

**Birden çok ekran.** `floors` her ekranın zeminidir; `setUpKennel` her zemine bir `Kennel`, `setUpBowl` her
kulübeye bir `Bowl`, `keepToys` her zemine dört oyuncak (`Toy.home` = zemin) koyar (`kennels`, `bowls` dizileri).
Köpek tektir: `kennel(for:)`, `fedBowl(for:)`, `bowlFor(_:)` onun ekranına göre seçer, `Dog.bowl` gittiği kaptır.
Ekran değiştirme `.descend` + `toFloor` ile olur: `adjacentFloors` ise kenardan atlar (`leapDown`), değilse `.leave`
ile çıkar, `travelFloor`'daki kulübeden `peek` ile yeniden doğar.

**Önizlemede gizlenme (`Hiding.swift`).** Tam ekran: sahne pencerelerinde `.fullScreenAuxiliary` yok
(`sceneBehavior`; macOS `.canJoinAllSpaces` pencereleri yine de tam ekran alanında gösterebiliyor). `updateFullscreen`
10 Hz'de o ekranın alanı tam ekransa (`SkyLight.fullscreenDisplays`, `SLSCopyManagedDisplaySpaces` → alan türü 4;
çentikli ekranlarda tam ekran pencere çentiğin altından başladığı için çerçeve karşılaştırması yetmez) ya da bir
pencere ekranı tümüyle kaplıyorsa o ekranın bindirmelerini `alphaValue = 0` yapar. Kara liste (`hiddenApps`, UserDefaults): öndeki uygulama listedeyse `blacklisted` → her şey
gizli, `setPaused("blacklist")`. Gizli ekranda tıklama panelleri ekran dışına alınır. Kilit ekranında devre dışı.

**Önizlemede yoldan çekilme (`Shy.swift`).** Dışarıdaki köpek pencerelerin önünde çizildiği için yazı alanını
örtebilir. `updateShy` her adımda bakar: `keyIdle` (son tuşa basıştan beri geçen süre; `AppDelegate` 10 Hz'de
`CGEventSource.secondsSinceLastEventType` ile okur, izin gerekmez) küçükse ve köpek öndeki pencereyi (`focusID`)
örtüyorsa (`dogCovers`), ya da imleç köpeğin üstündeyse ve köpek bir pencereyi örtüyorsa `shoo` çağrılır: pencere
örtmeyen en yakın boş zemine `.flee` ile koşar, yoksa hızlıca kulübesine (`.home`, `Dog.scared`) girer.
`shyUntil` dolana dek `nextAct` yalnızca oturur/yatar, kulübedeki köpek çıkmaz. Örtüyorken `petDog` okşamaz;
getirme/taşıma sırasında imleçten kaçmaz. Kilit ekranında devre dışı.

**Tek kopya (`SingleInstance.swift`).** `main.swift` uygulamayı başlatmadan önce `SingleInstance.ensure()` çağırır:
başka DoRe açıksa ve eski değilse (sürümü küçük ya da çalıştıktan sonra diskteki dosyası değişmiş) ona dağıtılmış
bildirim gönderip çıkar; eskiyse onu kapatır. Finder'dan yeniden açma `applicationShouldHandleReopen` ile gelir.
Geliştirirken ikinci kopya açmak için `DORE_ALLOW_SECOND=1` (yüklü DoRe açıkken `KAR_PREVIEW` testlerinde gerekir).

**Uygulama döngüsü (`App.swift` → `AppDelegate`).** `com.apple.screenIsLocked` / `screenIsUnlocked` dağıtılmış
bildirimleriyle `startScene(lock:)` / `stopScene()` çağrılır. Sahne yokken pencere, zamanlayıcı ve hesap yoktur;
bu temel bir tasarım kuralıdır (README'deki "CPU %0"). Sahne açıkken ekrana bağlı bir `CADisplayLink` `tick`'i
sürer: zaman ilerler → `snow.step` → her ekranın `OverlayView.update` → küçük panellerin yeri güncellenir → kare
hızı uyarlanır (`wantedFPS`: hareket varken 60, sakinken 30, uyurken 20).
Önizleme bir ayardır (UserDefaults `preview`): açılışta açıksa başlar; kilitlenince yerini kilit sahnesine
bırakır, `unlocked` önce hazır güncellemeyi kurmayı dener, sonra önizlemeyi yeniden kurar.

**Kilit ekranında görünme.** Pencereler `CGShieldingWindowLevel() + 1` seviyesinde, `canBecomeVisibleWithoutLogin`
ile açılır ve `SkyLight.moveToLockSpace` ile özel SkyLight API'si (`dlopen` + `dlsym`) üzerinden en üst seviyede
ayrı bir space'e taşınır. Bu özel bir arayüzdür; semboller bulunamazsa sessizce vazgeçilir. Önizleme modu
(`lock: false`) sahneyi ikiye böler (`OverlayView.Part`): `.scenery` (kulübe, kap, yerdeki oyuncaklar, kulübedeki
köpek) masaüstü simgelerinin altındaki seviyede, pencerelerin arkasında; `.dog` (dışarıdaki köpek, ağzındaki/uçan
oyuncak) tam ekran bir pencerede `.floating` seviyesinde. Köpek öndeki pencerelerin çerçeveleriyle maskelenir.
Panellerin seviyesi de buna göre değişir (`AppDelegate.setLevel`).

**Çizim (`Overlay.swift`).** Her ekran için ekranın alt şeridini (420 pt) kaplayan, fareyi geçiren saydam bir
`OverlayWindow` + `OverlayView` vardır. Çizim Core Animation katmanlarıyla yapılır; her karede yeniden çizim yok:
- Görseller gerçekçidir: `RealArt.swift` paketin Resources klasöründen `dore_atlas.png` + `dore.json` (kare grupları,
  ağız noktaları, kulübe ölçüleri), `kennel_back/front.png`, `ball.png`, `rope/frisbee/bone.png`, `bowl_empty/full.png`, `dore_icon.png` okur. Bunlar Codex'in
  ürettiği `Art/src/*.png` resimlerinden `Art/prepare.swift` ile üretilir (README → "Gerçekçi görseller"); yeni poz =
  Codex'e pembe zeminde yeni resim ürettirmek (`Art/uret.sh <ad>`, istem `Art/src/prompts/p_<ad>.txt`;
sandbox dışında çalışır) + `prepare.swift`'in sonundaki `add(...)` listesine eklemek. Dosyalar
  yoksa her şey eski çizim koduna döner (`DogArt` çizimleri, `Kennel.drawnBack/Front`, `Toy`/`Bowl` çizimleri).
- `DogArt` (`DogArt.swift`) tüm kareleri tek bir atlas `CGImage`'da tutar. Kare değişince
  yalnızca `contentsRect` değişir; yön `transform` ile ayna çevrilir (kameraya bakan karelerde çevrilmez).
  `Snow.frameFor(dog)` davranıştan kare indeksini seçer. Yeni poz eklemek = `DogArt.init`'e kare eklemek +
  `frameFor`'da kullanmak.
- Kulübe (`Kennel.swift`) iki önceden çizilmiş görüntüdür: arka (kapının karanlık içi) ve ön (duvarlar). Köpek
  `inKennel` olunca katmanı ikisinin arasına alınır, böylece yalnızca kapıdan görünür.

**Fare etkileşimi (`Toy.swift`, `Bowl.swift`).** Bindirme pencereleri tıklamayı geçirir; tutma/fırlatma, okşama ve
mama için üç küçük görünmez panel (`ToyPanel` — imlece en yakın oyuncak, `DogPanel`, `BowlPanel`) vardır. Bunlar hep açık kalır (kilit ekranının space'inden düşmesinler
diye), gerekmediğinde ekran dışına (-10000) itilir ve yalnızca imleç yakınındayken taşınır; her karede pencere
taşımak WindowServer'ı yorar.

**Köpek davranışı (`Dog.swift`).** `DogAct` durumlarından oluşan bir durum makinesi: `setAct` bir duruma girer,
`nextAct` süre dolunca sıradakini seçer, `grounded` / `airborne` her adımda fiziği ve duruma özgü işi yapar.
Kulübe döngüsü: `inside` → `peek` → dışarı → oyun/oturma/yatma → `home` → `enter` → `inside`. Oyuncağa göre
`afterPick`: halat → `shake`, kemik → `chew`, top/frizbi → getirme. Mama: `toBowl` → `eat`. Pencereler (yalnızca
önizleme): `climb` (koşup `jump` ile kenara sıçrar) / `descend` (kenara yürüyüp `leapDown`); pencerede ya da başka
ekrandayken `home`/`toBowl` istenirse `setAct` önce `descend`'e çevirir, asıl iş `pending`'de bekler.

**Parkur (`Agility.swift`).** `setUpCourses` her ekranda kulübe/kap/oyuncakların solundaki boşluğa sığdığı kadar
engel koyar (`Snow.courses`, öncelik: slalom, tünel, tahterevalli, engel). `.agility` durumunda `Dog.agility`
(`AgilityRun`) sırayla engelleri geçer; engel atlayışı `leap` + `pending = .agility` ile sürer. `agilityPose`
tahterevallide `lift`/eğimi, slalomda `depth`'i (±1, direklerin arkası/önü) ayarlar; yarıda kalırsa tahtadan
yumuşakça iner. Tahterevalliye alçak ucundan çıkılır, bu yüzden koşunun yönünü `tiltTarget` belirler. Çizim:
`AgilityLayers.back` köpeğin arkasında; `.front` (tünel gövdesi, engelin öndeki direği/kanadı, çift sıradaki
slalom direkleri) köpek parkurdayken önünde, değilken arkasında (`updateAgility` sırayı her karede denetler).
Görseller kodla çizilir (`AgilityArt`). Önizlemede parkurdaki köpek eşyalarla birlikte çizilir (`dogLow`).

**Güncelleme (`Updater.swift`).** `build.sh`, `Yayin/guncelleme-adresi.txt` ve `Yayin/acik-anahtar.txt`'yi
Info.plist'e `DOREUpdateURL`/`DOREUpdateKey` olarak gömer (test için `DORE_UPDATE_URL=file:///…/update.json`).
Açılıştan 20 sn sonra (`DORE_UPDATE_DELAY`) ve günde bir (`lastUpdateCheck`) denetlenir; zip Ed25519 ile doğrulanır,
kilit sahnesi yokken (`canInstall`; önizleme açıkken de olur, yeniden açılınca kayıtlı önizleme sürer) `replaceItemAt` ile
yerine konur ve yeniden açılır. Ayrımı `CFBundleVersion` (tamsayı) yapar:
her yayında artmalı (`release.sh` artırır). `Yayin/gizli/` asla paylaşılmaz.

## Koordinatlar

Simülasyon (`Snow`, `Dog`, `Toy`, `Bowl`) Quartz global koordinatları kullanır: sol üst köşe orijin, y **aşağı** doğru.
AppKit pencereleri sol alt orijinlidir; dönüşüm `mainH` (ilk ekranın yüksekliği) ile yapılır (`mainH - y`).
`DogArt` ve `Kennel` tuvalleri y **yukarı**dır (köpek tuvali 100×70 birim, ayaklar alttan 7 birim yukarıda). Köpek
ekranda `DogArt.scale` katı büyüklükte çizilir (gerçekçi atlasta `dore.json` → `scale`, şu an 1.5; boyu değiştirmek için
`Art/prepare.swift` içindeki `dogScale`'i değiştirip görselleri yeniden üret, kulübe de onunla büyür). Bir konum
hatası görürsen önce hangi uzayda olduğuna bak.
