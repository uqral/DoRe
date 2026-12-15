#!/bin/bash
# DoRe.app'i derler: ./build.sh   (çıktı: build/DoRe.app)
# Varsayılan yalnızca bu Mac'in mimarisi; her Mac için: ARCHS="arm64 x86_64" ./build.sh  (dist.sh bunu yapar)
set -euo pipefail
cd "$(dirname "$0")"

APP="build/DoRe.app"
TMP="${TMPDIR:-/tmp}/dore-build"
ARCHS="${ARCHS:-$(uname -m)}"
mkdir -p "$TMP"
export CLANG_MODULE_CACHE_PATH="$TMP/modcache"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

SOURCES=(Common.swift Sim.swift Dog.swift DogArt.swift RealArt.swift Kennel.swift Toy.swift Bowl.swift Climb.swift Shy.swift Agility.swift Hiding.swift SingleInstance.swift Updater.swift Metal.swift Overlay.swift App.swift Demo.swift main.swift)
BINS=()
for arch in $ARCHS; do
    echo "→ derleniyor ($arch)"
    swiftc -O -swift-version 5 -module-cache-path "$TMP/modcache" \
        -target "$arch-apple-macos14.0" \
        "${SOURCES[@]}" \
        -o "$TMP/DoRe-$arch"
    BINS+=("$TMP/DoRe-$arch")
done
lipo -create "${BINS[@]}" -output "$APP/Contents/MacOS/DoRe"

echo "→ görseller"
# gerçekçi kareler, kulübe, top (Art/prepare.swift ile Art/src'den üretilir; yoksa uygulama çizimlere döner)
cp Resources/*.png Resources/*.json "$APP/Contents/Resources/" 2>/dev/null || echo "  (Resources boş: çizim görselleri kullanılacak)"

echo "→ simge"
rm -rf "$TMP/AppIcon.iconset"
"$APP/Contents/MacOS/DoRe" --icon "$TMP/AppIcon.iconset"
iconutil -c icns "$TMP/AppIcon.iconset" -o "$APP/Contents/Resources/AppIcon.icns" \
    || echo "  (simge oluşturulamadı, uygulama simgesiz devam ediyor)"

cp Info.plist "$APP/Contents/Info.plist"
# güncelleme: adres (Yayin/guncelleme-adresi.txt) ve açık anahtar (Yayin/acik-anahtar.txt) uygulamaya gömülür.
# Adres boşsa uygulama güncelleme denetlemez. DORE_UPDATE_URL ile (test için) geçici olarak başka adres verilebilir.
UPDATE_URL="${DORE_UPDATE_URL:-$(tr -d "[:space:]" 2>/dev/null < Yayin/guncelleme-adresi.txt || true)}"
if [ -n "$UPDATE_URL" ] && [ -s Yayin/acik-anahtar.txt ]; then
    /usr/libexec/PlistBuddy -c "Add :DOREUpdateURL string $UPDATE_URL" "$APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Add :DOREUpdateKey string $(tr -d "[:space:]" < Yayin/acik-anahtar.txt)" "$APP/Contents/Info.plist"
    echo "→ güncelleme adresi: $UPDATE_URL"
else
    echo "  (güncelleme adresi yok: uygulama güncelleme denetlemeyecek)"
fi
codesign --force --sign - "$APP" >/dev/null
echo "✓ hazır: $APP"
