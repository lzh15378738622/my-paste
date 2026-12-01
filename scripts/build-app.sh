#!/bin/bash
# 构建 myPaste.app(Swift Package Manager + 手工组装 .app bundle + ad-hoc 签名)
# 用法: ./scripts/build-app.sh [debug|release]   (默认 release)
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
BIN=".build/$CONFIG/myPaste"
APP="build/myPaste.app"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG"

echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/myPaste"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>myPaste</string>
    <key>CFBundleDisplayName</key>
    <string>myPaste</string>
    <key>CFBundleExecutable</key>
    <string>myPaste</string>
    <key>CFBundleIdentifier</key>
    <string>com.lzhmini.mypaste</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>0.1.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
</dict>
</plist>
PLIST

echo "==> ad-hoc 签名"
codesign --force --sign - "$APP"

echo "==> 完成: $PWD/$APP"
echo "    把它拖到 /Applications(或任意固定位置)后打开即可。"
