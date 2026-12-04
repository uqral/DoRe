#!/bin/bash
# Başka Mac'lere dağıtılacak kurulum dosyasını üretir: ./dist.sh   (çıktı: dist/DoRe-<sürüm>.dmg)
# Uygulama hem Apple Silicon hem Intel için derlenir (macOS 14+). DMG içinde DoRe.app, Uygulamalar kısayolu ve
# "Önce Beni Oku.txt" kurulum rehberi bulunur. Developer ID ile imzalı/notarize değildir: ilk açılışta macOS onay ister.
set -euo pipefail
cd "$(dirname "$0")"

ARCHS="arm64 x86_64" ./build.sh

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
DMG="dist/DoRe-$VERSION.dmg"
STAGE="${TMPDIR:-/tmp}/dore-dist"

echo "→ DMG hazırlanıyor"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE" dist
cp -R build/DoRe.app "$STAGE/"
ln -s /Applications "$STAGE/Uygulamalar"
cp "Kurulum/Önce Beni Oku.txt" "$STAGE/"

hdiutil create -volname "DoRe" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG" >/dev/null
rm -rf "$STAGE"

echo "✓ hazır: $DMG ($(du -h "$DMG" | cut -f1 | xargs))"
