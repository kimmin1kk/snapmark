#!/bin/zsh
# 이 맥에서만 쓰는 코드 서명 인증서("Snapmark Local Signing")를 로그인 키체인에 만든다. 한 번만 실행하면 된다.
#
# 왜: 임시(ad-hoc) 서명은 빌드마다 서명 해시가 바뀌어서, macOS가 화면 기록 권한을 예전 빌드에 묶어 둔 채
#     새 빌드를 막는다 (설정에서는 켜져 있는데 캡처가 안 되는 증상). 같은 인증서로 서명하면 빌드가 바뀌어도
#     권한이 유지된다. scripts/bundle.sh는 이 인증서가 있으면 자동으로 쓴다.
# 지우기: 키체인 접근 → 로그인 → "Snapmark Local Signing" 인증서와 키 삭제
set -euo pipefail

NAME="Snapmark Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "already exists: $NAME"
  exit 0
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cert.conf" <<EOF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical, CA:false
keyUsage = critical, digitalSignature
extendedKeyUsage = critical, codeSigning
EOF

# macOS 기본 openssl(LibreSSL)을 쓴다. 키체인이 읽을 수 있는 p12 형식으로 나온다
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
  -config "$TMP/cert.conf" -keyout "$TMP/key.pem" -out "$TMP/cert.pem" 2>/dev/null
PASS="snapmark-$RANDOM$RANDOM"
/usr/bin/openssl pkcs12 -export -inkey "$TMP/key.pem" -in "$TMP/cert.pem" \
  -name "$NAME" -passout "pass:$PASS" -out "$TMP/id.p12" 2>/dev/null

# codesign만 이 키를 묻지 않고 쓸 수 있게 허용한다
security import "$TMP/id.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign >/dev/null
echo "created: $NAME"
