#!/bin/zsh
# Snapmark.app을 만든다.  사용법: scripts/bundle.sh [--install]
#   --install  ~/Applications 로 복사하고 실행
set -euo pipefail
cd "${0:A:h}/.."

VERSION="0.2.0"
APP="build/Snapmark.app"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Snapmark"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Snapmark"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"

# 개발자 인증서가 없어서 임시(ad-hoc) 서명한다.
# 다시 빌드하면 서명이 바뀌어 화면 기록 권한을 다시 켜야 할 수 있다 (README 참고)
codesign --force --sign - --identifier dev.snapmark.app "$APP"
echo "built $APP ($VERSION)"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x Snapmark 2>/dev/null || true
  mkdir -p ~/Applications
  rm -rf ~/Applications/Snapmark.app
  cp -R "$APP" ~/Applications/
  open ~/Applications/Snapmark.app
  echo "installed ~/Applications/Snapmark.app"
fi
