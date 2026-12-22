# AI 에이전트로 영상 만들기

[English](ai-video.md) | [한국어](ai-video.ko.md)

Snapmark는 파일만으로 움직일 수 있어서, AI 코딩 에이전트(Claude Code, Codex 등)에게 말로 콘티를 설명하면 영상을 만들어 줍니다. README 맨 위 데모 영상도 이렇게 만들었습니다: [scripts/demo-storyboard.json](../scripts/demo-storyboard.json)

영상이 무엇으로 이루어졌는지에 따라 세 가지 방식이 있습니다.

| 영상이… | 방식 | 에이전트가 쓰는 것 | 명령 |
|---|---|---|---|
| 화면 시연 (앱 조작, 튜토리얼, 기능 소개) | **A. 콘티 녹화** | 콘티 JSON (마우스·키·자막) | `Snapmark --storyboard 콘티.json` |
| 웹사이트·웹앱 시연 (Mac을 계속 쓰면서) | [**웹 페이지를 백그라운드로 찍기**](#웹-페이지를-백그라운드로-찍기) | 페이지 선택자로 쓴 콘티 JSON | `web-record.mjs`, 그다음 `Snapmark --export 폴더` |
| 이미 있는 파일(영상·이미지·음악)을 엮은 것 | **B. 편집 내용을 데이터로** | `project.json` (편집 내용 그 자체) | `Snapmark --export 폴더` |

Snapmark는 녹화하고 편집할 뿐 영상을 생성하지는 않습니다. 아직 없는 장면(실사, 애니메이션)은 생성 도구로 클립을 먼저 만들고, B 방식으로 엮으세요. 인트로, 제목 카드, 모션그래픽은 HTML로 써서 [HyperFrames](https://github.com/heygen-com/hyperframes)로 렌더링(`npx hyperframes render --output intro.mp4`)한 뒤 영상 클립으로 넣으면 됩니다. Snapmark는 투명한 겹침 영상을 녹화 위에 얹지 않으므로, 편집 크기(16:9면 1920×1080)에 맞춘 꽉 찬 화면으로 렌더링하세요.

## 시작하기 전에

- macOS 26 이상, Snapmark 설치 (`brew install --cask kimmin1kk/tap/snapmark`). 실행 파일은 `/Applications/Snapmark.app/Contents/MacOS/Snapmark`입니다 (`scripts/bundle.sh --install`로 빌드했다면 `~/Applications/...`).
- A 방식은 **켜져 있는 Snapmark를 먼저 끄세요** (`pkill -x Snapmark`). 콘티 실행은 Snapmark를 따로 하나 띄우는데, 둘이 켜져 있으면 ⌥A·⌥⇧R 단축키가 겹칩니다. 끝나면 다시 켜세요.
- A 방식 권한: **화면 및 시스템 오디오 기록**, 그리고 Snapmark가 마우스와 키보드를 대신 움직이므로 **손쉬운 사용**. 처음 실행하면 손쉬운 사용 권한 창이 뜨고 멈춥니다. Snapmark를 켜고 다시 실행하세요. B 방식은 권한이 필요 없습니다.
- 실행하는 동안: **방해 금지**를 켜고(알림 배너가 녹화 영역에 찍힙니다), 녹화 영역 근처의 개인적인 창은 닫고, 마우스와 키보드에서 손을 떼세요.

## 스틸 캡처

창이나 영역을 PNG로 찍을 때는 콘티가 필요 없습니다. 아래 명령은 마우스, 키보드, 켜져 있는 Snapmark를 건드리지 않아서 사용자가 하던 일을 계속할 수 있습니다.

```sh
Snapmark --list-windows                          # 번호, PID, 앱, 번들 ID, x,y,w,h, 제목 (맨 앞 창부터)
Snapmark --list-windows --app com.apple.TextEdit --json
Snapmark --capture --window 1234 --out shot.png  # 그 창만. 다른 창에 가려져 있어도 됨
Snapmark --capture --app com.apple.TextEdit --title "메모" --out shot.png   # 조건에 맞는 맨 앞 창
Snapmark --capture --region 100,80,1280,720 --out shot.png   # 주 화면 왼쪽 위부터의 포인트
```

- `--app`(번들 ID), `--pid`, `--title`(제목 일부)은 함께 쓸 수 있습니다. 최소화한 창과 다른 Space의 창은 목록에 없습니다.
- `--region`은 디스플레이 하나 안에 들어가야 하고, 다른 앱까지 그 자리에 보이는 대로 찍습니다. 개인적인 화면이 있을 수 있으면 창으로 찍으세요.
- `--out` 파일이 이미 있으면 덮어씁니다. 이미지는 Retina 원본 픽셀입니다.
- 화면 기록 권한만 있으면 되고 손쉬운 사용은 필요 없습니다. 셸에서 실행하면 macOS는 Snapmark가 아니라 명령을 실행한 앱(터미널, 편집기)의 권한을 봅니다.
- 종료 코드: `0` 저장함, `2` 옵션 잘못, `3` 권한 없음, `4` 그런 창이나 영역 없음, `5` 캡처나 저장 실패. 오류는 표준 오류로 나옵니다.

## A. 콘티 녹화

콘티의 단계를 사람처럼 부드러운 마우스·키보드 동작으로 실행하면서 화면 일부를 녹화합니다. 그 뒤 단계마다 자막, 필요하면 확대와 배속, 꾸민 배경, 마무리 문구를 넣어 MP4와 GIF로 내보냅니다.

### 콘티 파일

```json
{
  "coords": "screen",
  "region": [100, 80, 1280, 720],
  "aspect": "landscape16x9",
  "look": "styled",
  "language": "ko",
  "outro": "Made with Snapmark",
  "output": "~/Desktop/my-demo",
  "allowKeysTo": ["com.apple.TextEdit"],
  "steps": [
    { "caption": "앱을 열고", "actions": [
      { "open": "com.apple.TextEdit" }, { "wait": 1.0 } ] },
    { "caption": "제목을 입력", "zoom": 1.6, "actions": [
      { "click": [400, 300] }, { "paste": "릴리스 노트" }, { "keys": "return" } ] },
    { "caption": "기다리는 구간은 빠르게", "speed": 3, "actions": [
      { "wait": 4.0 } ] }
  ]
}
```

| 항목 | 뜻 |
|---|---|
| `coords` | `"screen"`: 좌표는 주 화면 왼쪽 위(메뉴 막대 포함)부터의 포인트. `"stage"`: 내장 데모 무대 창 내용의 왼쪽 위부터 |
| `region` | 녹화할 `[x, y, 너비, 높이]` (`coords` 기준). 없으면 무대 창, 무대도 없으면 주 화면 전체 |
| `stage` | `true`면 Snapmark 내장 데모 창(지어낸 배포 현황 화면)을 띄우고 그 창만 녹화합니다. 시험해 볼 때 좋습니다 |
| `aspect` | `original`, `landscape16x9`, `portrait9x16`, `square`, `classic4x3` |
| `look` | `"styled"`(그라데이션 배경·여백·둥근 모서리·그림자) 또는 `"plain"` |
| `language` | `"ko"` 또는 `"en"`: 실행하는 동안의 Snapmark 화면 언어 (끝나면 되돌림) |
| `captionFont` | 자막 서체 PostScript 이름. 없으면 시스템 서체 |
| `outro` | 마지막 2초 동안 크게 보이는 문구 |
| `output` | `demo.mp4`(1080p)와 `demo.gif`(720p)를 둘 폴더. 없으면 `~/Movies/Snapmark`의 녹화 폴더 |
| `allowKeysTo` | 키 입력을 보내도 되는 앱의 번들 ID. 그 밖의 앱에는 절대 키를 보내지 않습니다 (Snapmark 자기 창과 전역 단축키는 항상 됩니다) |
| `record` | `false`면 녹화하지 않고 동작만 합니다. 로그인이나 화면 준비처럼 영상에 남기면 안 되는 단계에 씁니다. 붙여 넣은 글은 클립보드 기록 앱이 남기지 않게 표시하고, 끝나면 클립보드를 되돌립니다 |
| `export` | `false`면 녹화 폴더(단계마다 시간 표시용 자막이 든 `project.json`)만 남기고 `demo.mp4`·`demo.gif`는 만들지 않습니다. 여러 테이크를 나중에 엮을 때 씁니다 |
| `dryRun`, `dryRunSeconds` | 녹화·조작 없이 무대만 띄웁니다. 화면을 찍어 좌표를 정할 때 씁니다 |
| `steps[].caption` | 그 단계 동안 나오는 자막 |
| `steps[].zoom` | 그 단계 동안 커서를 따라가는 확대 배율 (예: `1.6`) |
| `steps[].speed` | 그 단계를 빠르게 (예: 기다림·카운트다운은 `2.5`). 자막 시간도 맞춰집니다 |

| 동작 | 뜻 |
|---|---|
| `{"move": [x, y], "seconds": 0.6}` | 커서를 부드럽게 옮기기 |
| `{"click": [x, y]}` | 옮긴 뒤 클릭 |
| `{"drag": [[x1, y1], [x2, y2]], "seconds": 0.8}` | 누르고, 옮기고, 놓기 |
| `{"scroll": 400, "seconds": 1.5}` | 커서 아래 창을 마우스 휠로 그만큼(포인트, 양수는 아래) 스크롤합니다. 키 입력과 달리 앞에 있는 앱과 상관없이 먹어서 웹 페이지에 씁니다 |
| `{"keys": "opt+shift+r"}` | 보조키(`cmd`, `opt`, `shift`, `ctrl`) + 글자, 숫자, `[`, `]`, `return`, `esc`, `space`, `tab`, `delete`, `left`, `right`, `up`, `down` |
| `{"paste": "글자"}` | 클립보드로 입력 칸 내용을 바꿉니다 (⌘A, ⌘V). 한글처럼 입력기를 거치는 글자는 꼭 이걸 쓰세요 |
| `{"type": "text"}` | 한 글자씩 입력 (영문·숫자) |
| `{"resign": true}` | 입력 칸에서 포커스를 빼서, 뒤이은 단축키가 입력 칸에 들어가지 않게 |
| `{"open": "com.apple.TextEdit"}` | 번들 ID나 `.app` 경로로 앱을 열거나 앞으로 가져옵니다. 손쉬운 사용 권한으로 맨 앞으로 올리므로 녹화 중에도 뒤이은 키 입력이 그 앱으로 갑니다 |
| `{"wait": 1.0}` | 기다리기 |

콘티 안에서 Snapmark 자신의 단축키도 씁니다: `opt+a`로 캡처, `opt+shift+r`로 녹화 시작·멈춤(편집기가 녹화 영역 안에 열립니다), 편집기 창이 앞에 있으면 한 글자 단축키(`t`, `m`, `z`, `space` 등)도 됩니다. 사용자가 전역 단축키를 바꿨어도 콘티에는 기본값(`opt+a`, `opt+shift+r`, `opt+shift+p`)을 그대로 쓰세요. 실행기가 지금 설정된 조합으로 바꿔 누릅니다.

### 에이전트가 따를 순서

1. **누르기 전에 보기.** 화면을 찍고(`screencapture -x shot.png`, Retina는 2배 픽셀이라 2로 나누면 포인트), 무대를 쓸 땐 `"dryRun": true`로 띄워 찍습니다. 좌표는 그림에서 읽고, 추측하지 않습니다.
2. **실행:** `Snapmark --storyboard 콘티.json`, `exported …/demo.mp4`가 나올 때까지 기다립니다.
3. **장면 확인:** 실행 결과를 믿지 말고 프레임을 뽑아 봅니다.
   ```sh
   ffmpeg -ss 5 -i demo.mp4 -frames:v 1 frame-05.png    # 한 장면
   ffmpeg -i demo.mp4 -vf "fps=1/3,scale=480:-1,tile=4x3" sheet.png   # 여러 장면을 한 장에
   ```
   자막이 화면 내용과 맞는지, 클릭과 입력이 제자리에 들어갔는지, **개인적인 화면(다른 창, 알림, 터미널)이 찍히지 않았는지** 봅니다.
4. **콘티를 고쳐 다시 실행.** 실패한 실행이 `~/Movies/Snapmark`에 남긴 녹화 폴더는 지웁니다.

### 실행기에 들어 있는 안전장치

- `region`만 녹화하고, Snapmark의 무대·편집기 창은 다른 앱 창 위에 띄워서 그 뒤 화면이 찍히지 않습니다.
- `allowKeysTo`에 없는 앱에는 일반 키를 보내지 않고 건너뛴 뒤 로그로 알립니다.
- 마이크를 끄고, 끝나면 클립보드·앱 언어·텍스트 서체를 되돌립니다.

## 웹 페이지를 백그라운드로 찍기

웹사이트나 웹앱은 사용자의 마우스, 키보드, 화면을 쓰지 않고 녹화할 수 있습니다. 플러그인의 `scripts/web-record.mjs`([소스](https://github.com/kimmin1kk/snapmark/blob/main/plugin/skills/video/scripts/web-record.mjs))가 보이지 않는 Chrome에서 단계를 실행하고 `recording.mov`, `cursor.json`, `project.json`이 든 편집 폴더를 만듭니다. 그다음은 다른 녹화와 똑같이 Snapmark가 커서, 클릭 효과, 확대, 자막을 그려 내보냅니다. Mac 앱은 아직 A 방식으로 찍어야 합니다.

Google Chrome, Node.js, FFmpeg가 필요하고, 실행하는 폴더에 `playwright-core`가 있어야 합니다. Snapmark를 끌 필요가 없고 macOS 권한도 필요 없습니다.

```sh
npm i playwright-core
node web-record.mjs board.json --shot shot.png   # 페이지를 열고 setup까지 한 뒤 화면만 찍기
node web-record.mjs board.json --out take1       # 새 폴더에 녹화
Snapmark --export take1 --preset youtube
```

```json
{
  "url": "https://example.com/app",
  "viewport": [1280, 720],
  "setup": [{ "waitFor": "#dashboard" }],
  "steps": [
    { "caption": "보고서 열기", "zoom": 1.5, "actions": [{ "click": "text=보고서" }, { "waitFor": "h1" }, { "wait": 1 }] },
    { "caption": "검색하기", "actions": [{ "click": "#search" }, { "type": "청구서" }, { "press": "Enter" }, { "wait": 1.5 }] }
  ]
}
```

| 항목 | 뜻 |
|---|---|
| `url` | 열 페이지. `setup` 동작은 녹화를 시작하기 전에 실행합니다 |
| `viewport` | 페이지 크기(포인트). 기본 `[1280, 720]`이고 2배 픽셀로 녹화합니다. `portrait9x16`이면 `[450, 800]`처럼 세로로 길게 |
| `aspect`, `look`, `outro` | 콘티와 같음 |
| `css` | 첫 페이지에 더할 CSS (쿠키 배너 숨기기 등). 다른 페이지로 넘어가면 사라집니다 |
| `locale`, `colorScheme` | 브라우저 언어(`"ko-KR"`)와 `"light"` 또는 `"dark"` |
| `storageState` | 저장해 둔 로그인 파일 (콘티 파일 기준 경로). 아래 참고 |
| `steps[].caption`, `zoom`, `speed` | 콘티와 같음. `zoomOn`(선택자나 `[x, y]`, 단계가 끝날 때의 위치)을 주면 커서를 따라가지 않고 그곳을 확대합니다 |

대상은 [Playwright 선택자](https://playwright.dev/docs/other-locators)(`"#save"`, `"text=저장"`)나, 보이는 영역 왼쪽 위부터의 포인트 `[x, y]`입니다.

| 동작 | 뜻 |
|---|---|
| `{"move": 대상}`, `{"click": 대상}` | 부드럽게 옮기기, 옮긴 뒤 클릭. `"seconds"`는 옮기는 시간, `"button": "right"`는 우클릭 |
| `{"drag": [[x, y], [x, y]], "seconds": 0.8}` | 누르고, 점들을 지나, 놓기 |
| `{"type": "글자"}`, `{"press": "Enter"}` | 포커스된 칸에 입력(한글도 됨), 키 누르기(`"ControlOrMeta+A"`) |
| `{"scroll": 400, "seconds": 1}` | 커서 아래를 스크롤 (양수는 아래) |
| `{"waitFor": "선택자"}`, `{"wait": 1}`, `{"goto": "주소"}` | 요소가 나올 때까지 기다리기, 쉬기, 다른 페이지 열기 |
| `{"highlight": 대상}` | 요소나 `[x, y, 너비, 높이]` 둘레에 주황 테두리 (영상에만 그림). `null`이면 숨김 |
| `{"run": async ({ page, click, wait }) => { … }}` | 그 밖의 모든 것. `.mjs` 콘티(`export default { … }`)에서만 됩니다. Playwright `page`와 위 동작들을 함수로 받습니다 |

- 단계가 실패하면 멈추고, 어느 동작인지와 그 순간의 화면 파일을 알려 줍니다.
- 소리는 녹음하지 않고, 첫 탭만 찍습니다. 음악과 내레이션은 편집에서 넣으세요.
- 로그인: 브라우저는 빈 상태로 시작합니다. 사용자가 `npx playwright-core open --channel chrome --save-storage=auth.json <주소>`를 실행해 직접 로그인하고 창을 닫은 뒤, `"storageState": "auth.json"`을 넣습니다. 이 파일은 살아 있는 로그인이니 git에 넣지 말고 다 쓰면 지우세요.
- 진짜 페이지입니다. 누르면 실제로 제출, 게시, 결제됩니다. 시험 계정이나 연습 모드를 쓰고, 화면에 다른 사람 이름이 나오는지 보세요.

## B. 편집 내용을 데이터로

편집기는 모든 편집 내용을 `project.json`에 저장합니다. 에이전트가 이 파일을 직접 쓰고 렌더링하면, 화면을 클릭할 필요가 전혀 없습니다. 결과는 편집기로 열어(메뉴의 **영상 열어서 편집…**이나 **최근 영상**) 손으로 다듬을 수 있습니다.

예시 `project.json`은 [영어 문서](ai-video.md#b-timeline-as-data)에 있습니다 (형식은 같습니다).

```sh
Snapmark --export ~/Desktop/episode1 --format mp4 --resolution 1080p   # mp4 | hevc | gif, original | 1080p | 720p
Snapmark --export ~/Desktop/episode1 --preset shorts                   # youtube | shorts | messenger | gif
```

`--preset`은 형식과 해상도를 한 번에 정합니다. `youtube`, `shorts`는 이번 내보내기의 화면 비율(16:9, 9:16)도 맞추고 `project.json`은 바꾸지 않습니다. `messenger`는 720p H.264를 낮은 비트레이트로 씁니다. 함께 준 `--format`, `--resolution`이 프리셋보다 우선합니다.

손으로 쓴 프로젝트가 깨지지 않게 하는 규칙:

- 모든 `id`는 UUID 문자열이고, `assetID`는 `assets`에 있는 항목을 가리켜야 합니다. `path`는 절대 경로나 프로젝트 폴더 기준 상대 경로입니다.
- `duration`, `width`, `height`, `hasAudio`는 `0`/`false`로 두면 Snapmark가 파일에서 읽습니다.
- 시간 단위는 초입니다. `clips`는 영상 트랙에서 차례로 재생되고, `start`/`end`는 미디어 안의 시간입니다(이미지는 `end`가 보여 줄 길이). `speed`는 0.25–8.
- `clips[].transition`(초, 최대 2)은 앞 클립에서 이 클립으로 크로스페이드합니다. 두 클립이 겹치는 만큼 영상이 짧아지므로, 뒤쪽 `at` 시간도 그만큼 앞당겨 계산하세요.
- `audioClips[].at`, `texts[].at`, `blurs[].at`은 결과 영상 안의 시간입니다.
- 음악 층: `audioClips[].loopLength`를 주면 `[start, end)`를 그 길이가 될 때까지 되풀이합니다. `audioClips[].levels`는 `{ "t": 12, "volume": 0, "ramp": 1 }` 목록입니다. 클립 시작부터 `t`초에 `ramp`초(기본 1) 동안 `volume`(0–1, 클립 `volume`에 곱함)으로 옮기고 다음 변화까지 둡니다. 첫 변화 전에는 원래 크기로 납니다. 한 곡의 루프 여러 개를 `at: 0`, 같은 `loopLength`로 깔고 장면 시각마다 켜고 끄면 됩니다.
- 내레이션에 맞춘 편집: 장면마다 내레이션을 장면 시작에 오디오 클립으로 놓고, 편집기에서 폴더를 열어 내레이션을 고른 뒤 **맞추기**를 누릅니다(직접 계산하려면 `speed` = 장면 클립 원본 길이 ÷ 내레이션 길이). 맞추기는 내레이션이 시작할 때 보이는 클립부터, 다음 되풀이 없는 오디오 클립이 시작하는 클립 바로 앞까지(없으면 영상 끝까지)의 속도를 0.25×–8× 안에서 한 비율로 바꾸고, 뒤의 텍스트·가리기·오디오를 그만큼 밉니다.
- 위치와 크기는 비율입니다. `texts[].position`은 캔버스 위 글자 가운데(`[0.5, 0.85]`는 아래 가운데), `size`는 캔버스 높이 대비, `blurs[].rect`는 영상 내용 기준 `[[x, y], [너비, 높이]]`, `zooms[]`는 미디어 자체 시간에 `scale`과 `center`.
- Snapmark 녹화 여러 개(예: 장면마다 콘티 한 번씩 실행한 결과)를 이어 붙이려면, 각 `recording.mov`를 `"isRecording": true`, 절대 경로 `path`인 `video` 미디어로 넣으세요. 그 옆의 `cursor.json`으로 자동 확대와 클릭 표시가 되고, `micPath`에 그 폴더의 `mic.m4a`를 적을 수 있습니다.
- 녹화 미디어에는 `"micPath": "mic.m4a"`(따로 녹음한 마이크)가 있을 수 있습니다. 클립을 자르고 빠르게 해도 따라가고, 크기는 `clips[].micVolume`(0–2)으로, 영상 파일에 든 시스템 소리는 `clips[].volume`으로 조절합니다.
- 녹화 미디어에는 `"cameraPath": "camera.mov"`와 `"cameraOffset"`(카메라 파일이 화면보다 늦게 시작한 초)도 있을 수 있습니다. 맨 위 `camera`가 그 녹화의 모든 클립에 카메라 창을 놓습니다: `{ "visible": true, "position": [0.86, 0.8], "size": 0.26, "shape": "circle", "mirrored": true }` (`position`은 캔버스 안 창 가운데 비율, `size`는 캔버스 짧은 변 대비 높이 0.1–0.5, `shape`는 `"circle"`이나 `"rounded"`). 콘티 녹화는 카메라를 찍지 않습니다.
- **커서 다시 그리기**를 켜고 찍은 녹화는 미디어에 `"cursorOverlay": true`가 있습니다. 영상에는 커서가 없고, `cursor`(`{ "visible": true, "size": 1.5, "smoothing": 0.5 }`, 크기 0.5–4, 부드럽게 0–1)대로 `cursor.json`의 위치에 화살표를 그립니다.
- `texts[].boxed`는 글자 뒤에 반투명 상자를 깔고, `texts[].outline`은 상자 대신 글자 둘레에 검은 테두리를 둘러 상자 없이도 읽히게 합니다. `texts[].boxOpacity`(0–1, 기본 0.55)로 상자를 더 진하게 합니다. 화면을 선형 빛으로 섞기 때문에 흰 화면 위에서 어두운 상자를 내려면 0.95 이상이 필요합니다.
- `blurs[]`는 `at`과 `rect`만 있으면 됩니다. `style`은 `"pixelate"`(모자이크, 기본)나 `"blur"`(흐림), `strength`는 0–1(기본 0.5), `duration`은 기본 3초입니다.
- `captionStyle`은 자동 자막 모양입니다: `{ "id": "classic", "name": "", "size": 0.045, "color": {…}, "boxed": true, "outline": false, "y": 0.88 }`, 서체는 `fontName`으로 넣을 수 있습니다. `--captions`가 새 자막을 만들 때 이 모양을 씁니다. 편집기의 기본 모양은 기본(상자), 굵은 노랑(테두리), 작은 흰 글자(테두리), 위쪽 제목입니다.
- `clickEffect`는 `{ "enabled": true, "color": { "r": 1, "g": 0.47, "b": 0.36, "a": 1 }, "size": 0.035 }`: 녹화 클릭 기록이 있는 곳에 파동을 그립니다 (`size`는 영상 짧은 변 대비). 새 녹화는 켜져 있고, 손으로 쓴 프로젝트는 기본이 꺼짐입니다.
- `look.background`는 `{ "none": {} }`, `{ "gradient": { "_0": 0…7 } }`, `{ "solid": { "_0": { "r": 1, "g": 1, "b": 1, "a": 1 } } }` 중 하나.

말로 자막 만들기: `Snapmark --captions <폴더> --lang ko-KR`은 프로젝트의 말(마이크 트랙이 있으면 그것)을 이 맥에서 받아써, 지금의 자르기·배속에 맞춘 자막을 `"isAutoCaption": true` 텍스트로 `project.json`에 넣습니다. 편집을 마친 뒤에 돌리고, 자르기를 바꿨으면 다시 돌리세요. 예전 자동 자막만 바꾸고 직접 쓴 텍스트는 그대로 둡니다. 처음엔 음성 인식 권한을 묻고 언어 모델을 내려받을 수 있습니다. 권한 창에 Snapmark 이름이 뜨도록 앱 번들로 실행하세요 (`open -W -n /Applications/Snapmark.app --stdout out.txt --args --captions …`).

결과는 위와 같은 프레임 명령으로 확인합니다.
