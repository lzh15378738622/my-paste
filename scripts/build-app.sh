#!/bin/bash
# 构建 myPaste.app(Swift Package Manager + 手工组装 .app bundle + ad-hoc 签名)
# 用法: ./scripts/build-app.sh [debug|release]   (默认 release)
set -euo pipefail

cd "$(dirname "$0")/.."

CONFIG="${1:-release}"
BIN=".build/$CONFIG/myPaste"
APP="build/Paste.app"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG"

echo "==> 组装 $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/myPaste"

# 图标(由 scripts/make-icon.swift 生成;缺失时重新生成)
if [ ! -f "Resources/AppIcon.icns" ]; then
    echo "==> 图标缺失,重新生成"
    swift scripts/make-icon.swift
fi
cp "Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Paste</string>
    <key>CFBundleDisplayName</key>
    <string>Paste</string>
    <key>CFBundleExecutable</key>
    <string>myPaste</string>
    <key>CFBundleIdentifier</key>
    <string>com.lzhmini.mypaste</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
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

CERT_NAME="myPaste-signer"
KC_PATH="$HOME/Library/Keychains/${CERT_NAME}.keychain-db"
SIGNED=0
if bash "$(dirname "$0")/ensure-signing-cert.sh"; then
    echo "==> 用固定证书 ${CERT_NAME} 签名"
    if codesign --force --sign "${CERT_NAME}" --keychain "$KC_PATH" --timestamp=none "$APP" 2>/dev/null; then
        SIGNED=1
    fi
fi

if [ "$SIGNED" = "1" ]; then
    echo "==> 已用固定证书签名:重建 .app 不会导致辅助功能授权失效"
else
    echo "==> 回退 ad-hoc 签名"
    codesign --force --sign - "$APP"
    cat <<'WARN'

!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!
!!  警告:本次为 ad-hoc 签名,代码指纹每次构建都会变化。        !!
!!  若之前授权过辅助功能,重建后授权会失效,需重新勾选:       !!
!!  系统设置 → 隐私与安全性 → 辅助功能 → 删除并重新勾选 myPaste !!
!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!!

WARN
fi

echo "==> 完成: $PWD/$APP"
echo "    把它拖到 /Applications(或任意固定位置)后打开即可。"
