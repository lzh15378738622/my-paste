#!/bin/bash
# 确保存在名为 myPaste-signer 的自签名代码签名身份(专用钥匙串)。
# 目的:每次构建用同一证书签名,代码指纹(DR)不变,辅助功能授权不因重建失效。
#
# 为什么放专用钥匙串而不是登录钥匙串:
#   登录钥匙串里的私钥受 key partition list 保护,codesign 静默使用需要用户登录密码
#   (set-key-partition-list -k),无法无人值守。专用钥匙串密码由本脚本自持,
#   每次构建先解锁再签,完全自动。密码仅保护这一个自签名身份,泄露无实际价值。
set -euo pipefail

CERT_NAME="myPaste-signer"
KC_PATH="$HOME/Library/Keychains/${CERT_NAME}.keychain-db"
PASS_FILE="$HOME/.mypaste-signer-keychain-pass"

if [ ! -f "$KC_PATH" ]; then
    echo "==> 创建专用签名钥匙串 ${CERT_NAME}"
    PASS="$(openssl rand -hex 16)"
    umask 077
    printf '%s' "$PASS" > "$PASS_FILE"
    security create-keychain -p "$PASS" "$KC_PATH"
    # 不自动锁定(超时/睡眠都不锁)
    security set-keychain-settings "$KC_PATH"
    # 加入用户搜索域(保留现有钥匙串)
    EXISTING="$(security list-keychains -d user | sed 's/^"//;s/"$//' | tr '\n' ' ')"
    # shellcheck disable=SC2086
    security list-keychains -d user -s $EXISTING "$KC_PATH"

    echo "==> 生成自签名代码签名证书 ${CERT_NAME}(有效 10 年)"
    WORK="$(mktemp -d)"
    # codeSigning EKU 是被识别为签名身份的关键
    openssl req -newkey rsa:2048 -nodes -keyout "$WORK/key.pem" \
        -x509 -days 3650 \
        -subj "/CN=${CERT_NAME}" \
        -addext "keyUsage=critical,digitalSignature" \
        -addext "extendedKeyUsage=codeSigning" \
        -addext "basicConstraints=critical,CA:FALSE" \
        -out "$WORK/cert.pem" 2>/dev/null
    security unlock-keychain -p "$PASS" "$KC_PATH"
    security import "$WORK/key.pem" -k "$KC_PATH" -T /usr/bin/codesign
    security import "$WORK/cert.pem" -k "$KC_PATH"
    # 允许 codesign 静默使用私钥(等价于 CI 的做法)
    security set-key-partition-list -S apple-tool:,apple: -s -k "$PASS" "$KC_PATH" >/dev/null
    rm -rf "$WORK"
fi

# 每次构建确保钥匙串已解锁(重启后可能被锁)
security unlock-keychain -p "$(cat "$PASS_FILE")" "$KC_PATH"

# 校验:实际试签一个哑文件(自签名证书不受系统信任,find-identity 会漏报,
# 以 codesign 真实结果为准)
VERIFY_BIN="$(mktemp /tmp/mypaste-verify.XXXXXX)"
echo "verify" > "$VERIFY_BIN"
if ! codesign --force --sign "${CERT_NAME}" --keychain "$KC_PATH" --timestamp=none "$VERIFY_BIN" 2>/dev/null; then
    rm -f "$VERIFY_BIN"
    echo "错误:${CERT_NAME} 身份无法用于签名" >&2
    exit 1
fi
rm -f "$VERIFY_BIN"
echo "==> 签名身份就绪: ${CERT_NAME}($KC_PATH)"
