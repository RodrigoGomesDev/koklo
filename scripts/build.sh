#!/bin/sh
# Builds Koklo.app with the Command Line Tools alone (no Xcode).
#   sh scripts/build.sh            release build, installed in ~/Applications
#   sh scripts/build.sh --debug    debug build left in build/, with the --snapshot option
set -eu
cd "$(dirname "$0")/.."

CONFIG=release
if [ "${1:-}" = "--debug" ]; then CONFIG=debug; fi
VERSION=0.1.0

swift scripts/tokens.swift
swift build -c "$CONFIG" -Xswiftc -warnings-as-errors
BIN=$(swift build -c "$CONFIG" --show-bin-path)/Koklo

APP=build/Koklo.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Koklo"
cp -R Resources/Fonts Resources/Logo "$APP/Contents/Resources/"
# The example page only feeds the pictures taken by debug builds.
if [ "$CONFIG" = debug ]; then cp -R Resources/Example "$APP/Contents/Resources/"; fi

ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for size in 16 32 128 256 512; do
  cp "Resources/Icon/koklo-claro-$size.png" "$ICONSET/icon_${size}x${size}.png"
done
cp Resources/Icon/koklo-claro-32.png "$ICONSET/icon_16x16@2x.png"
cp Resources/Icon/koklo-claro-64.png "$ICONSET/icon_32x32@2x.png"
cp Resources/Icon/koklo-claro-256.png "$ICONSET/icon_128x128@2x.png"
cp Resources/Icon/koklo-claro-512.png "$ICONSET/icon_256x256@2x.png"
cp Resources/Icon/koklo-claro-1024.png "$ICONSET/icon_512x512@2x.png"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Koklo</string>
  <key>CFBundleDisplayName</key><string>Koklo</string>
  <key>CFBundleIdentifier</key><string>dev.rodrigogomes.koklo</string>
  <key>CFBundleExecutable</key><string>Koklo</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>CFBundleDevelopmentRegion</key><string>pt-BR</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSCameraUsageDescription</key><string>Um site que você está usando pediu a câmera.</string>
  <key>NSMicrophoneUsageDescription</key><string>Um site que você está usando pediu o microfone.</string>
  <key>NSAppTransportSecurity</key>
  <dict><key>NSAllowsArbitraryLoadsInWebContent</key><true/><key>NSAllowsLocalNetworking</key><true/></dict>
  <key>CFBundleURLTypes</key>
  <array><dict>
    <key>CFBundleURLName</key><string>Endereço da web</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>CFBundleURLSchemes</key><array><string>http</string><string>https</string></array>
  </dict></array>
  <key>CFBundleDocumentTypes</key>
  <array><dict>
    <key>CFBundleTypeName</key><string>Página da web</string>
    <key>CFBundleTypeRole</key><string>Viewer</string>
    <key>LSItemContentTypes</key><array><string>public.html</string><string>public.xhtml</string></array>
  </dict></array>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSHumanReadableCopyright</key><string>MIT License, Rodrigo Gomes</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$APP"

if [ "$CONFIG" = release ]; then
  mkdir -p "$HOME/Applications"
  rm -rf "$HOME/Applications/Koklo.app"
  cp -R "$APP" "$HOME/Applications/Koklo.app"
  echo "installed: ~/Applications/Koklo.app"
else
  echo "built: $APP"
fi
