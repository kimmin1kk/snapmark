#!/bin/zsh
# CHANGELOG.md에서 한 버전의 항목을 꺼내 릴리스 노트로 출력한다. 항목이 없으면 실패한다.
#   scripts/release-notes.sh v0.8.0 [sha256]
set -euo pipefail
TAG="${1:?usage: release-notes.sh <tag> [sha256]}"
SHA="${2:-}"
cd "$(dirname "$0")/.."

SECTION=$(awk -v tag="## $TAG" '
  $0 == tag { found = 1; next }
  found && /^## / { exit }
  found { print }
' CHANGELOG.md | sed -e '/./,$!d')   # 앞쪽 빈 줄 제거

if [[ -z "${SECTION//[[:space:]]/}" ]]; then
  echo "CHANGELOG.md has no section for $TAG. Add '## $TAG' with the changes before tagging." >&2
  exit 1
fi

print -r -- "$SECTION"
cat <<'FOOT'

---

**Install / 설치**: `brew install --cask kimmin1kk/tap/snapmark`, or download the zip below and move Snapmark.app to Applications. Update with `brew upgrade --cask snapmark`.
아래 zip을 받아 Snapmark.app을 응용 프로그램 폴더로 옮겨도 됩니다. 업데이트는 `brew upgrade --cask snapmark`.

Not notarized by Apple yet: the first time, open System Settings → Privacy & Security and click **Open Anyway**. After an update, macOS may ask for Screen Recording permission again.
아직 Apple 공증 전이라 처음 열 때 시스템 설정 → 개인정보 보호 및 보안에서 **그래도 열기**를 누르세요. 업데이트 후 화면 기록 권한을 다시 물을 수 있습니다.
FOOT
if [[ -n "$SHA" ]]; then
  print -r -- ""
  print -r -- "sha256: \`$SHA\`"
fi
