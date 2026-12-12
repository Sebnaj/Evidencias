#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "$(uname -s)" == Darwin ]] || { echo "Se requiere macOS y Xcode Command Line Tools."; exit 1; }

version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Organizador/Info.plist)"
minimum="$(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' Organizador/Info.plist)"
[[ "$version" =~ ^[0-9]+(\.[0-9]+)*$ && "$minimum" =~ ^[0-9]+(\.[0-9]+)*$ ]] || exit 1
sdk="$(xcrun --sdk macosx --show-sdk-path)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
app="$work/staging/Organizador.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" dist-organizador
cp Organizador/Info.plist "$app/Contents/Info.plist"
cp AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
plutil -lint "$app/Contents/Info.plist"
for arch in arm64 x86_64; do
  echo "Compilando $arch..."
  xcrun --sdk macosx swiftc -swift-version 5 -parse-as-library -O -sdk "$sdk" \
    -target "$arch-apple-macos$minimum" Organizador/Organizador.swift \
    -o "$work/Organizador-$arch" -framework SwiftUI -framework AppKit \
    -framework PDFKit -framework UniformTypeIdentifiers
done
binary="$app/Contents/MacOS/Organizador"
xcrun lipo -create "$work/Organizador-arm64" "$work/Organizador-x86_64" -output "$binary"
chmod +x "$binary"
xcrun lipo "$binary" -verify_arch arm64 x86_64
file "$binary"
codesign --force --sign - "$app"
codesign --verify --strict --verbose=2 "$app"
ln -s /Applications "$work/staging/Applications"
dmg="dist-organizador/Organizador-$version-Universal.dmg"
hdiutil create -ov -volname "Organizador $version" -srcfolder "$work/staging" -format UDZO "$dmg"
hdiutil verify "$dmg"
(cd dist-organizador && shasum -a 256 "Organizador-$version-Universal.dmg" > "Organizador-$version-Universal.dmg.sha256")
echo "DMG: $dmg"
