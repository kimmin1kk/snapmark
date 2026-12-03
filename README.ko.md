<div align="center">

<br>

<img src="assets/wordmark.png" alt="SNAPMARK" width="62%">

<br>
<br>

<img src="assets/icon.png" alt="Snapmark 아이콘: 코랄에서 보라로 넘어가는 둥근 사각형 위에 흰 뷰파인더 모서리, 화살표, 노란 형광펜 획" width="168">

<br>
<br>

**<kbd>⌥</kbd> <kbd>A</kbd> 누르고, 창 클릭하고, 표시하고, <kbd>↩</kbd>. 끝.**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-ff7a5c?labelColor=black&logo=apple&logoColor=white&style=flat-square)](#요구-사항)
[![Swift 6](https://img.shields.io/badge/Swift-6-f54085?labelColor=black&logo=swift&logoColor=white&style=flat-square)](Package.swift)
[![Offline](https://img.shields.io/badge/network-none-6b45f5?labelColor=black&style=flat-square)](#개인정보)
[![License: MIT](https://img.shields.io/badge/license-MIT-white?labelColor=black&style=flat-square)](LICENSE)
[![Vibe coded](https://img.shields.io/badge/vibe%20coded-Claude%20Code-d97757?labelColor=black&style=flat-square)](#바이브-코딩)

[English](README.md) | [한국어](README.ko.md)

**Snapmark**는 **macOS 전용** 메뉴 막대 스크린샷 앱입니다.<br>
화면을 멈추고, 창이나 영역을 고르고, 그 자리에서 표시한 뒤 키 하나로 복사합니다.<br>
편집기 창도, 계정도, 네트워크도 없습니다.

</div>

## 설치

```sh
git clone https://github.com/kimmin1kk/snapmark.git
cd snapmark
scripts/setup-signing.sh        # 한 번만: 다시 빌드해도 권한이 유지되도록 로컬 서명 인증서 만들기
scripts/bundle.sh --install     # Snapmark.app을 만들어 ~/Applications 에 넣고 실행
```

처음 실행하면 시스템 설정 → 개인정보 보호 및 보안 → **화면 및 시스템 오디오 기록**에서 Snapmark를 켜고, 다시 실행합니다.

<br>

## 할 수 있는 것

- **창이든 영역이든.**<br>
  <kbd>⌥</kbd> <kbd>A</kbd>를 누르면 모든 화면이 멈추고, 커서 아래 창이 밝게 강조됩니다.<br>
  클릭하면 그 창만 찍힙니다. 위에 겹쳐 있던 다른 창은 빠집니다.<br>
  드래그하면 영역, <kbd>⇧</kbd>를 누르면 정사각형입니다.

- **그 자리에서 표시.**<br>
  선택 영역 옆에 도구막대가 붙습니다: 사각형, 원, 화살표, 선, 모자이크, 텍스트.<br>
  도구마다 키 하나, 기본 색은 <kbd>1</kbd>–<kbd>6</kbd>, <kbd>⇧</kbd>를 누르면 선은 45° 단위, 도형은 정사각·정원입니다.<br>
  다른 색이 필요하면 <kbd>C</kbd>로 툴바 바로 옆에 macOS 색상 패널을 엽니다. 색상환, 슬라이더, 저장해 둔 색, 멈춘 화면에서 색을 찍는 스포이드를 쓸 수 있습니다.<br>
  마지막에 쓴 색은 다음 캡처에도 그대로 남습니다.

- **세기를 고르는 모자이크.**<br>
  도구를 고르면 툴바에 슬라이더가 붙습니다: 모자이크 세기(3–48), 선 굵기(1–20), 글자 크기(10–72).<br>
  끌어서 바꾸거나 <kbd>[</kbd> <kbd>]</kbd>, 스크롤로 조금씩 바꿉니다. 값은 다음 캡처에도 남습니다.

- **키 하나로 끝.**<br>
  <kbd>↩</kbd>는 PNG와 TIFF로 클립보드에 복사합니다. Retina 배율을 기록해서 붙여 넣으면 화면에서 본 크기로 나옵니다.<br>
  <kbd>⌘</kbd> <kbd>S</kbd>는 `~/Pictures/Snapmark`에 PNG로 저장합니다.

- **보이는 그대로 저장.**<br>
  오버레이와 저장 이미지를 같은 렌더러로 그립니다.<br>
  자르기, 뒤집힘, 모자이크, 창 합성은 테스트로 확인합니다.

- **맥 밖으로 나가는 게 없음.** <a id="개인정보"></a><br>
  네트워크 코드, 분석 도구, 계정이 없습니다.<br>
  필요한 권한은 화면 기록 하나입니다.

<br>

## 단축키

<div align="center">

| | 캡처 | | 그리기 | | 끝내기 |
|:--:|:--|:--:|:--|:--:|:--|
| <kbd>⌥</kbd> <kbd>A</kbd> | 시작 | <kbd>R</kbd> | 사각형 | <kbd>↩</kbd> | 복사 |
| 클릭 | 커서 아래 창 | <kbd>O</kbd> | 원 | <kbd>⌘</kbd> <kbd>C</kbd> | 복사 |
| 드래그 | 영역 | <kbd>A</kbd> | 화살표 | 더블클릭 | 복사 |
| 안쪽 드래그 | 영역 옮기기 | <kbd>L</kbd> | 선 | <kbd>⌘</kbd> <kbd>S</kbd> | PNG 저장 |
| <kbd>⇧</kbd> | 정사각 / 45° | <kbd>M</kbd> | 모자이크 | <kbd>⌘</kbd> <kbd>Z</kbd> | 실행 취소 |
| | | <kbd>T</kbd> | 텍스트 | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>Z</kbd> | 다시 실행 |
| | | <kbd>1</kbd>–<kbd>6</kbd> | 기본 색 | <kbd>Esc</kbd> | 취소 |
| | | <kbd>C</kbd> | 색상 패널 | | |
| | | <kbd>[</kbd> <kbd>]</kbd> | 크기 / 세기 | 오른쪽 클릭 | 취소 |

</div>

같은 도구 키를 다시 누르면 도구가 풀리고, 도구가 없을 때 영역 안을 드래그하면 영역이 옮겨집니다.

<br>

## 바이브 코딩

> [!NOTE]
> **Snapmark는 바이브 코딩으로 만들었습니다.** 코드 대부분은 AI 코딩 에이전트([Claude Code](https://claude.com/claude-code))가 썼습니다.<br>
> 사람은 방향을 정하고, 매일 써 보면서 불편한 점을 짚었습니다.<br>
> 좌표 계산과 이미지 합성은 자동 테스트로 확인하지만, 화면 조작은 손으로만 확인했습니다.<br>
> 문제가 있으면 [이슈](https://github.com/kimmin1kk/snapmark/issues)로 알려 주세요.

<br>

## 문제 해결

- **<kbd>⌥</kbd> <kbd>A</kbd>가 안 먹어요.** 다른 앱(예: iShot)이 단축키를 쥐고 있습니다. 그 앱을 끄거나 단축키를 바꾼 뒤, Snapmark 메뉴에서 **⌥A 다시 등록**을 누르세요.
- **설정에서 화면 기록을 켜 뒀는데 캡처가 안 돼요.** 다시 빌드하면서 서명이 바뀌어, macOS가 권한을 예전 빌드에 묶어 두고 있는 것입니다. `scripts/setup-signing.sh`를 한 번 실행해 모든 빌드를 같은 로컬 인증서로 서명하게 하고, 다시 빌드한 뒤 `tccutil reset ScreenCapture dev.snapmark.app`을 실행하고 Snapmark를 다시 열어 허용하세요.
- **로그인할 때 자동 실행.** Snapmark 메뉴에서 켭니다.

<br>

## 로드맵

- [x] 창·영역 캡처, 겹친 창 빼고 찍기
- [x] 사각형, 원, 화살표, 선, 모자이크, 텍스트
- [x] 모자이크 세기, 선 굵기, 글자 크기 조절
- [ ] 선택 영역 크기 조절 핸들
- [ ] 그린 주석 골라서 옮기기·지우기
- [ ] 설정 화면: 단축키, 저장 폴더
- [ ] 영어 UI (지금 메뉴와 툴팁은 한국어)
- [ ] 화면 녹화, 자르기, MP4·GIF 내보내기
- [ ] Cap 같은 꾸미기: 클릭한 곳 자동 확대, 배경, 부드러운 커서

화면 녹화는 위 순서로 넣을 계획입니다. 지금 영상은 [Cap](https://github.com/CapSoftware/Cap)으로 만듭니다.
Cap은 대부분 AGPLv3라서, Snapmark는 아이디어만 참고하고 코드는 가져오지 않습니다.

<br>

## 요구 사항

- macOS 14 Sonoma 이상. Windows와 Linux는 지원하지 않고, 지원할 계획도 없습니다.
- 빌드: Xcode 16 이상 (Swift 6 툴체인). 2026-12-03에 Xcode 27.2, Swift 6.4.2, macOS 27.2로 확인했습니다.

## 개발

```sh
swift test                     # Core 테스트: 좌표, 자르기, 각 도구, 창 합성
swift build                    # 디버그 빌드
swift scripts/make-icon.swift  # 앱 아이콘 다시 만들기
swift scripts/make-brand.swift # README 워드마크 다시 만들기
```

```
Sources/SnapmarkCore/   화면 없이 테스트하는 부분
  Geometry.swift          좌표, 창 찾기, Shift 보정
  Annotation.swift        도구, 색, 크기 단계, 주석 모델
  Renderer.swift          그리기, 모자이크, 창 합성, 내보내기
Sources/Snapmark/       메뉴 막대 앱
  AppDelegate.swift       메뉴, ⌥A, 권한
  HotKey.swift            전역 단축키
  Capture.swift           ScreenCaptureKit 화면·창 캡처
  Overlay.swift           화면별 오버레이와 캡처 세션
  OverlayView.swift       영역 고르기, 그리기, 도구막대, 텍스트 입력
  ColorMemory.swift       색상 패널 색 변환, 마지막 색·크기 기억
  Output.swift            클립보드, PNG
```

<br>

<div align="center">

작업 흐름은 iShot에서 · 영상 계획은 [Cap](https://github.com/CapSoftware/Cap)에서 영감을 받았습니다

[MIT](LICENSE) © 2026 kimmin1kk

</div>
