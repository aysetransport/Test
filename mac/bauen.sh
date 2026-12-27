#!/bin/bash
# Baut „Ayse CRM.app“ (Apple Silicon und Intel) und packt sie als DMG nach mac/dist/. Nur auf einem Mac mit Xcode.
set -euo pipefail
cd "$(dirname "$0")"
VERSION=${VERSION:-$(cat VERSION)}
swift build -c release --arch arm64 --arch x86_64
APP="dist/inhalt/Ayse CRM.app"
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" dist/icon.iconset
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/AyseCRM" "$APP/Contents/MacOS/"
for g in 16 32 128 256 512; do
  sips -z $g $g ../web/icon-rund.png --out "dist/icon.iconset/icon_${g}x${g}.png" >/dev/null
  if [ $g -lt 512 ]; then sips -z $((g * 2)) $((g * 2)) ../web/icon-rund.png --out "dist/icon.iconset/icon_${g}x${g}@2x.png" >/dev/null; fi
done
iconutil -c icns dist/icon.iconset -o "$APP/Contents/Resources/icon.icns"
python3 sprachen/erzeuge.py "$APP/Contents/Resources"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>de.aysetransport.crm.mac</string>
  <key>CFBundleName</key><string>Ayse CRM</string>
  <key>CFBundleExecutable</key><string>AyseCRM</string>
  <key>CFBundleIconFile</key><string>icon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>CFBundleDevelopmentRegion</key><string>de</string>
  <key>CFBundleLocalizations</key><array>$(cd "$APP/Contents/Resources" && for s in *.lproj; do printf '<string>%s</string>' "${s%.lproj}"; done)</array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.business</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
# Ohne Apple-Entwicklerkonto nur ad hoc signiert: macOS fragt beim ersten Start nach (docs/mac.md).
codesign --force --sign - "$APP"
ln -s /Applications dist/inhalt/Programme
hdiutil create -quiet -volname "Ayse CRM" -srcfolder dist/inhalt -ov -format UDZO "dist/Ayse-CRM-$VERSION.dmg"
ls -lh dist/*.dmg
