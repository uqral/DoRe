# DoRe 🐾

Kilit ekranında kulübesinde yaşayan Cavalier King Charles köpeğimiz DoRe. macOS menü çubuğu uygulaması.

- Ekran kilitlenince ekranın altında karlı çatılı bir kulübe belirir; köpek içinde uyur, ara sıra kapıdan başını
  çıkarıp kameraya bakar, dışarı çıkıp koşar, yürür, oturup gülümser, oyun daveti yapar, kendi etrafında döner,
  kulübenin önünde kıvrılıp uyur, sonra yine kulübesine girip uyur (kapıdan "Z"ler çıkar).
- Top kulübenin yanında durur. Fareyle tutup fırlatılabilir; köpek koşup (gerekirse havada) yakalar ve getirir.
  Kimse atmazsa topla kendi kendine oynar: burnuyla iter, havaya atar, peşinden koşar.
- Köpeği fareyle okşayınca gözlerini kapatıp keyiflenir, kalpler çıkar; tıklayınca sevinçle zıplar.
- Kilit açılınca her şey kapanır: pencere, zamanlayıcı, hesap yok (ölçülen CPU: %0).

Kilit ekranında görünmek için pencereler macOS'un resmi olmayan SkyLight arayüzüyle en üst seviyedeki ayrı bir
alana taşınır (kilit ekranında görünen "Dynamic Island" uygulamalarının yolu). Bu yol çalışmazsa kilit ekranında
hiçbir şey görünmez; uygulama yine de yük bindirmez.

## Derleme ve çalıştırma

```bash
./build.sh
open build/DoRe.app
```

Menü: kilit ekranında köpek (aç/kapat), önizle (sahneyi masaüstünde gösterir), oturum açılışında başlat, çıkış.

## Başka Mac'lere kurulum

```bash
./dist.sh        # → dist/DoRe-1.0.dmg (Apple Silicon + Intel, macOS 14+)
```

DMG'yi paylaşın; içinde uygulama, Uygulamalar kısayolu ve `Önce Beni Oku.txt` kurulum rehberi vardır. Uygulama
Developer ID ile imzalı ve notarize olmadığı için macOS ilk açılışta bir kez onay ister (rehberde adım adım
anlatılır). Sürüm numarası `Info.plist` → `CFBundleShortVersionString`'den gelir.

## Görsel test

`build/DoRe.app/Contents/MacOS/DoRe --demo /tmp/kopek-demo` kilit ekranı sahnesini sahte bir ekranda
oynatıp karelerini PNG olarak kaydeder. `--dogsheet /tmp/kopek.png` köpeğin tüm karelerini gösterir.
`KAR_PREVIEW=1` ile açılışta önizleme başlar, `KAR_DEBUG=1` durum satırları yazar.

## Gerçekçi görseller

DoRe, kulübe ve top fotoğraf gibi görünür. Resimler Codex'in görüntü üretimiyle DoRe'nin fotoğrafından üretildi
(`Art/src`, kullanılan istemler `Art/src/prompts`). Hepsi düz pembe (#FF00FF) zeminde üretilir; `Art/prepare.swift`
zemini siler, kareleri ayırır, köpeğin tuvaline hizalar, ağız noktalarını bulur ve `Resources/` altına yazar:

```bash
swiftc -O Art/prepare.swift -o "$TMPDIR/prepare" && "$TMPDIR/prepare" Art/src Resources
./build.sh
```

`build.sh` `Resources/` içeriğini uygulama paketine kopyalar. Bu dosyalar yoksa uygulama eski çizimlere döner.

Kod: `App.swift` (uygulama, kilit ekranı, menü), `Dog.swift` (köpeğin davranışları), `DogArt.swift` (kareler; gerçekçi
atlası `RealArt.swift` yükler, yoksa çizer),
`Kennel.swift` (kulübe), `Ball.swift` (top, dokunma panelleri), `Overlay.swift` (katmanlar), `Sim.swift`/`Common.swift`
(ortak altyapı; eski masaüstü kar simülasyonu da burada, kapalı), `Demo.swift`, `main.swift`.
