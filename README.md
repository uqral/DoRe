# DoRe 🐾

Kilit ekranında kulübesinde yaşayan Cavalier King Charles köpeğimiz DoRe. macOS menü çubuğu uygulaması.

- Ekran kilitlenince ekranın altında karlı çatılı bir kulübe belirir; köpek içinde uyur, ara sıra kapıdan başını
  çıkarıp kameraya bakar, dışarı çıkıp koşar, yürür, oturup gülümser, oyun daveti yapar, kendi etrafında döner,
  kulübenin önünde kıvrılıp uyur, sonra yine kulübesine girip uyur (kapıdan "Z"ler çıkar).
- Oyuncakları kulübenin yanında durur: top, halat, frizbi, kemik. Hepsi fareyle tutup fırlatılabilir; köpek koşup
  (gerekirse havada) yakalar ve getirir. Frizbi uzun süzülür; halatı ağzına alıp sallar ve savurur; kemiği yatıp
  kemirir. Kimse atmazsa kendi kendine oynar.
- Mama kabına tıklayınca mama dökülür: köpek nerede olursa olsun (kulübede uyurken bile) koşup gelir, yer, bitirince
  dudaklarını yalar. Kap uzun süre boş kalırsa ara sıra gelip başını eğerek bakar.
- Birden çok ekran bağlıysa her ekranda bir kulübe, mama kabı ve oyuncak takımı olur. DoRe tektir ve ekranlar
  arasında gezer: yan yana ekranlarda kenardan öbürüne atlar, yan yana olmayanlarda bir kenardan çıkıp öbür
  ekrandaki kulübesinden başını uzatır. Hangi ekrandaki kaba mama dökülürse ya da oyuncak atılırsa oraya geçer.
- Köpeği fareyle okşayınca gözlerini kapatıp keyiflenir, kalpler çıkar; tıklayınca sevinçle zıplar.
- DoRe iki kez açılmaz: açıkken yeniden açılırsa var olan kopya menüsünü "DoRe zaten açık" satırıyla gösterir
  (pati simgesi görünmüyorsa uyarı verir). Daha yeni bir sürüm açılırsa eskisini kapatıp yerine geçer.
- Ekranın sol yanında bir parkur (köpek parkı) var: atlama engeli, slalom direkleri, tünel ve tahterevalli (ekran
  darsa sığdığı kadarı). DoRe ara sıra parkuru baştan sona koşar: engelin üstünden atlar, direklerin bir önünden
  bir arkasından geçerek slalom yapar, tünele girip öbür ucundan çıkar, tahterevallinin alçak ucundan tırmanır
  (ortayı geçince tahta öbür yana yatar), bitirince sevinçle zıplar. Her koşuda yön değişir.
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
Önizleme ayarı hatırlanır: açıkken ekran kilitlenirse kilit açılınca, açıkken uygulamadan çıkılırsa yeniden açılınca
masaüstüne geri gelir.

**Masaüstü önizlemesi:** kulübe, mama kabı ve oyuncaklar masaüstü düzeyinde, pencerelerin arkasında durur; yalnızca
DoRe pencerelerin üstünde dolaşır. Pencerelerin üst kenarına sıçrar, orada koşar, oturur, uyur; pencereden pencereye
atlar, sonra aşağı iner. Üstünde durduğu pencere sürüklenince onunla gider, sert sallanırsa atlar, pencere kapanırsa
düşer. Öndeki pencereler onu örter. Önizlemede bir pencereyi örterken imleç üstüne gelirse (okşanmak yerine) ya da
yazı yazılırken öndeki pencereyi örtüyorsa oradan kaçar: pencereleri örtmeyen en yakın boş yere ya da kulübesine
koşar, yazı sürdükçe yerinden pek kıpırdamaz. Boş masaüstünde ve kilit ekranında yine okşanır.

Önizlemede gizlenme (menü → "Önizlemede gizle"): bir uygulama tam ekrandayken o ekranda DoRe görünmez (açılıp
kapatılabilir); listeye eklenen uygulamalar öndeyken önizleme tümüyle gizlenir ve durur. Kilit ekranını etkilemez.

## Başka Mac'lere kurulum

```bash
./dist.sh        # → dist/DoRe-<sürüm>.dmg (Apple Silicon + Intel, macOS 14+)
```

DMG'yi paylaşın; içinde uygulama, Uygulamalar kısayolu ve `Önce Beni Oku.txt` kurulum rehberi vardır. Uygulama
Developer ID ile imzalı ve notarize olmadığı için macOS ilk açılışta bir kez onay ister (rehberde adım adım
anlatılır). Sürüm numarası `Info.plist` → `CFBundleShortVersionString`'den gelir.

## Güncelleme gönderme

DoRe kurulu Mac'lerde açılıştan 20 sn sonra ve günde bir `Yayin/guncelleme-adresi.txt` içindeki adresteki
`update.json`'a bakar (menüde "Sürüm …" satırı ve "Güncellemeleri denetle" de var). Yeni sürüm varsa indirir,
imzasını doğrular, kilit ekranında değilken kendini değiştirir ve yeniden açılır (önizleme açıksa sürer). İmza
`Yayin/gizli/ozel-anahtar.txt` ile atılır; uygulamada yalnızca açık anahtar (`Yayin/acik-anahtar.txt`) bulunur,
yani bu dosyaya sahip olmayan kimse güncelleme gönderemez.

```bash
./release.sh 1.3 "Yeni oyuncak"   # sürümü artırır, derler (DMG dahil), zip'ler, imzalar
# → dist/DoRe-1.3.zip + dist/update.json
```

Güncellemeler herkese açık `uqral/dore-guncelleme` deposunun sürümlerinde (Releases) durur; orada kod yok, yalnızca
imzalı zip ve update.json. `gh` girişliyse release.sh depoyu (yoksa) açar ve yeni sürümü oraya kendisi yükler;
girişli değilse yüklenecek iki dosyayı ve adresi yazar (`gh auth login`).

**`Yayin/gizli/ozel-anahtar.txt`'yi yedekle.** Kaybolursa kurulu uygulamalara bir daha güncelleme gönderilemez
(yeni anahtarla yeni DMG'yi elle kurmak gerekir). Kimseyle paylaşma, hiçbir yere yükleme (`.gitignore`'da).

## Görsel test

`build/DoRe.app/Contents/MacOS/DoRe --demo /tmp/kopek-demo` kilit ekranı sahnesini sahte bir ekranda
oynatıp (mama, oyuncaklar dahil), ardından masaüstü önizlemesini sahte pencerelerle oynatıp 27 karelik PNG
dizisi (28–35: birden çok ekran) ve `durumlar.txt` kaydeder. `--dogsheet /tmp/kopek.png` köpeğin tüm karelerini gösterir.
`KAR_PREVIEW=1` ile açılışta önizleme başlar, `KAR_DEBUG=1` durum satırları yazar.

## Gerçekçi görseller

DoRe, kulübe, mama kabı ve oyuncaklar fotoğraf gibi görünür. Resimler Codex'in görüntü üretimiyle DoRe'nin fotoğrafından üretildi
(`Art/src`, kullanılan istemler `Art/src/prompts`). Hepsi düz pembe (#FF00FF) zeminde üretilir; `Art/prepare.swift`
zemini siler, kareleri ayırır, köpeğin tuvaline hizalar, ağız noktalarını bulur ve `Resources/` altına yazar:

```bash
swiftc -O Art/prepare.swift -o "$TMPDIR/prepare" && "$TMPDIR/prepare" Art/src Resources
./build.sh
```

Yeni resim üretmek için: `Art/src/prompts/p_<ad>.txt` istemini yazıp `Art/uret.sh <ad>` (Codex ile; köpek
pozlarına DoRe'nin referans resimleri otomatik eklenir).

`build.sh` `Resources/` içeriğini uygulama paketine kopyalar. Bu dosyalar yoksa uygulama eski çizimlere döner.

Kod: `App.swift` (uygulama, kilit ekranı, menü), `Dog.swift` (köpeğin davranışları), `DogArt.swift` (kareler; gerçekçi
atlası `RealArt.swift` yükler, yoksa çizer),
`Kennel.swift` (kulübe), `Toy.swift` (oyuncaklar, dokunma panelleri), `Bowl.swift` (mama kabı), `Agility.swift` (parkur),
`Climb.swift` (pencerelere çıkma/inme), `Hiding.swift` (önizlemede tam ekran / kara liste gizlenmesi), `SingleInstance.swift` (tek kopya), `Updater.swift` (güncelleme), `Overlay.swift` (katmanlar), `Sim.swift`/`Common.swift`
(ortak altyapı; eski masaüstü kar simülasyonu da burada, kapalı), `Demo.swift`, `main.swift`.
