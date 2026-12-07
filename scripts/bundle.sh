#!/bin/zsh
# Snapmark.app을 만든다.  사용법: scripts/bundle.sh [--install]
#   --install  ~/Applications 로 복사하고 실행
# 환경 변수
#   SNAPMARK_VERSION=0.4.1   앱 버전 (배포 자동화가 태그에서 넣는다)
#   UNIVERSAL=1              Apple Silicon + Intel 둘 다 담은 앱으로 빌드
set -euo pipefail
cd "${0:A:h}/.."

VERSION="${SNAPMARK_VERSION:-0.19.0}"
APP="build/Snapmark.app"

ARCH_FLAGS=()
[[ "${UNIVERSAL:-0}" == "1" ]] && ARCH_FLAGS=(--arch arm64 --arch x86_64)
swift build -c release "${ARCH_FLAGS[@]}"
BIN="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)/Snapmark"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Snapmark"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"

# scripts/setup-signing.sh로 만든 로컬 인증서가 있으면 그걸로 서명한다 (빌드가 바뀌어도 화면 기록 권한 유지).
# 없으면 임시(ad-hoc) 서명: 다시 빌드할 때마다 권한을 다시 켜야 할 수 있다
SIGN_ID="Snapmark Local Signing"
if security find-certificate -c "$SIGN_ID" >/dev/null 2>&1; then
  codesign --force --sign "$SIGN_ID" --identifier dev.snapmark.app "$APP"
  echo "built $APP ($VERSION, signed: $SIGN_ID)"
else
  codesign --force --sign - --identifier dev.snapmark.app "$APP"
  echo "built $APP ($VERSION, ad-hoc signed; run scripts/setup-signing.sh once to keep permissions across builds)"
fi

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Snapmark 2>/dev/null || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/Snapmark.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/Snapmark.app
  echo "installed ~/Applications/Snapmark.app"
fi
