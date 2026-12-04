#!/bin/bash
# Yeni sürüm yayımlar: ./release.sh 1.3 "Yenilikler: yeni oyuncak"
# Sürüm numarasını artırır (aynı sürüm verilirse artırmaz), dist.sh ile derler (DMG de üretilir), uygulamayı
# zip'ler, gizli anahtarla imzalar ve dist/ içine DoRe-<sürüm>.zip ile update.json'u yazar. Adres GitHub ise ve gh
# girişliyse ikisini güncelleme deposuna yeni sürüm olarak kendisi yükler (depo yoksa herkese açık olarak açar).
# DoRe'nin kurulu olduğu bütün Mac'ler en geç bir gün içinde (ya da menüden "Güncellemeleri denetle" ile) güncellenir.
set -euo pipefail
cd "$(dirname "$0")"

VERSION="${1:?kullanım: ./release.sh <sürüm> \"notlar\"}"
NOTES="${2:-}"
KEY="Yayin/gizli/ozel-anahtar.txt"
URLFILE="Yayin/guncelleme-adresi.txt"
[ -f "$KEY" ] || { echo "✗ gizli anahtar yok: $KEY (bkz. README → Güncelleme gönderme)"; exit 1; }
[ -s "$URLFILE" ] || { echo "✗ güncelleme adresi yok: $URLFILE"; exit 1; }
MANIFEST_URL=$(tr -d '[:space:]' < "$URLFILE")

OLD=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Info.plist)
OLDV=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
if [ "$VERSION" = "$OLDV" ]; then BUILD=$OLD; else BUILD=$((OLD + 1)); fi
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" Info.plist
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" Info.plist
echo "→ sürüm $VERSION (build $BUILD)"

./dist.sh

ZIP="dist/DoRe-$VERSION.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "build/DoRe.app" "$ZIP"

# zip'in adresi: GitHub'da …/releases/latest/download/update.json → …/releases/download/v<sürüm>/<zip>;
# başka yerlerde update.json ile aynı klasör
case "$MANIFEST_URL" in
    */releases/latest/download/*) ZIP_URL="${MANIFEST_URL%%/releases/latest/download/*}/releases/download/v$VERSION/$(basename "$ZIP")" ;;
    *) ZIP_URL="${MANIFEST_URL%/*}/$(basename "$ZIP")" ;;
esac

TOOL="${TMPDIR:-/tmp}/dore-imza"
export CLANG_MODULE_CACHE_PATH="${TMPDIR:-/tmp}/dore-build/modcache"
swiftc -O -module-cache-path "$CLANG_MODULE_CACHE_PATH" Yayin/imza.swift -o "$TOOL"
"$TOOL" manifest "$KEY" "$ZIP" "$VERSION" "$BUILD" "$ZIP_URL" "$NOTES" > dist/update.json

echo
echo "✓ yüklenecek dosyalar hazır:"
echo "   dist/$(basename "$ZIP")"
echo "   dist/update.json"
AUTO=""
case "$MANIFEST_URL" in
    https://github.com/*/releases/latest/download/*)
        REPO="${MANIFEST_URL#https://github.com/}"; REPO="${REPO%%/releases/*}"
        if command -v gh >/dev/null && gh auth status >/dev/null 2>&1; then
            if ! gh repo view "$REPO" >/dev/null 2>&1; then
                echo "→ güncelleme deposu açılıyor (herkese açık, içinde kod yok): $REPO"
                gh repo create "$REPO" --public --add-readme \
                    --description "DoRe güncellemeleri (yalnızca imzalı sürümler)"
            fi
            echo "→ GitHub'a yükleniyor: $REPO (v$VERSION)"
            gh release create "v$VERSION" "$ZIP" dist/update.json -R "$REPO" --title "DoRe $VERSION" --notes "${NOTES:-DoRe $VERSION}"
            AUTO=1
        else
            echo
            echo "gh girişli değil (gh auth login). Elle yüklemek için: https://github.com/$REPO/releases/new"
            echo "  • Etiket (tag): v$VERSION    • Başlık: DoRe $VERSION"
            echo "  • Bu iki dosyayı sürükleyip bırak, \"Publish release\" de."
        fi
        ;;
    *)
        echo
        echo "İkisini de şuraya yükle: ${MANIFEST_URL%/*}/"
        ;;
esac
[ -n "$AUTO" ] && echo "✓ yayımlandı." || true
echo "Yüklenince kurulu DoRe'ler kendiliğinden güncellenir (kontrol: $MANIFEST_URL)."
