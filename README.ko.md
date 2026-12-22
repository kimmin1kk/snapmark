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
[![Sponsor](https://img.shields.io/badge/sponsor-%E2%9D%A4-ea4aaa?labelColor=black&logo=githubsponsors&logoColor=white&style=flat-square)](https://github.com/sponsors/kimmin1kk)

[English](README.md) | [한국어](README.ko.md)

**Snapmark**는 **macOS 전용** 메뉴 막대 스크린샷·화면 녹화 앱입니다.<br>
화면을 멈추고, 창이나 영역을 고르고, 그 자리에서 표시한 뒤 키 하나로 복사합니다.<br>
녹화하면 멀티트랙 편집기에서 자동 확대, 배경, 텍스트, 음악까지 넣어 마무리합니다. 계정도 네트워크도 없습니다.

만든 이유와 만든 방식은 [블로그 글](https://blog.kimmin1.com/posts/snapmark-mac-screenshot-recorder/)에 적었습니다.

<br>

<img src="assets/demo.gif" alt="Snapmark 데모: ⌥A로 영역을 찍고 화살표, API 키 모자이크, 텍스트를 넣고, 상자를 그려 바로 크기를 바꾸고, ⌘P로 화면에 고정하고, ⌥⇧R로 화면 일부를 녹화하며 클릭한 곳이 자동 확대되고, 편집기에서 그라데이션 배경, 미리보기에서 끌어 옮긴 자막, 모자이크를 넣고 재생하는 장면" width="880">

<sub>🎬 <b>Made with Snapmark.</b> Snapmark로 녹화하고, Snapmark 편집기로 편집·내보내기 했습니다. 콘티는 <a href="scripts/demo-storyboard.json">scripts/demo-storyboard.json</a>입니다.</sub>

</div>

## 설치

```sh
brew install --cask kimmin1kk/tap/snapmark
```

또는 [Releases](https://github.com/kimmin1kk/snapmark/releases)에서 `Snapmark-x.y.z.zip`을 받아 `Snapmark.app`을 응용 프로그램 폴더로 옮기면 됩니다. Xcode나 Swift는 필요 없고, Apple Silicon과 Intel 맥 모두에서 돌아갑니다.

**업데이트하기.** Homebrew로 설치했다면 `brew outdated --cask`로 새 버전이 있는지 보고 `brew upgrade --cask snapmark`로 올립니다. zip으로 받았다면 새 zip을 다시 받으세요. 새 버전 소식을 받으려면 이 레포에서 **Watch → Custom → Releases**를 켜면 됩니다. 메뉴 막대 메뉴에 지금 버전이 보이고, **업데이트 확인…**을 누르면 최신 버전 페이지가, **후원하기…**를 누르면 GitHub Sponsors 페이지가 열립니다.

> [!IMPORTANT]
> 아직 Apple 공증 전이라 처음 열 때 macOS가 막습니다. 경고 창에서 **완료**를 누른 뒤, 시스템 설정 → 개인정보 보호 및 보안에서 **그래도 열기**를 누르고 로그인 암호를 입력하세요. 이 버튼은 막힌 뒤 약 1시간만 보이니, 안 보이면 Snapmark를 다시 열어 보세요([Apple 안내](https://support.apple.com/ko-kr/guide/mac-help/mh40616/mac)). [후원](https://github.com/sponsors/kimmin1kk)은 이 경고를 없애는 Apple 비용(연 $99)에 먼저 씁니다.<br>
> 이어서 같은 곳의 **화면 및 시스템 오디오 기록**에서 Snapmark를 켜고 다시 실행합니다. 서명된 빌드가 나오기 전까지는 업데이트 후 이 권한을 다시 물을 수 있습니다.<br>
> Homebrew 7에서 tap을 신뢰하지 않는다며 거부하면 `brew trust kimmin1kk/tap`을 먼저 실행하세요.

<details>
<summary>소스에서 직접 빌드</summary>

```sh
git clone https://github.com/kimmin1kk/snapmark.git
cd snapmark
scripts/setup-signing.sh        # 한 번만: 다시 빌드해도 권한이 유지되도록 로컬 서명 인증서 만들기
scripts/bundle.sh --install     # Snapmark.app을 만들어 ~/Applications 에 넣고 실행
```

Xcode 26 이상이 필요합니다. `UNIVERSAL=1`을 주면 Apple Silicon과 Intel용으로 함께 빌드합니다.

</details>

<br>

## 할 수 있는 것

- **창이든 영역이든.**<br>
  <kbd>⌥</kbd> <kbd>A</kbd>를 누르면 모든 화면이 멈추고, 커서 아래 창이 밝게 강조됩니다.<br>
  클릭하면 그 창만 찍힙니다. 위에 겹쳐 있던 다른 창은 빠집니다.<br>
  드래그하면 영역, <kbd>⇧</kbd>를 누르면 정사각형입니다.

- **긴 화면도 한 장으로.**<br>
  영역을 고르고 <kbd>S</kbd>(또는 스크롤 버튼)를 누르면 오버레이가 비키고 테두리만 남습니다. 그 안을 아래로 스크롤하면 보이는 내용을 이어 붙여 긴 한 장으로 만들고, 위아래에 고정된 머리글·바닥글은 한 번만 넣습니다. **자동**은 대신 스크롤해 줍니다(손쉬운 사용 권한 필요). <kbd>↩</kbd> 복사, <kbd>⌘</kbd> <kbd>S</kbd> 저장.

- **그 자리에서 표시.**<br>
  선택 영역 옆에 도구막대가 붙습니다: 사각형, 원, 화살표, 선, 펜, 모자이크, 텍스트.<br>
  도구마다 키 하나, 기본 색은 <kbd>1</kbd>–<kbd>6</kbd>, <kbd>⇧</kbd>를 누르면 선은 45° 단위, 도형은 정사각·정원입니다.<br>
  다른 색이 필요하면 <kbd>C</kbd>로 툴바 바로 옆에 macOS 색상 패널을 엽니다. 색상환, 슬라이더, 저장해 둔 색, 멈춘 화면에서 색을 찍는 스포이드를 쓸 수 있습니다.<br>
  마지막에 쓴 색은 다음 캡처에도 그대로 남습니다.<br>
  자주 쓰는 색 6칸은 칸을 오른쪽 클릭하면 색상 패널로 바꿀 수 있습니다. 바꾼 색은 <kbd>1</kbd>–<kbd>6</kbd>과 다음 캡처에도 그대로 쓰이고, 메뉴에서 기본값으로 되돌릴 수 있습니다.

- **나중에 다시 고치는 텍스트.**<br>
  텍스트 도구로 적힌 글자를 클릭하거나, 도구 없이 더블클릭하면 다시 편집합니다. 입력하는 동안 색·크기·서체를 바꾸면 바로 반영됩니다.<br>
  서체는 툴바에 붙어서 뜨는 목록에서 고릅니다: 시스템 서체, Apple SD 산돌고딕 Neo, 나눔고딕, 나눔명조, 나눔손글씨 펜, Helvetica Neue, Avenir Next 등을 각 서체 모양으로 보여 줍니다. **모든 서체…**로 macOS 서체 패널을 열면 다른 서체도 쓸 수 있습니다.

- **세기를 고르는 모자이크.**<br>
  도구를 고르면 툴바에 슬라이더가 붙습니다: 모자이크 세기(3–48), 선 굵기(1–20), 글자 크기(10–72).<br>
  끌어서 바꾸거나 <kbd>[</kbd> <kbd>]</kbd>, 스크롤로 조금씩 바꿉니다. 값은 다음 캡처에도 남습니다.

- **키 하나로 끝.**<br>
  <kbd>↩</kbd>는 PNG와 TIFF로 클립보드에 복사합니다. Retina 배율을 기록해서 붙여 넣으면 화면에서 본 크기로 나옵니다.<br>
  <kbd>⌘</kbd> <kbd>S</kbd>는 `~/Pictures/Snapmark`에 PNG로 저장합니다. 메뉴의 **저장 위치**에서 다른 폴더로 바꿀 수 있습니다.<br>
  <kbd>⌘</kbd> <kbd>P</kbd>는 화면에 고정합니다. 찍은 자리에 다른 창보다 위에 떠 있어서 참고 자료를 띄워 둘 때 씁니다. 끌어서 옮기고, 스크롤·핀치로 크기를 바꾸고, 더블클릭이나 <kbd>Esc</kbd>로 닫습니다. 오른쪽 클릭으로 복사, 저장, 투명도를 고릅니다.

- **나중에 다시 꺼내기.**<br>
  메뉴의 **최근 캡처**에 복사만 한 것까지 최근 20장이 남습니다. 다시 복사하거나, 화면에 고정하거나, 저장하거나, 열 수 있습니다.<br>
  `~/Library/Application Support/Snapmark/History`에만 남고, **캡처 기록 남기기**를 끄면 남기지 않고 지금까지 기록도 지웁니다.

- **보이는 그대로 저장.**<br>
  오버레이와 저장 이미지를 같은 렌더러로 그립니다.<br>
  자르기, 뒤집힘, 모자이크, 창 합성은 테스트로 확인합니다.

- **녹화하고 다듬기.** <sub>macOS 26 이상</sub><br>
  <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd>로 스크린샷과 같은 방식으로 창·영역·화면 전체를 고르면, 시스템 소리와 마이크까지 함께 녹화합니다. 둘은 따로 저장돼서 편집기에서 볼륨을 따로 조절합니다. 메뉴에서 **녹화할 때 카메라도 찍기**를 켜면 내 얼굴도 함께 찍고, 편집기가 원이나 둥근 사각형 창으로 얹어 줍니다. 크기, 귀퉁이 자리, 보이기는 나중에 바꿀 수 있습니다.<br>
  3초 카운트다운 뒤 녹화 영역 둘레에 빨간 점선 테두리가 생기고, 타이머·**일시정지**·**멈추기**·**버리기** 막대가 뜹니다 (영상에는 찍히지 않습니다).<br>
  녹화하는 동안은 화면이 꺼지지 않습니다. 그래도 잠기면 녹화가 일시정지돼 잠금 화면이 영상에 들어가지 않고, 돌아와서 이어 가면 됩니다.<br>
  막대, 메뉴, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd>로 몇 번이든 쉬었다 이어 찍을 수 있고, 조각은 다시 인코딩하지 않고 한 파일로 이어지며 클릭 기록도 맞춰집니다.<br>
  막대, 메뉴 막대 타이머, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd> 중 무엇으로 멈춰도 편집기가 바로 열립니다.

- **클릭하면 자동 확대.**<br>
  클릭을 모두 기록해 두었다가, 클릭한 곳을 확대하고 화면이 커서를 부드럽게 따라갑니다.<br>
  <kbd>Z</kbd>로 확대를 직접 넣고, 배율과 길이를 바꾸거나 한 지점에 고정할 수도 있습니다.<br>
  클릭한 곳에는 파동이 퍼져서 무엇을 눌렀는지 보입니다. **클릭 표시**에서 색과 크기를 바꾸거나 끌 수 있습니다.<br>
  커서는 따로 기록했다가 다시 그려서, **커서**에서 크게 키우고, 흔들림을 부드럽게 하고, 숨길 수 있습니다. 클릭할 때마다 살짝 눌립니다. 모양은 늘 맥 기본 화살표라서, 시스템 커서(I빔, 손가락 등)를 그대로 넣고 싶으면 메뉴의 **커서 다시 그리기**를 끄세요.

- **목소리로 자막 만들기.**<br>
  **자동 자막**은 말한 내용을 이 맥에서 받아써서 자막으로 깔아 줍니다. 자르고 배속을 바꿔도 맞춰지고, 텍스트처럼 고치고 옮길 수 있습니다. 마이크를 따로 녹음했으면 마이크 소리를 씁니다.<br>
  자막 **모양**(상자, 테두리 두른 굵은 노랑, 작은 흰 글자, 위쪽 제목)을 고르면 자동 자막이 한꺼번에 바뀌고, 텍스트 하나의 모양을 내 스타일로 저장할 수도 있습니다.<br>

- **완성본처럼 보이는 배경.**<br>
  그라데이션 8가지나 원하는 단색에 여백, 둥근 모서리, 부드러운 그림자를 얹습니다.

- **미디어 라이브러리와 멀티트랙 타임라인.**<br>
  <kbd>⌘</kbd> <kbd>I</kbd>나 Finder에서 끌어 놓기로 영상·이미지·음악을 넣고, 영상·오디오 트랙에 끌어다 놓거나 두 번 눌러 맨 끝에 붙입니다.<br>
  다른 Snapmark 녹화 폴더도 같은 방법으로 넣어 여러 번 찍은 것을 이어 붙일 수 있습니다. 녹화마다 클릭 기록(자동 확대, 클릭 표시)과 마이크가 따라옵니다.<br>
  영상·확대·텍스트·오디오 트랙에 썸네일 필름스트립이 보이고, 타임라인을 확대·축소할 수 있으며 재생하면 재생 위치를 따라갑니다.<br>
  클립을 끌어 순서를 바꾸고(들어갈 자리에 파란 선), 양끝을 끌어 다듬고, <kbd>S</kbd>로 나누고 <kbd>⌫</kbd>로 지웁니다.<br>
  빈 곳 어디든 누르거나 끌면 재생 위치가 따라오고, 빨간 막대 머리를 직접 끌 수도 있습니다. 핀치, <kbd>⌘</kbd>/<kbd>⌥</kbd> + 스크롤, <kbd>⌘</kbd> <kbd>+</kbd>/<kbd>−</kbd>로 마우스 위치를 기준으로 프레임 단위까지 확대합니다.<br>
  블록은 재생 위치와 다른 모든 블록 경계에 붙고, 붙으면 노란 안내선과 트랙패드 진동으로 알려 줍니다 (**붙이기** 버튼으로 켜고 끔).<br>
  클립 끝을 원본보다 더 늘리면 그만큼 느려지고, <kbd>⌥</kbd>를 누른 채 끌면 자르지 않고 속도만 바뀝니다.<br>
  버튼에 마우스를 올리면 단축키가 바로 뜨고, 플레이어 아래 단축키 안내 줄은 ⌨ 버튼으로 켜고 끕니다.<br>
  확대도 텍스트·오디오처럼 트랙에서 끌어 옮기고 양끝으로 길이를 바꿉니다. 라이브러리 미디어는 한 번 누르고 <kbd>⌫</kbd>로 지웁니다 (쓰는 중이면 확인).<br>
  편집은 하는 즉시 저장돼서, 창을 닫거나 앱을 꺼도 날아가지 않습니다.

- **속도, 페이드, 소리.**<br>
  클립마다 0.25×–8× 속도(목소리 높이는 그대로), 페이드 인·아웃, 클립 사이 크로스페이드(화면과 소리), 클립 볼륨, 그리고 볼륨·페이드를 따로 주는 배경음악. 음악은 영상 끝까지 되풀이할 수 있고, 층마다 재생 위치에서 켜기·반·끄기를 넣어 한 곡의 악기들을 장면마다 들이고 뺄 수 있습니다. 내레이션 클립을 고르고 **맞추기**를 누르면 그 아래 클립들을 같은 비율로 빠르게 또는 느리게 해서 목소리가 끝난 직후에 장면이 끝납니다.

- **보이면 안 되는 곳 가리기.** <kbd>M</kbd>으로 모자이크(또는 흐림) 영역을 전용 트랙에 넣고, 미리보기 화면 위에서 바로 끌어 옮기고 크기를 바꿉니다. 영상 내용에 붙어 있어서 확대·커서 따라가기 중에도 가린 곳을 따라갑니다.

- **복사·붙여넣기·복제.** <kbd>⌘</kbd> <kbd>C</kbd> / <kbd>⌘</kbd> <kbd>X</kbd> / <kbd>⌘</kbd> <kbd>V</kbd>는 재생 위치에, <kbd>⌘</kbd> <kbd>D</kbd>는 바로 뒤에. 클립·텍스트·오디오·확대·모자이크 모두, 편집기 창 사이에서도 됩니다.

- **텍스트와 자막.** <kbd>T</kbd>를 누르고 미리보기에서 글자를 원하는 곳으로 끌어 놓습니다 (가운데에 붙음). 서체·크기·색을 고르고, 자막처럼 잘 읽히게 뒤에 상자를 깔 수도 있습니다.

- **원하는 화면 비율.** 원본, 16:9, 쇼츠·릴스용 9:16, 1:1, 4:3. 녹화는 배경 위에 맞춰 들어갑니다.

- **필요한 형식으로 내보내기.**<br>
  MP4(H.264 / HEVC) 원본·1080p·720p(짧은 변 기준), 또는 반복 재생 GIF. 볼륨과 음소거도 반영됩니다.<br>
  용도로 고를 수도 있습니다: **유튜브**(16:9, 1080p), **쇼츠·릴스·틱톡**(9:16, 1080p), **메신저·메일**(720p를 낮은 비트레이트로, 용량 약 3분의 1), **GIF**.<br>
  다 만들어지면 **공유…**로 카카오톡, 메시지, AirDrop, 메일에 바로 보내거나, **파일 복사**를 눌러 채팅 창에 붙여 넣을 수 있습니다.<br>
  **다른 편집 툴로 내보내기…**는 편집을 Final Cut Pro, Premiere Pro, DaVinci Resolve로 넘깁니다. 클립마다 파일 하나(자르기, 배속, 확대, 커서, 모자이크를 입힌 것), 오디오 클립, FCPXML과 Final Cut 7 XML 타임라인, 텍스트 SRT를 만듭니다.<br>
  **단계 가이드 내보내기…**는 녹화 중 클릭마다 그 순간 화면에 누른 곳을 빨간 고리와 번호로 표시하고, 설명 초안을 붙여 PDF와 Markdown(guide.md + 이미지)으로 만듭니다. 사용 설명서나 업무 매뉴얼에 씁니다. 편집을 따르므로 잘라 낸 구간의 클릭은 빠집니다. 설명은 누른 앱 이름으로 쓰고, 손쉬운 사용 권한이 있으면 "TextEdit에서 “저장” 버튼 클릭"처럼 누른 버튼 이름까지 넣습니다. 암호 칸과 입력한 글자는 읽지 않습니다.

- **AI 에이전트에게 영상 맡기기.**<br>
  Claude Code 같은 에이전트에게 콘티를 말하면, 에이전트가 콘티 파일을 쓰고 Snapmark가 마우스·키보드를 움직이며 녹화한 뒤 자막·확대를 입혀 내보냅니다. 위 데모가 이렇게 만들어졌습니다.<br>
  또는 에이전트가 편집 내용(`project.json`)을 직접 써서 영상·이미지·음악을 `Snapmark --export`로 렌더링할 수도 있습니다. [AI 에이전트로 영상 만들기](docs/ai-video.ko.md)를 보세요.<br>
  Claude Code에서는 스킬을 설치하고 원하는 영상을 말로 설명하면 됩니다: `/plugin install snapmark --marketplace kimmin1kk/snapmark` (Claude Code 2.1.275 이상. 그 전 버전은 `/plugin marketplace add kimmin1kk/snapmark` 뒤 `/plugin install snapmark@snapmark`). 장면을 함께 정하고, 녹화하고, 편집한 뒤 프레임을 검수하고 넘겨 줍니다. 웹 페이지는 백그라운드 브라우저에서 찍어서 그동안 Mac을 그대로 쓸 수 있습니다.

- **맥 밖으로 나가는 게 없음.** <a id="개인정보"></a><br>
  분석 도구, 계정이 없고 아무것도 올리지 않습니다. 자동 자막도 이 맥 안에서 받아쓰고, 언어를 처음 쓸 때만 macOS가 음성 인식 모델을 내려받습니다.<br>
  권한: 화면 기록, 목소리를 녹음하면 마이크, 얼굴을 찍으면 카메라, 자동 자막을 쓰면 음성 인식, 스크롤 캡처의 자동 스크롤이나 단계 가이드에 버튼 이름을 넣으려면 손쉬운 사용.

<br>

## 단축키

전역 단축키 <kbd>⌥</kbd> <kbd>A</kbd>, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd>, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd>는 메뉴 막대 메뉴의 **단축키 바꾸기…**에서 바꿀 수 있습니다. 다른 캡처 앱이 <kbd>⌥</kbd> <kbd>A</kbd>를 이미 쓰고 있을 때 쓰세요.

<div align="center">

| | 캡처 | | 그리기 | | 끝내기 |
|:--:|:--|:--:|:--|:--:|:--|
| <kbd>⌥</kbd> <kbd>A</kbd> | 시작 | <kbd>R</kbd> | 사각형 | <kbd>↩</kbd> | 복사 |
| 클릭 | 커서 아래 창 | <kbd>O</kbd> | 원 | <kbd>⌘</kbd> <kbd>C</kbd> | 복사 |
| 드래그 | 영역 | <kbd>A</kbd> | 화살표 | 더블클릭 | 복사 |
| 안쪽 드래그 | 영역 옮기기 | <kbd>L</kbd> | 선 | <kbd>⌘</kbd> <kbd>S</kbd> | PNG 저장 |
| <kbd>⇧</kbd> | 정사각 / 45° | <kbd>M</kbd> | 모자이크 | <kbd>⌘</kbd> <kbd>Z</kbd> | 실행 취소 |
| <kbd>S</kbd> | 스크롤 캡처 | | | | |
| 테두리 점 | 영역 크기 바꾸기 | <kbd>P</kbd> | 펜 (자유 곡선) | <kbd>⌘</kbd> <kbd>P</kbd> | 화면에 고정 |
| | | <kbd>V</kbd> | 고르기 (도구 풀기) | | |
| | | <kbd>⌫</kbd> | 고른 도형 지우기 | | |
| | | <kbd>T</kbd> | 텍스트 (적힌 글자 클릭 = 다시 고치기) | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>Z</kbd> | 다시 실행 |
| | | <kbd>1</kbd>–<kbd>6</kbd> | 자주 쓰는 색 (칸 오른쪽 클릭 = 바꾸기) | <kbd>Esc</kbd> | 취소 |
| | | <kbd>C</kbd> | 색상 패널 | | |
| | | <kbd>[</kbd> <kbd>]</kbd> | 크기 / 세기 | 오른쪽 클릭 | 취소 (색 칸 밖에서) |

</div>

같은 도구 키를 다시 누르거나 <kbd>V</kbd>를 누르면 도구가 풀립니다. 도구가 없을 때 그려 둔 도형을 클릭하면 골라집니다. 끌어서 옮기고, 툴바·숫자 키·<kbd>[</kbd> <kbd>]</kbd>·스크롤로 색과 크기를 바꾸고, <kbd>⌫</kbd>로 지웁니다. 도형이 없는 곳을 드래그하면 영역이 옮겨집니다. 실행 취소는 이 모든 동작에 됩니다.<br>
사각형, 원, 모자이크는 도구를 풀지 않아도 됩니다. 방금 그린 도형은 골라진 채로 손잡이 8개가 생겨 크기를 바꿀 수 있고, 같은 도구를 켠 채 그 안을 끌면 새로 그리지 않고 옮겨집니다.

<div align="center">

| 녹화 | | 편집기 | |
|:--:|:--|:--:|:--|
| <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd> | 녹화할 곳 고르기 / 멈추기 | <kbd>Space</kbd> | 재생 / 일시 정지 |
| <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd> | 녹화 일시정지 / 계속 | | |
| 클릭 | 커서 아래 창 | <kbd>S</kbd> | 재생 위치에서 나누기 |
| 드래그 | 영역 | <kbd>Z</kbd> | 재생 위치에 확대 넣기 |
| 빈 곳 클릭 | 화면 전체 | <kbd>Esc</kbd> | 취소 | <kbd>T</kbd> | 재생 위치에 텍스트 넣기 |
| | | <kbd>M</kbd> | 재생 위치에 모자이크 넣기 |
| | | <kbd>⌘</kbd> <kbd>C</kbd> / <kbd>⌘</kbd> <kbd>X</kbd> / <kbd>⌘</kbd> <kbd>V</kbd> | 복사 / 잘라내기 / 재생 위치에 붙여넣기 |
| | | <kbd>⌘</kbd> <kbd>D</kbd> | 바로 뒤에 복제 |
| | | <kbd>⌫</kbd> | 고른 항목(또는 라이브러리 미디어) 지우기 |
| | | <kbd>←</kbd> <kbd>→</kbd> | 한 프레임 (<kbd>⇧</kbd>는 1초) |
| | | <kbd>⌘</kbd> <kbd>I</kbd> | 미디어 가져오기 |
| | | <kbd>⌘</kbd> <kbd>+</kbd> / <kbd>⌘</kbd> <kbd>−</kbd> | 타임라인 확대·축소 (핀치, ⌘ + 스크롤도 됨) |
| | | <kbd>Esc</kbd> | 선택 풀기 |
| | | <kbd>⌘</kbd> <kbd>Z</kbd> / <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>Z</kbd> | 실행 취소 / 다시 실행 |
| | | <kbd>⌘</kbd> <kbd>E</kbd> | 내보내기 |

</div>

단축키는 키 위치로 읽어서 한글 입력 상태에서도 그대로 먹습니다.

<br>

## 바이브 코딩

> [!NOTE]
> **Snapmark는 바이브 코딩으로 만들었습니다.** 코드 대부분은 AI 코딩 에이전트([Claude Code](https://claude.com/claude-code))가 썼습니다.<br>
> 사람은 방향을 정하고, 매일 써 보면서 불편한 점을 짚었습니다.<br>
> 좌표 계산과 이미지 합성은 자동 테스트로 확인하지만, 화면 조작은 손으로만 확인했습니다.<br>
> 문제가 있으면 [이슈](https://github.com/kimmin1kk/snapmark/issues)로 알려 주세요.

<br>

## 문제 해결

- **<kbd>⌥</kbd> <kbd>A</kbd>, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd>, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd>가 안 먹어요.** 다른 앱(예: iShot)이 단축키를 쥐고 있습니다. 그 앱을 끄거나 단축키를 바꾼 뒤, Snapmark 메뉴에서 **단축키 다시 등록**을 누르세요.
- **녹화는 어디 있나요?** 녹화마다 `~/Movies/Snapmark` 안에 폴더가 생기고(메뉴의 **저장 위치**에서 바꿀 수 있고, 이미 있는 녹화는 옮기지 않습니다), 원본 `recording.mov`(화면과 시스템 소리), 마이크 `mic.m4a`(마이크를 켰을 때), 카메라 `camera.mov`(카메라를 켰을 때), 커서·클릭 기록 `cursor.json`, 편집 상태 `project.json`이 들어 있습니다. 내보낸 파일은 그 옆에 저장됩니다. 메뉴의 **최근 영상**이나 **영상 열어서 편집…**으로 다시 엽니다. 녹화 없이 편집하려면 **새 영상 편집…**을 눌러 가진 영상을 가져오면 됩니다.
- **설정에서 화면 기록을 켜 뒀는데 캡처가 안 돼요.** 다시 빌드하면서 서명이 바뀌어, macOS가 권한을 예전 빌드에 묶어 두고 있는 것입니다. `scripts/setup-signing.sh`를 한 번 실행해 모든 빌드를 같은 로컬 인증서로 서명하게 하고, 다시 빌드한 뒤 `tccutil reset ScreenCapture dev.snapmark.app`을 실행하고 Snapmark를 다시 열어 허용하세요.
- **로그인할 때 자동 실행.** Snapmark 메뉴에서 켭니다.

<br>

## 로드맵

릴리스마다 바뀐 점: [CHANGELOG.md](CHANGELOG.md).

- [x] 창·영역 캡처, 겹친 창 빼고 찍기
- [x] 사각형, 원, 화살표, 선, 펜, 모자이크, 텍스트
- [x] 모자이크 세기, 선 굵기, 글자 크기 조절
- [x] 선택 영역 크기 조절 핸들
- [x] 텍스트 다시 고치기, 서체 고르기
- [x] 자주 쓰는 색 바꾸기
- [x] 스크린샷·녹화 저장 위치 고르기
- [x] 그린 주석 골라서 옮기기·색과 크기 바꾸기·지우기, 영역 테두리 손잡이로 크기 바꾸기
- [x] 전역 단축키 바꾸기
- [x] 최근 캡처 기록
- [x] 캡처를 화면에 고정
- [x] 스크롤 캡처
- [x] 한국어·영어 화면 (시스템 언어를 따르거나 메뉴의 **언어 / Language**에서 고르기)
- [x] 화면 녹화 (시스템 소리, 마이크)
- [x] 편집기: 나누기, 지우기, 양끝 다듬기, 클립별 속도, 실행 취소
- [x] 클릭 자동 확대와 커서 따라가기, 직접 넣는 확대
- [x] 배경, 여백, 둥근 모서리, 그림자
- [x] MP4(H.264 / HEVC), GIF 내보내기
- [x] 미디어 라이브러리, 멀티트랙 타임라인(영상·확대·텍스트·오디오), 순서 바꾸기, 붙이기
- [x] 화면 비율 (16:9, 9:16, 1:1, 4:3)
- [x] 텍스트·자막, 페이드, 클립 볼륨, 배경음악
- [x] 녹화 영역 테두리, 카운트다운, 일시정지·멈추기·버리기 막대
- [x] 늘려서 속도 바꾸기, 마우스 오버 단축키, 단축키 안내 줄
- [x] 모자이크·흐림 영역, 복사·붙여넣기·복제
- [x] 프레임 단위 타임라인 확대, 빈 곳 클릭으로 이동, 붙이기 안내선, 미리보기에서 텍스트 끌기
- [x] 클립 사이 크로스페이드 전환
- [x] 클릭 표시 (파동)
- [x] 커서 다시 그리기: 크기, 부드럽게, 숨기기
- [x] 음성으로 자동 자막 (기기 안에서)
- [x] 마이크와 시스템 소리 볼륨 따로
- [x] 자막 스타일 프리셋, 글자 테두리
- [x] 내보내기 프리셋 (유튜브, 쇼츠, 메신저, GIF)
- [x] 웹캠 화면
- [x] 녹화 중 화면 꺼짐 막기, 잠기면 일시정지
- [x] 편집을 Final Cut, Premiere, DaVinci로 내보내기 (FCPXML)
- [x] 편집기에서 텍스트 상자 진하기, 모자이크 기본값을 픽셀로
- [x] 장면마다 켜고 끄는 음악 층
- [x] 내레이션 길이에 맞춰 클립 속도 맞추기
- [x] 단계 가이드 내보내기: 녹화 중 클릭마다 클릭한 곳을 표시한 스크린샷과 설명을 남겨 Markdown·PDF로 (Windows 단계 레코더가 없어지는 자리)
- [ ] Apple 공증 ([후원](https://github.com/sponsors/kimmin1kk)으로 Apple Developer Program 연 $99가 모이면): 첫 실행 경고와 업데이트 후 권한 재요청이 사라집니다

영상 기능은 [Cap](https://github.com/CapSoftware/Cap)에서 아이디어를 얻었습니다. Cap은 대부분 AGPLv3라서 코드는 가져오지 않습니다.

<br>

## 요구 사항

- 스크린샷: macOS 14 Sonoma 이상. 녹화와 영상 편집기: macOS 26 이상 (최신 AVFoundation 합성 API를 씁니다. 예전 API는 macOS 27 SDK에서 지원 중단됐습니다).
- 화면은 한국어와 영어를 지원합니다. 시스템 언어를 따르고, 메뉴 막대 메뉴의 **언어 / Language**에서 바꿀 수 있습니다.
- Windows와 Linux는 지원하지 않고, 지원할 계획도 없습니다.
- Apple Silicon과 Intel 맥 (배포 빌드는 둘 다 담겨 있습니다).
- 소스에서 빌드: Xcode 26 이상. 2026-12-04에 Xcode 27.2, Swift 6.4.2, macOS 27.2로 확인했고, 배포 빌드는 GitHub의 macOS 26 빌드 서버에서 만듭니다.

## 개발

배포는 자동입니다. `v0.4.1` 같은 태그를 올리면 [배포 워크플로](.github/workflows/release.yml)가 테스트하고, 두 아키텍처용 앱을 빌드해 zip을 올립니다. `TAP_TOKEN` 시크릿이 있으면 [kimmin1kk/homebrew-tap](https://github.com/kimmin1kk/homebrew-tap)의 cask 버전도 바꿉니다.

```sh
swift test                     # Core 테스트: 좌표, 자르기, 도구, 타임라인, 확대, 프레임 합성
swift build                    # 디버그 빌드
.build/debug/Snapmark --render-check <녹화 폴더>   # 편집기의 합성·내보내기(MP4 + GIF)를 화면 없이 확인
.build/debug/Snapmark --open <녹화 폴더>           # 실행하자마자 그 녹화를 편집기로 열기
Snapmark --storyboard scripts/demo-storyboard.json   # 콘티대로 녹화·조작·자막·내보내기 (README 데모 영상용)
Snapmark --export <편집 폴더> --preset youtube        # project.json을 화면 없이 렌더링 (docs/ai-video.ko.md 참고)
Snapmark --handoff <편집 폴더> [--out <폴더>]          # Final Cut, Premiere, DaVinci용 파일과 타임라인
Snapmark --step-guide <편집 폴더> [--out <폴더>]       # 클릭마다 표시한 화면과 설명의 PDF·Markdown
Snapmark --list-windows [--app <번들 ID>] [--json]      # 화면에 있는 창: 번호, 앱, PID, 위치와 크기, 제목
Snapmark --capture --window <번호> --out shot.png     # 마우스·키보드 없이 스틸 한 장 (--app, --pid, --title, --region x,y,w,h도 됨)
Snapmark --captions <편집 폴더> --lang ko-KR          # 말을 받아써 project.json에 자동 자막 넣기
swift scripts/make-icon.swift  # 앱 아이콘 다시 만들기
swift scripts/make-brand.swift # README 워드마크 다시 만들기
```

```
Sources/SnapmarkCore/   화면 없이 테스트하는 부분
  Geometry.swift          좌표, 창 찾기, Shift 보정
  Annotation.swift        도구, 색, 크기 단계, 주석 모델
  Renderer.swift          그리기, 모자이크, 창 합성, 내보내기
  CaptureRequest.swift    --capture, --list-windows 옵션 읽기
  Video/VideoProject.swift  편집 모델: 미디어, 클립, 오디오, 텍스트, 확대, 꾸미기, 화면 비율 (v0.3 프로젝트도 열림)
  Video/Timeline.swift      나누기, 지우기, 다듬기, 순서, 속도, 오디오·텍스트 배치, 시간 변환
  Video/Zoom.swift          클릭 자동 확대, 부드러운 전환, 커서 따라가기
  Video/FrameCompositor.swift  프레임 한 장: 클립·이미지, 전환, 확대, 페이드, 배경, 모서리, 그림자, 텍스트
Sources/Snapmark/       메뉴 막대 앱
  AppDelegate.swift       메뉴, ⌥A, ⌥⇧R, 권한, 녹화 상태
  HotKey.swift            전역 단축키
  KeyMap.swift            키 위치로 단축키 읽기 (한글 입력 상태에서도 동작)
  Capture.swift           ScreenCaptureKit 화면·창 캡처
  CaptureCommand.swift    스크립트·에이전트용 --capture, --list-windows
  Overlay.swift           화면별 오버레이와 캡처 세션
  OverlayView.swift       영역 고르기, 그리기, 도구막대, 텍스트 입력
  ColorMemory.swift       색상 패널 색 변환, 마지막 색·크기·자주 쓰는 색 기억
  Fonts.swift             텍스트 서체 목록, 마지막 서체 기억
  Language.swift          한국어·영어 화면 문구와 언어 설정
  SaveLocation.swift      스크린샷·녹화 저장 폴더 (기본 또는 직접 고른 곳)
  Output.swift            클립보드, PNG
  Video/ScreenRecorder.swift   ScreenCaptureKit 녹화, 일시정지는 조각 파일로 끊었다가 멈출 때 이어 붙임
  Video/CursorTracker.swift    녹화 중 커서·클릭 기록
  Video/CompositionBuilder.swift  미디어 → AVComposition, 직접 만든 합성기(아무 캔버스 크기), 오디오 믹스
  Video/Exporter.swift         MP4, GIF
  Video/EditorModel.swift      편집기 상태, 실행 취소, 자동 저장, 미리보기
  Video/EditorView.swift       편집기 배치, 플레이어, 재생 막대 (SwiftUI)
  Video/EditorControls.swift   마우스 오버 버튼과 단축키 말풍선, 키캡, 단축키 안내 줄
  Video/LibraryView.swift      미디어 라이브러리, 가져오기, 타임라인으로 끌기
  Video/TimelineView.swift     멀티트랙 타임라인, 다듬기, 순서 바꾸기, 붙이기
  Video/InspectorView.swift    클립·텍스트·오디오·확대·프로젝트 설정, 내보내기
  Video/EditorWindow.swift     편집기 창과 단축키
  Video/BlurRegionEditor.swift  미리보기 위에서 모자이크 영역 옮기기·크기 바꾸기
  Video/TextOverlayEditor.swift 미리보기 위에서 텍스트 끌어 옮기기, 가운데 붙이기
  Video/StoryboardRunner.swift  JSON 콘티(마우스·키·자막)대로 녹화하고 내보내기
  Video/ProjectExport.swift     --export: project.json 폴더를 화면 없이 렌더링
  Video/StepGuideExport.swift   단계 가이드: 클릭마다 표시한 화면, guide.md, guide.pdf
  Video/RecordingIndicator.swift  녹화 영역 테두리, 카운트다운, 일시정지·멈추기·버리기 막대
```

<br>

<div align="center">

작업 흐름은 iShot에서 · 영상 기능은 [Cap](https://github.com/CapSoftware/Cap)에서 영감을 받았습니다

[MIT](LICENSE) © 2026 kimmin1kk

</div>
