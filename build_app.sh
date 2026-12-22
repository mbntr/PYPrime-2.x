#!/bin/bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")" && pwd)"
cd "$ROOT"
# ARCHES="arm64 x86_64" (default, universal) or a single arch, e.g. ARCHES=x86_64.
read -ra ARCHES <<< "${ARCHES:-arm64 x86_64}"
ARCH_FLAGS=()
for a in "${ARCHES[@]}"; do ARCH_FLAGS+=(--arch "$a"); done
swift build -c release "${ARCH_FLAGS[@]}"
if [ -f .build/out/Products/Release/PYPrimeApp ]; then
    BIN=.build/out/Products/Release/PYPrimeApp
else
    BIN="$(find .build -type f -name PYPrimeApp -path '*Products*' -path '*Release*' | head -1)"
fi
[ -n "$BIN" ] || { echo "Built binary not found"; exit 1; }
# Single source of truth for the version: SystemInfo.swift.
VERSION="$(grep -o 'let appVersion = "[^"]*"' src/PYPrimeApp/Sources/PYPrimeApp/SystemInfo.swift | sed 's/.*"\([^" ]*\)".*/\1/')"
[ -n "$VERSION" ] || { echo "Could not read appVersion from SystemInfo.swift"; exit 1; }
BUILD="$(grep -o 'let appBuildNumber = "[^"]*"' src/PYPrimeApp/Sources/PYPrimeApp/SystemInfo.swift | sed 's/.*"\([^" ]*\)".*/\1/')"
[ -n "$BUILD" ] || { echo "Could not read appBuildNumber from SystemInfo.swift"; exit 1; }
echo "Architectures: $(lipo -archs "$BIN")"
APP="$ROOT/build/PYPrime.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/PYPrime"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>PYPrime</string>
<key>CFBundleIdentifier</key><string>com.pyprime.native</string>
<key>CFBundleName</key><string>PYPrime</string>
<key>CFBundleDisplayName</key><string>PYPrime</string>
<key>CFBundleShortVersionString</key><string>$VERSION</string>
<key>CFBundleVersion</key><string>$BUILD</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
</dict></plist>
PLIST
# App icon: generated from tools/make_icon.swift, cached in tools/assets.
ICON_PNG="$ROOT/tools/assets/AppIcon-1024.png"
[ -f "$ICON_PNG" ] || swift "$ROOT/tools/make_icon.swift" "$ICON_PNG"
ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for s in 16 32 64 128 256 512; do
    sips -z "$s" "$s" "$ICON_PNG" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z "$((s * 2))" "$((s * 2))" "$ICON_PNG" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
sips -z 1024 1024 "$ICON_PNG" --out "$ICONSET/icon_512x512@2x.png" >/dev/null
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET")"

codesign --force --sign - --identifier com.pyprime.native "$APP"
if [ "${#ARCHES[@]}" -gt 1 ]; then
    ZIP="$ROOT/build/PYPrime-macOS-universal.zip"
else
    ZIP="$ROOT/build/PYPrime-macOS-${ARCHES[0]}.zip"
fi
ditto -c -k --keepParent "$APP" "$ZIP"
echo "Built $APP and $ZIP"
