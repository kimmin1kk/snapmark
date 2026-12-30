# Changelog

Each release on GitHub uses its section below as release notes. A tag without a section here fails to release.
GitHub 릴리스 노트는 아래 각 버전 항목에서 가져옵니다. 여기에 항목이 없는 태그는 배포되지 않습니다.

## v0.24.0

**Stills from the command line, and web recordings that leave your screen free.**

- `Snapmark --capture` takes one still from the command line: a window (`--window <id>`, or `--app`, `--pid`, `--title`) or a `--region`, saved to `--out <file.png>`. `Snapmark --list-windows` prints the window ids. Neither uses the mouse or keyboard or needs Accessibility, and both work while Snapmark is running.
- The Claude Code plugin can record web pages in the background: a headless Chrome plays the steps, so your mouse, keyboard and screen stay free, and Snapmark adds the cursor, zooms and captions. Mac apps are still recorded on screen.

**한국어**

**명령줄로 찍는 스틸, 화면을 차지하지 않는 웹 녹화.**

- `Snapmark --capture`로 명령줄에서 스틸을 한 장 찍습니다. 창(`--window <번호>`, 또는 `--app`, `--pid`, `--title`)이나 영역(`--region`)을 골라 `--out <파일.png>`에 저장합니다. 창 번호는 `Snapmark --list-windows`로 봅니다. 마우스·키보드를 쓰지 않고, 손쉬운 사용 권한도 필요 없으며, Snapmark가 켜져 있어도 됩니다.
- Claude Code 플러그인이 웹 페이지를 백그라운드로 찍습니다. 보이지 않는 Chrome이 단계를 실행해서 마우스, 키보드, 화면을 그대로 쓸 수 있고, 커서와 확대, 자막은 Snapmark가 넣습니다. Mac 앱은 지금처럼 화면에서 찍습니다.

## v0.23.0

**Turn a recording into a written step-by-step guide.**

- **Export Step Guide…** in the editor makes a PDF and a Markdown guide with one screenshot per recorded click, the spot marked with a red ring and a number, and a draft caption. Captions name the app, and with Accessibility on, the button you clicked. Also `Snapmark --step-guide <folder>`.
- Recordings now note which app and on-screen element each click was on (in cursor.json as `clicks[].target`). Password fields and typed text are not read.
- The microphone permission prompt now explains itself in English too.

**한국어**

- 편집기의 **단계 가이드 내보내기…**가 녹화 중 클릭마다 누른 곳을 빨간 고리와 번호로 표시한 화면과 설명 초안을 PDF와 Markdown으로 만듭니다. 설명에는 앱 이름이, 손쉬운 사용 권한이 있으면 누른 버튼 이름까지 들어갑니다. 명령줄은 `Snapmark --step-guide <폴더>`입니다.
- 녹화할 때 클릭마다 누른 앱과 화면 요소를 함께 기록합니다(cursor.json의 `clicks[].target`). 암호 칸과 입력한 글자는 읽지 않습니다.
- 마이크 권한을 물을 때 영어 설명도 함께 보입니다.

## v0.22.0

**Send an exported video straight to a chat.**

- After exporting, **Share…** sends the video to KakaoTalk, Messages, AirDrop, Mail or any app in the macOS share menu, and **Copy File** puts it on the clipboard to paste into a chat.

**한국어**

- 내보내기가 끝나면 **공유…**로 카카오톡, 메시지, AirDrop, 메일 등 macOS 공유 메뉴의 앱에 영상을 바로 보낼 수 있습니다. **파일 복사**를 누르면 클립보드에 들어가서 채팅 창에 붙여 넣을 수 있습니다.

## v0.21.0

**Your camera on the video, fit a scene to its narration, music layers you switch on and off by scene, and text box opacity in the editor.**

- **Record Camera Too** in the menu films you with the Mac's camera while recording the screen. The camera is kept in its own file, and the editor puts it in a circle or a rounded box: change its size, move it to any corner, mirror it or hide it under **Camera** in the project settings. It follows cuts and speed changes, and it is burned into exports and Export for Other Editors. Storyboard runs never record the camera. While recording, a small round preview of the camera shows next to the recorded area (drag it anywhere; it is not in the video).
- The redrawn cursor is now the macOS arrow itself instead of a hand-drawn look-alike, still enlarged and smoothed as you set.
- **Sponsor Snapmark…** in the menu opens the GitHub Sponsors page in your browser. Sponsorships go to Apple notarization first.
- Pressing Stop or Pause on the recording bar no longer counts as a click, so a recording no longer ends with an auto zoom on the bar.

- An audio clip can **Loop**: it repeats to the end of the video, and its right edge on the timeline stretches it as long as you like.
- **Switch on and off by scene**: put the playhead where a scene starts and press **On**, **Half** or **Off**. The level changes over the ramp time (default 1 s) and holds until the next change. A yellow line on the clip shows the level. Lay several loops of one song on the audio track and bring each in and out scene by scene.
- **Fit the video to this narration**: select a narration clip and press **Fit**. The clips from the one under the narration's start up to the next narration (or the end) change speed by one ratio, so the scene ends just after the voice plus a tail you choose. Clips keep their pace relative to each other, images change length, and later texts, hides and audio move with it; texts and music levels inside the scene stretch with it.
- Loops and levels are kept in **Export for Other Editors…** too: each audio file is rendered as you hear it.
- A text with **Box** on now has a **Box opacity** slider, so large callouts over bright pages stay readable without editing project.json.
- In project.json: `camera`, `cameraPath` and `cameraOffset` on recordings, `audioClips[].loopLength`, `audioClips[].levels`, and a `blurs[]` entry needs only `at` and `rect` (it is a pixel mosaic unless `style` says `"blur"`).

**한국어**

- 오디오 클립을 **되풀이**할 수 있습니다. 영상 끝까지 되풀이하고, 타임라인에서 오른쪽 끝을 끌어 원하는 만큼 늘립니다.
- **장면마다 켜고 끄기**: 장면이 시작하는 곳에 재생 위치를 두고 **켜기**, **반**, **끄기**를 누릅니다. 넘어가는 시간(기본 1초) 동안 바뀌고 다음 변화까지 그대로입니다. 클립 위 노란 선이 볼륨을 보여 줍니다. 한 곡의 루프 여러 개를 오디오 트랙에 깔고 장면마다 들이고 뺄 수 있습니다.
- 메뉴의 **녹화할 때 카메라도 찍기**를 켜면 화면과 함께 맥 카메라로 얼굴을 찍습니다. 카메라는 따로 저장되고, 편집기가 원이나 둥근 사각형 창으로 얹습니다. 프로젝트 설정의 **카메라**에서 크기, 귀퉁이 자리, 좌우 뒤집기, 보이기를 바꿉니다. 자르고 빠르게 해도 따라가고, 내보내기와 다른 편집 툴로 내보내기에 구워 넣습니다. 콘티 녹화는 카메라를 찍지 않습니다. 녹화하는 동안 녹화 영역 옆에 내 얼굴이 작은 원으로 보입니다(끌어 옮길 수 있고, 영상에는 안 찍힙니다).
- 다시 그리는 커서가 비슷하게 그린 화살표 대신 맥 기본 화살표 그대로 나옵니다. 크기와 부드럽게는 그대로 됩니다.
- 메뉴의 **후원하기…**가 브라우저로 GitHub Sponsors 페이지를 엽니다. 후원은 먼저 Apple 공증 비용에 씁니다.
- 녹화 막대의 멈추기·일시정지를 누른 것은 더 이상 클릭으로 치지 않아서, 녹화 끝에 막대 쪽으로 자동 확대가 생기지 않습니다.
- **영상을 이 내레이션에 맞추기**: 내레이션 클립을 고르고 **맞추기**를 누르면, 내레이션이 시작할 때 보이는 클립부터 다음 내레이션 앞(없으면 끝)까지의 클립 속도를 한 비율로 바꿔 목소리 끝 + 정한 여유에 장면이 끝납니다. 클립끼리의 빠르기 비율은 그대로이고, 이미지는 길이가 바뀌며, 뒤의 텍스트·가리기·오디오는 따라 밀리고 장면 안의 텍스트와 음악 볼륨 변화는 같이 늘어납니다.
- **다른 편집 툴로 내보내기…**에서도 되풀이와 볼륨 변화가 그대로 들어갑니다. 오디오 파일마다 들리는 그대로 만듭니다.
- 텍스트에 **상자**를 켜면 **상자 진하기** 슬라이더가 생깁니다. 밝은 화면 위 큰 강조 문구를 project.json을 고치지 않고 진하게 할 수 있습니다.
- project.json: `camera`, 녹화 미디어의 `cameraPath`·`cameraOffset`, `audioClips[].loopLength`, `audioClips[].levels`가 생겼고, `blurs[]` 항목은 `at`과 `rect`만 있으면 됩니다(`style`에 `"blur"`를 적지 않으면 픽셀 모자이크).

## v0.20.0

**Hand an edit to Final Cut Pro, Premiere Pro or DaVinci Resolve.**

- **Export for Other Editors…** under the export button writes a folder another editor can open:
  - one file per clip, already trimmed and at its speed, with zoom, cursor, click highlight and mosaic burned in, so nothing you hid comes back;
  - each music or sound clip, trimmed, with its volume and fades;
  - a timeline as FCPXML (Final Cut Pro, DaVinci Resolve) and as Final Cut 7 XML (Premiere Pro, DaVinci Resolve);
  - every text as SRT captions, at the new timeline's times.
- Crossfades become cuts, and still images are handed over as the image files. Texts are not burned in, so you can restyle them in the other editor.
- For agents: `Snapmark --handoff <folder> [--out <folder>]`.

**한국어**

- 내보내기 버튼 아래 **다른 편집 툴로 내보내기…**가 다른 편집 툴에서 열 수 있는 폴더를 만듭니다.
  - 클립마다 파일 하나: 이미 자르고 배속을 입혔고, 확대, 커서, 클릭 표시, 모자이크도 구워 넣어서 가린 내용이 다시 드러나지 않습니다.
  - 음악과 소리 클립: 잘라서 볼륨과 페이드를 입힌 것.
  - 타임라인: FCPXML(Final Cut Pro, DaVinci Resolve)과 Final Cut 7 XML(Premiere Pro, DaVinci Resolve).
  - 모든 텍스트를 SRT 자막으로, 새 타임라인 시각에 맞춰.
- 크로스페이드는 컷으로 바뀌고, 정지 이미지는 이미지 파일로 넘깁니다. 텍스트는 구워 넣지 않아 다른 툴에서 다시 꾸밀 수 있습니다.
- 에이전트용: `Snapmark --handoff <폴더> [--out <폴더>]`.

## v0.19.0

**Storyboard keys reach the app you opened, even while recording.**

- Since macOS 14 an app in the background can't bring another app to the front, so a storyboard's `open` step sometimes left the previous app in front and its key presses were skipped. Snapmark now brings the opened app forward through the Accessibility permission it already has, and brings it back before typing if Snapmark's own recording bar took focus.
- Keys still go only to apps in `allowKeysTo`; if you switch to another app yourself, nothing is typed into it.

**한국어**

- macOS 14부터 뒤에 있는 앱은 다른 앱을 앞으로 데려올 수 없어서, 콘티의 `open` 단계가 앞 앱을 그대로 두는 바람에 키 입력이 건너뛰어지곤 했습니다. 이제 이미 가진 손쉬운 사용 권한으로 연 앱을 맨 앞으로 올리고, Snapmark 녹화 막대가 포커스를 가져가면 입력하기 전에 다시 올립니다.
- 키는 여전히 `allowKeysTo`에 있는 앱에만 갑니다. 사용자가 직접 다른 앱으로 옮기면 그 앱에는 아무것도 입력하지 않습니다.

## v0.18.0

**Recording survives a screen lock.**

- While recording, the screen no longer sleeps and the screensaver doesn't start.
- If the screen locks anyway (you lock it, or it sleeps), the recording pauses, so the lock screen never ends up in the video. The red frame turns to its paused look; resume when you are back.
- Storyboard recordings resume on their own after the screen unlocks, since nobody is there to press Resume.

**한국어**

- 녹화하는 동안 화면이 꺼지거나 화면 보호기가 켜지지 않습니다.
- 그래도 화면이 잠기면(직접 잠그거나 잠자기) 녹화가 일시정지돼 잠금 화면이 영상에 들어가지 않습니다. 빨간 테두리가 일시정지 모양으로 바뀌고, 돌아와서 이어 가면 됩니다.
- 콘티 녹화는 지켜보는 사람이 없으니 잠금이 풀리면 저절로 이어 갑니다.

## v0.17.0

**Storyboards for multi-take videos, and darker text boxes.** Learned from filming a three-minute product demo with an agent.

- Storyboards can run without recording (`"record": false`) for steps that must not be on video, such as signing in, and can keep only the recording folder (`"export": false`) for takes you stitch together later.
- A new `scroll` action scrolls the window under the cursor with the mouse wheel. It works whichever app is in front, so web pages scroll even while Snapmark's recording bar has focus.
- Text pasted by a storyboard is marked so clipboard managers don't keep it, and the clipboard is restored afterwards.
- Texts can set `boxOpacity` for a darker box behind large callouts on bright pages (frames blend in linear light, so about 0.95 is needed for a dark box over white).

**한국어**

- 콘티를 녹화 없이 동작만 하게 하거나(`"record": false`, 로그인처럼 영상에 남기면 안 되는 단계), 나중에 엮을 테이크로 녹화 폴더만 남기게(`"export": false`) 할 수 있습니다.
- 새 `scroll` 동작은 커서 아래 창을 마우스 휠로 스크롤합니다. 앞에 있는 앱과 상관없이 먹어서, Snapmark 녹화 막대가 포커스를 가져가도 웹 페이지가 스크롤됩니다.
- 콘티가 붙여 넣은 글은 클립보드 기록 앱이 남기지 않게 표시하고, 끝나면 클립보드를 되돌립니다.
- 텍스트에 `boxOpacity`를 주면 밝은 화면 위의 큰 강조 문구 상자를 더 진하게 할 수 있습니다(화면을 선형 빛으로 섞어서, 흰 화면 위 어두운 상자는 0.95 정도가 필요합니다).

## v0.16.0

**Scrolling capture.**

- Select an area and press **S** (or the new scroll button on the toolbar). The overlay steps aside and leaves a red frame; scroll down inside it and Snapmark stitches each new part into one tall image. A header or footer that stays put is kept once, not repeated.
- **Auto** scrolls the area for you and stops at the end (needs Accessibility permission). Scrolling too fast or back up is skipped, with a hint to go slower.
- ↩ copies, ⌘S saves, Esc cancels. The result also goes to **Recent Captures**.

**한국어**

- 영역을 고르고 **S**(또는 툴바의 새 스크롤 버튼)를 누르면 오버레이가 비키고 빨간 테두리만 남습니다. 그 안을 아래로 스크롤하면 새로 보이는 부분을 이어 붙여 긴 한 장으로 만듭니다. 고정된 머리글·바닥글은 반복하지 않고 한 번만 넣습니다.
- **자동**은 대신 스크롤하고 끝에 닿으면 멈춥니다(손쉬운 사용 권한 필요). 너무 빨리 넘기거나 위로 올린 부분은 건너뛰고 천천히 하라고 알려 줍니다.
- ↩ 복사, ⌘S 저장, Esc 취소. 결과는 **최근 캡처**에도 남습니다.

## v0.15.0

**Pin a capture to the screen.**

- ⌘P (or the pin button on the toolbar) turns the capture into a small window that floats above everything, right where you took it. Keep a design, a number or an error message in view while you work in another app.
- Drag it to move, scroll or pinch to resize (⌘0 for actual size), double-click or Esc to close. Right-click to copy, save, or make it see-through.
- **Recent Captures** can pin an older capture too.

**한국어**

- ⌘P(또는 툴바의 핀 버튼)로 찍은 이미지를 찍은 자리에 떠 있는 작은 창으로 고정합니다. 다른 앱에서 일하면서 시안, 숫자, 오류 메시지를 계속 보이게 둘 때 씁니다.
- 끌어서 옮기고, 스크롤·핀치로 크기를 바꾸고(⌘0은 원래 크기), 더블클릭이나 Esc로 닫습니다. 오른쪽 클릭으로 복사, 저장, 투명도를 고릅니다.
- **최근 캡처**에서 예전 캡처도 고정할 수 있습니다.

## v0.14.0

**Export presets.**

- Pick what the video is for above the export button: **YouTube** (16:9, 1080p), **Shorts, Reels, TikTok** (9:16, 1080p), **Messenger, email** (720p) or **GIF**. YouTube and Shorts also set the aspect ratio, which you can undo.
- **Messenger, email** keeps 720p but encodes at a lower bitrate, so files come out about a third of the size.
- Exporting at 1080p in 16:9 or 9:16 now gives exactly 1920×1080 or 1080×1920 (it could be off by a couple of pixels).
- For agents: `Snapmark --export <folder> --preset youtube|shorts|messenger|gif`.

**한국어**

- 내보내기 버튼 위 **용도**에서 **유튜브**(16:9, 1080p), **쇼츠·릴스·틱톡**(9:16, 1080p), **메신저·메일**(720p), **GIF**를 고릅니다. 유튜브와 쇼츠는 화면 비율도 맞추고, 실행 취소할 수 있습니다.
- **메신저·메일**은 720p를 유지하면서 비트레이트를 낮춰 용량이 약 3분의 1로 줄어듭니다.
- 16:9·9:16을 1080p로 내보내면 정확히 1920×1080, 1080×1920이 나옵니다 (몇 픽셀 어긋날 때가 있었습니다).
- 에이전트용: `Snapmark --export <폴더> --preset youtube|shorts|messenger|gif`.

## v0.13.0

**Move and resize boxes and mosaics without putting the tool down.**

- A rectangle, ellipse or mosaic you just drew stays selected, with eight handles to resize it. Change its color or size right away, or press ⌫ to delete it. Esc still closes the capture.
- With the same tool still on, drag inside one you drew to move it instead of drawing a new one. Other tools keep drawing on top, so you can still put a mosaic inside a box.
- Select any of them later (with no tool, or the same tool) to get the handles back.

**한국어**

- 방금 그린 사각형, 원, 모자이크는 골라진 채로 손잡이 8개가 생겨 크기를 바꿀 수 있습니다. 바로 색·굵기를 바꾸거나 ⌫로 지울 수 있고, Esc는 예전처럼 캡처를 닫습니다.
- 같은 도구를 켠 채로 그린 도형 안을 끌면 새로 그리지 않고 옮겨집니다. 다른 도구는 그 위에 그대로 그려지므로 사각형 안에 모자이크를 넣을 수 있습니다.
- 나중에 다시 고르면(도구 없이, 또는 같은 도구로) 손잡이가 다시 생깁니다.

## v0.12.0

**Caption styles.**

- Pick a **Style** under **Auto captions** in the editor: classic (box), bold yellow with an outline, minimal with an outline, or a top title. Every auto caption changes at once, and new captions use it.
- Texts get an **Outline** option: a black edge around the letters that reads on any background without a box.
- **Save** on a text keeps its look (font, size, color, box, outline, height) as your own style for every project. **Apply style** puts a style's look on one text without moving it.

**한국어**

- 편집기 **자동 자막**의 **모양**에서 기본(상자), 테두리 두른 굵은 노랑, 테두리 두른 작은 흰 글자, 위쪽 제목을 고릅니다. 자동 자막이 한꺼번에 바뀌고, 새로 만드는 자막도 이 모양을 씁니다.
- 텍스트에 **테두리**가 생겼습니다. 글자 둘레에 검은 테두리를 둘러 상자 없이도 어떤 화면에서든 읽힙니다.
- 텍스트의 **저장**으로 그 모양(서체, 크기, 색, 상자, 테두리, 높이)을 내 스타일로 남겨 모든 프로젝트에서 씁니다. **스타일 입히기**는 텍스트 하나에 모양만 입히고 자리는 그대로 둡니다.

## v0.11.0

**Get your recent captures back.**

- **Recent Captures** in the menu bar menu keeps your last 20 screenshots, including ones you only copied. Pick one to copy it again, save it to your screenshots folder, or open it.
- They stay on this Mac only (`~/Library/Application Support/Snapmark/History`). Turn off **Keep Capture History** to stop keeping them; that also deletes what is there. **Clear History** deletes them and keeps recording new ones.

**한국어**

- 메뉴 막대 메뉴의 **최근 캡처**에 복사만 한 것까지 최근 스크린샷 20장이 남습니다. 골라서 다시 복사하거나, 스크린샷 폴더에 저장하거나, 열 수 있습니다.
- 이 맥(`~/Library/Application Support/Snapmark/History`)에만 남습니다. **캡처 기록 남기기**를 끄면 더 남기지 않고 지금까지 기록도 지웁니다. **기록 지우기**는 지금까지 기록만 지웁니다.

## v0.10.0

**Open the video editor without recording.**

- **New Video Edit…** in the menu bar menu opens an empty editor: bring in videos, images and music and edit them, no recording needed.
- **Recent Videos** lists your latest recordings and edits so you can reopen one in a click.
- **Open Recording to Edit…** is now **Open Video to Edit…**.

**한국어**

- 메뉴 막대 메뉴의 **새 영상 편집…**으로 빈 편집기를 엽니다. 녹화 없이 가진 영상·이미지·음악을 가져와 편집할 수 있습니다.
- **최근 영상**에서 최근 녹화와 편집을 바로 다시 엽니다.
- **녹화 열어서 편집…**은 **영상 열어서 편집…**으로 이름이 바뀌었습니다.

## v0.9.0

**A redrawn cursor you can enlarge, smooth and hide.**

- New recordings keep the cursor out of the video and record where it was, so the editor redraws it: make it bigger, smooth out shaky movement, or hide it under **Cursor** in the editor. It presses down briefly on each click and scales with zoom.
- The redrawn cursor is always an arrow, because macOS no longer offers apps a supported way to read another app's cursor shape. Turn off **Redraw Cursor** in the menu bar menu to keep the system cursor (I-beam, hand…) in the video as before.
- Recordings made before this keep their original cursor.

**한국어**

- 새 녹화는 커서를 영상에 넣지 않고 위치만 기록해서, 편집기의 **커서**에서 크게 키우고, 흔들림을 부드럽게 하고, 숨길 수 있습니다. 클릭할 때 살짝 눌리고, 확대하면 같이 커집니다.
- 다시 그리는 커서는 늘 화살표입니다. macOS가 다른 앱의 커서 모양을 읽는 방법을 더는 권장하지 않기 때문입니다. 시스템 커서(I빔, 손가락 등)를 예전처럼 영상에 넣으려면 메뉴 막대 메뉴의 **커서 다시 그리기**를 끄세요.
- 이전에 찍은 녹화는 원래 커서를 그대로 씁니다.

## v0.8.0

**Change the global shortcuts.**

- **Change Shortcuts…** in the menu bar menu lets you set your own keys for capture (⌥A), record (⌥⇧R) and pause (⌥⇧P), for example when another capture app already uses ⌥A.
- Click a field and press the new combination. It needs ⌘, ⌥ or ⌃ (F-keys can stand alone). If it clashes with another Snapmark shortcut, or another app already holds it, the window says so and keeps the old one.
- Menus, warnings and the recording bar show your shortcuts. Storyboards keep working with the default names.

**한국어**

- 메뉴 막대 메뉴의 **단축키 바꾸기…**에서 캡처(⌥A), 녹화(⌥⇧R), 일시정지(⌥⇧P) 단축키를 바꿀 수 있습니다. 다른 캡처 앱이 ⌥A를 쓰고 있을 때 쓰세요.
- 칸을 누르고 새 조합을 누르면 됩니다. ⌘·⌥·⌃ 중 하나가 필요하고, F키는 혼자도 됩니다. Snapmark의 다른 단축키나 다른 앱과 겹치면 창에서 알려 주고 원래 단축키를 그대로 둡니다.
- 메뉴, 경고, 녹화 막대가 바꾼 단축키를 보여 줍니다. 콘티는 기본 이름 그대로 동작합니다.

## v0.7.1

**See your version and check for updates.**

- The menu bar menu shows the installed version, and **Check for Updates…** opens the latest release in your browser. Snapmark itself still makes no network requests.
- The README explains how to update (Homebrew: `brew upgrade --cask snapmark`).

**한국어**

- 메뉴 막대 메뉴에 설치된 버전이 보이고, **업데이트 확인…**을 누르면 브라우저로 최신 릴리스가 열립니다. 앱 자체는 여전히 인터넷에 접속하지 않습니다.
- README에 업데이트 방법을 적었습니다 (Homebrew: `brew upgrade --cask snapmark`).

## v0.7.0

**Auto captions, crossfades, a separate mic track, and reworking shapes after you draw them.**

Video
- **Auto captions**: transcribes your speech on this Mac and lays it out as captions that follow your cuts and speed changes. Edit them like any text. Needs Speech Recognition permission; macOS downloads the language model the first time.
- **Crossfades** between clips, picture and sound, up to 2 s (**Crossfade from previous** on a clip).
- **Microphone recorded separately** from system audio, with its own volume per clip. Cuts and speed changes keep it in sync.
- **Stitch several recordings**: drop another Snapmark recording folder into the library and it keeps its clicks (auto zoom, click highlight) and microphone.
- **Click highlight**: a ripple where you clicked. Color, size and on/off under **Click highlight**.
- Exported MP4s start playing before they finish downloading on the web and in messengers.

Screenshots
- **Select shapes you drew**: with no tool (press the tool key again or V), click a shape to move it, change its color or size, or delete it with ⌫. Undo covers all of it.
- **Resize the selection** with the eight handles on its border.
- **Pen** (P) for freehand strokes, smoothed so hand jitter doesn't show.

**한국어**

영상
- **자동 자막**: 말한 내용을 이 맥에서 받아써 자막으로 깔아 줍니다. 자르기·배속에 맞춰지고 텍스트처럼 고칠 수 있습니다. 음성 인식 권한이 필요하고, 언어를 처음 쓸 때 macOS가 모델을 내려받습니다.
- 클립 사이 **크로스페이드** (화면과 소리, 최대 2초, 클립의 **앞 클립에서 넘어오기**).
- **마이크를 시스템 소리와 따로 녹음**해서 클립마다 볼륨을 따로 조절합니다. 자르고 배속해도 맞춰집니다.
- **녹화 여러 개 이어 붙이기**: 다른 Snapmark 녹화 폴더를 라이브러리에 넣으면 클릭 기록(자동 확대, 클릭 표시)과 마이크가 따라옵니다.
- **클릭 표시**: 클릭한 곳에 파동이 퍼집니다. **클릭 표시**에서 색·크기·끄기.
- 내보낸 MP4가 웹과 메신저에서 다 받기 전에 재생을 시작합니다.

스크린샷
- **그린 도형 고르기**: 도구를 풀고(도구 키를 다시 누르거나 V) 도형을 클릭하면 옮기고, 색·크기를 바꾸고, ⌫로 지웁니다. 실행 취소도 모두 됩니다.
- 선택 영역 테두리의 손잡이 8개로 **영역 크기 바꾸기**.
- 자유롭게 그리는 **펜**(P). 손떨림이 보이지 않게 다듬습니다.

## v0.6.0

**English and Korean UI, and videos made by an AI agent.**

- The app speaks English or Korean: follows the system, or pick one under **Language** in the menu.
- **Make videos with an AI agent**: a storyboard runner records a scripted demo while driving the mouse and keyboard, then captions, zooms and exports it; or an agent writes `project.json` and renders it with `Snapmark --export`. See `docs/ai-video.md`. The README demo was made this way.
- Fixed a crash when an image was the first clip on the video track.

**한국어**

- 앱 화면이 영어와 한국어를 지원합니다. 시스템 언어를 따르거나 메뉴의 **언어**에서 고릅니다.
- **AI 에이전트로 영상 만들기**: 콘티 실행기가 마우스·키보드를 움직이며 녹화하고 자막·확대를 입혀 내보내거나, 에이전트가 `project.json`을 써서 `Snapmark --export`로 렌더링합니다. `docs/ai-video.ko.md` 참고. README 데모도 이렇게 만들었습니다.
- 영상 트랙 맨 앞에 이미지를 두면 앱이 꺼지던 문제를 고쳤습니다.

## v0.5.0

**Timeline basics.**

- Zoom the timeline down to single frames (pinch, ⌘ + scroll, ⌘+/−), click or drag anywhere empty to move the playhead.
- Blocks snap to the playhead and to each other, with a guide line and a trackpad tick.
- Drag captions on the preview to place them anywhere.
- Install with Homebrew or the release zip.

**한국어**

- 타임라인을 프레임 단위까지 확대하고(핀치, ⌘ + 스크롤, ⌘+/−), 빈 곳을 클릭하거나 끌어 재생 위치를 옮깁니다.
- 블록이 재생 위치와 다른 블록에 붙고, 안내선과 트랙패드 진동으로 알려 줍니다.
- 미리보기에서 자막을 끌어 원하는 곳에 놓습니다.
- Homebrew나 릴리스 zip으로 설치합니다.

## v0.4.0

**First release: screenshots and screen recording with an editor.**

Screenshots (macOS 14+)
- ⌥A: drag an area, or click a window to capture just that window.
- Rectangle, ellipse, arrow, line, mosaic and text, with any color, editable presets, sizes and fonts; edit placed text again.
- ↩ to copy, ⌘S to save; choose where files go.

Recording and editing (macOS 26+)
- ⌥⇧R records a window, an area or the whole screen with system audio and microphone; pause and resume.
- Editor with a media library and multitrack timeline: split, trim, reorder, speed, fades, text, music, mosaic regions, copy and paste.
- Auto zoom on clicks, backgrounds, padding, rounded corners and shadows, 16:9 / 9:16 / 1:1 / 4:3, export to MP4, HEVC or GIF.

**한국어**

스크린샷 (macOS 14 이상)
- ⌥A: 영역을 끌거나 창을 클릭하면 그 창만 찍습니다.
- 사각형, 원, 화살표, 선, 모자이크, 텍스트. 원하는 색, 바꿀 수 있는 자주 쓰는 색, 크기, 서체. 적은 텍스트 다시 고치기.
- ↩ 복사, ⌘S 저장, 저장 위치 고르기.

녹화와 편집 (macOS 26 이상)
- ⌥⇧R로 창·영역·화면 전체를 시스템 소리, 마이크와 함께 녹화하고 일시정지·계속합니다.
- 미디어 라이브러리와 멀티트랙 타임라인 편집기: 나누기, 자르기, 순서 바꾸기, 속도, 페이드, 텍스트, 음악, 모자이크, 복사·붙여넣기.
- 클릭 자동 확대, 배경·여백·둥근 모서리·그림자, 16:9·9:16·1:1·4:3, MP4·HEVC·GIF 내보내기.
