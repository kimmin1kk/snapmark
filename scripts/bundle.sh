#!/bin/zsh
# Snapmark.app을 만든다.  사용법: scripts/bundle.sh [--install]
#   --install  ~/Applications 로 복사하고 실행
set -euo pipefail
cd "${0:A:h}/.."

VERSION="0.4.0"
APP="build/Snapmark.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Snapmark"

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
