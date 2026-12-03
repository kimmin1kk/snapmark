<p align="center"><img src="Resources/AppIcon.png" width="128" alt="Snapmark 아이콘"></p>

# Snapmark

> **macOS 전용**입니다 (macOS 14 Sonoma 이상). ScreenCaptureKit과 AppKit으로 만들어서 Windows나 Linux에서는 동작하지 않습니다.
>
> A macOS-only menu bar screenshot tool: press ⌥A, click a window or drag an area, mark it up in place, and copy.

맥 메뉴 막대 스크린샷 앱입니다. ⌥A로 찍고, 그 자리에서 표시하고, 바로 클립보드에 넣습니다.
네트워크를 쓰지 않고, 필요한 권한은 화면 기록 하나입니다.

> **바이브 코딩으로 만들었습니다.** 코드 대부분은 AI 코딩 도구(Claude Code)가 쓰고, 사람은 방향을 정하고 직접 써 보면서 고칠 점을 짚었습니다.
> 좌표 계산과 이미지 합성은 자동 테스트로 확인하지만, 화면 조작은 손으로만 확인했습니다. 버그가 있으면 이슈로 알려 주세요.

## 쓰는 법

| 동작 | 방법 |
|---|---|
| 캡처 시작 | **⌥A** (메뉴 막대 아이콘 → 영역 캡처도 됨) |
| 창 하나 찍기 | 커서를 창 위에 올리고 **클릭**. 위에 겹친 다른 창은 빼고 그 창만 찍힘 (창이 없는 곳을 클릭하면 화면 전체) |
| 영역 찍기 | **드래그**, Shift를 누르면 정사각형 |
| 영역 옮기기 | 도구를 고르지 않은 상태에서 영역 안을 드래그 |
| 영역 다시 고르기 | 주석이 없을 때 영역 밖을 드래그 |
| 클립보드에 복사 | **↩** / ⌘C / 영역 더블클릭 / 도구막대 ✓ |
| 파일로 저장 | **⌘S** → `~/Pictures/Snapmark/` |
| 취소 | Esc / 오른쪽 클릭 |
| 실행 취소 / 다시 실행 | ⌘Z / ⇧⌘Z |

### 그리기 도구

도구막대를 누르거나, 영역을 고른 뒤 아래 키를 누릅니다. 같은 키를 다시 누르면 도구가 풀립니다.

| 키 | 도구 | 메모 |
|---|---|---|
| R | 사각형 | Shift: 정사각형 |
| O | 원 | Shift: 정원 |
| A | 화살표 | Shift: 45° 단위 |
| L | 선 | Shift: 45° 단위 |
| M | 모자이크 | 드래그한 곳을 픽셀로 뭉갬 |
| T | 텍스트 | 클릭하고 입력, ↩로 확정, Esc로 취소 |
| 1–6 | 색 | 빨강, 노랑, 초록, 파랑, 검정, 흰색 |
| [ ] | 크기 | 지금 도구의 굵기 / 글자 크기 / 모자이크 세기를 4단계로. 스크롤이나 도구막대의 점 버튼으로도 바꿈 |

모니터가 여러 대면 모든 화면이 함께 멈추고, 마우스를 누른 화면에서 고릅니다.

## 설치

```sh
scripts/bundle.sh --install   # build/Snapmark.app을 만들고 ~/Applications 에 복사해 실행
```

처음 실행하면 **화면 기록 권한**을 묻습니다. 시스템 설정 → 개인정보 보호 및 보안 → 화면 및 시스템 오디오 기록에서 Snapmark를 켜고, 앱을 다시 실행합니다.

- **⌥A가 안 먹으면**: iShot 같은 다른 앱이 ⌥A를 쥐고 있는 것입니다. 그 앱을 끄거나 단축키를 바꾼 뒤, 메뉴 막대의 "⌥A 다시 등록"을 누릅니다.
- **다시 빌드한 뒤 권한이 꺼지면**: 개발자 인증서 없이 임시(ad-hoc) 서명이라, 빌드마다 서명이 바뀌어 macOS가 다른 앱으로 볼 수 있습니다. 설정에서 Snapmark를 지웠다가 다시 켭니다.
- 메뉴의 "로그인 시 자동 실행"으로 맥을 켤 때 같이 뜨게 할 수 있습니다.

## 구조

```
Sources/SnapmarkCore/   화면 없이 테스트하는 부분
  Geometry.swift          좌표 변환, 창 찾기, Shift 보정
  Annotation.swift        도구, 색, 주석 모델
  Renderer.swift          주석 그리기, 모자이크, 최종 이미지 합성
Sources/Snapmark/       메뉴 막대 앱
  AppDelegate.swift       메뉴, ⌥A, 권한, 캡처 시작
  HotKey.swift            전역 단축키 (Carbon RegisterEventHotKey)
  Capture.swift           ScreenCaptureKit 캡처, 창 목록
  Overlay.swift           화면별 오버레이 패널과 캡처 세션
  OverlayView.swift       영역 고르기, 그리기, 도구막대, 텍스트 입력
  Output.swift            클립보드, PNG 저장
scripts/
  bundle.sh               Snapmark.app 만들기, --install 로 설치
  make-icon.swift         앱 아이콘을 코드로 그려 Resources/AppIcon.icns 생성
```

- 오버레이와 저장 이미지는 같은 `Renderer` 함수로 그려서, 화면에서 본 그대로 저장됩니다.
- ⌥A를 누르는 순간 모든 화면을 원본 해상도로 찍어 두고 그 위에서 고릅니다. 그래서 캡처 중에 화면이 바뀌어도 상관없습니다.
- 창을 클릭하면 그 창만 ScreenCaptureKit으로 한 번 더 찍어 화면 사진 위에 덮습니다. 그래서 위에 겹쳐 있던 창이 빠지고, 창의 둥근 모서리 밖은 투명하게 남습니다.
- 클립보드에는 PNG와 TIFF를 함께 넣고, Retina 배율을 DPI로 기록해 붙여 넣으면 화면에서 본 크기로 나옵니다.

## 개발

```sh
swift test        # Core 테스트 (좌표, 자르기, 각 도구가 제자리에 그려지는지)
swift build       # 디버그 빌드
```

요구 사항: macOS 14 이상, Xcode 16 이상 (Swift 6 툴체인). 2026-12-03에 Xcode 27.2 / Swift 6.4.2 / macOS 27.2로 빌드와 테스트를 확인했습니다.

## 아직 없는 것

- 영역 크기 조절 핸들 (지금은 옮기기와 다시 고르기만 됨)
- 그린 주석을 골라서 옮기거나 지우기 (지금은 실행 취소만 됨)
- 단축키·저장 폴더 설정 화면
- 블러 방식 모자이크 (지금은 픽셀 방식만)

## 계획: 화면 녹화와 영상 편집

지금은 영상에 [Cap](https://github.com/CapSoftware/Cap)을 씁니다. Snapmark에 넣는다면 순서는 이렇게 생각하고 있습니다.

1. 녹화: 스크린샷과 같은 오버레이로 영역·창·화면을 고르고 녹화 (ScreenCaptureKit), 마이크 선택
2. 자르기: 앞뒤 잘라 내기, MP4·GIF 내보내기 (AVFoundation)
3. Cap 같은 꾸미기: 클릭한 곳 자동 확대, 배경과 여백, 커서 부드럽게

Cap 코드는 대부분 AGPLv3라서 가져다 쓰면 이 프로젝트도 AGPLv3가 되어야 합니다. 그래서 기능은 참고만 하고 코드는 직접 씁니다.

## 라이선스

[MIT](LICENSE)
