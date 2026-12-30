# Make videos with an AI agent

[English](https://github.com/kimmin1kk/snapmark/blob/main/docs/ai-video.md) | [한국어](https://github.com/kimmin1kk/snapmark/blob/main/docs/ai-video.ko.md)

Snapmark can be driven entirely from files, so an AI coding agent (Claude Code, Codex and the like) can make a video from a storyboard you describe in plain words. The README demo was made this way: see [scripts/demo-storyboard.json](https://github.com/kimmin1kk/snapmark/blob/main/scripts/demo-storyboard.json).

There are three workflows. Pick by what the video is made of.

| The video is… | Workflow | What the agent writes | Command |
|---|---|---|---|
| A screen demo: clicking through an app, a tutorial, a feature tour | **A. Storyboard recording** | a storyboard JSON (mouse, keys, captions) | `Snapmark --storyboard board.json` |
| A website or web app, without taking over the Mac | [**Web pages in the background**](#web-pages-in-the-background) | a storyboard JSON with page selectors | `web-record.mjs`, then `Snapmark --export folder` |
| An edit of files you already have: clips, images, music | **B. Timeline as data** | a `project.json` (the edit itself) | `Snapmark --export folder` |

Snapmark records and edits; it does not generate footage. For scenes that do not exist yet (live action, animation), make the clips with a generation tool first, then assemble them with workflow B. Intros, title cards and motion graphics can be written as HTML and rendered with [HyperFrames](https://github.com/heygen-com/hyperframes) (`npx hyperframes render --output intro.mp4`), then added as video clips; render them at the edit's size (1920×1080 for 16:9) and full-frame, because Snapmark does not layer transparent overlays.

## Before you start

- macOS 26 or later, with Snapmark installed (`brew install --cask kimmin1kk/tap/snapmark`). The binary is `/Applications/Snapmark.app/Contents/MacOS/Snapmark`, or `~/Applications/...` if you built it with `scripts/bundle.sh --install`.
- For workflow A, **quit the running Snapmark first** (`pkill -x Snapmark`). The storyboard run starts its own copy, and two copies would fight over ⌥A and ⌥⇧R. Reopen it afterwards.
- Permissions for workflow A: **Screen & System Audio Recording**, and **Accessibility** because Snapmark moves the mouse and presses keys. The first run opens the Accessibility prompt and stops; turn Snapmark on and run again. Workflow B needs no permissions.
- During a run: turn on **Do Not Disturb** (notification banners land inside the recording), close anything private near the recorded area, and keep your hands off the mouse and keyboard.

## Still captures

To capture a window or a region as a PNG, no storyboard is needed. These commands do not touch the mouse, the keyboard or a running Snapmark, so the user can keep working.

```sh
Snapmark --list-windows                          # id, pid, app, bundle id, x,y,w,h, title (front window first)
Snapmark --list-windows --app com.apple.TextEdit --json
Snapmark --capture --window 1234 --out shot.png  # that window only, even if other windows cover it
Snapmark --capture --app com.apple.TextEdit --title "notes" --out shot.png   # front window that matches
Snapmark --capture --region 100,80,1280,720 --out shot.png   # points from the main display's top left
```

- `--app` (bundle id), `--pid` and `--title` (part of the title) can be combined. Minimized windows and windows in other Spaces are not listed.
- `--region` must fit inside one display and shows whatever is there, including other apps. Prefer a window when the screen may hold something private.
- An existing `--out` file is overwritten. Images are full Retina pixels.
- Only Screen Recording permission is needed, not Accessibility. Run from a shell, macOS checks the app that runs the command (the terminal or editor), not Snapmark.
- Exit codes: `0` saved, `2` wrong options, `3` no permission, `4` no such window or region, `5` capture or save failed. Errors go to stderr.

## A. Storyboard recording

Snapmark records a region of the screen while it plays the storyboard's steps with smooth synthetic mouse and keyboard input. Then it adds one caption per step, optional zooms and speed-ups, a styled background and an outro, and exports MP4 and GIF.

### Storyboard file

```json
{
  "coords": "screen",
  "region": [100, 80, 1280, 720],
  "aspect": "landscape16x9",
  "look": "styled",
  "language": "en",
  "outro": "Made with Snapmark",
  "output": "~/Desktop/my-demo",
  "allowKeysTo": ["com.apple.TextEdit"],
  "steps": [
    { "caption": "Open the app", "actions": [
      { "open": "com.apple.TextEdit" }, { "wait": 1.0 } ] },
    { "caption": "Type a title", "zoom": 1.6, "actions": [
      { "click": [400, 300] }, { "paste": "Release notes" }, { "keys": "return" } ] },
    { "caption": "Waiting is sped up", "speed": 3, "actions": [
      { "wait": 4.0 } ] }
  ]
}
```

| Field | Meaning |
|---|---|
| `coords` | `"screen"`: coordinates are points from the top-left of the main display (menu bar included). `"stage"`: from the top-left of the built-in demo stage's content. |
| `region` | `[x, y, width, height]` to record, in `coords`. Default: the stage window, or the whole main display. |
| `stage` | `true` opens Snapmark's built-in demo window (made-up release dashboard) and records exactly that window. Good for trying things out. |
| `aspect` | `original`, `landscape16x9`, `portrait9x16`, `square`, `classic4x3` |
| `look` | `"styled"` (gradient background, padding, rounded corners, shadow) or `"plain"` |
| `language` | `"en"` or `"ko"`: Snapmark's own UI language during the run, restored afterwards |
| `captionFont` | PostScript font name for captions; default is the system font |
| `outro` | Text shown large for the last 2 seconds |
| `output` | Folder for `demo.mp4` (1080p) and `demo.gif` (720p). Default: the recording folder in `~/Movies/Snapmark` |
| `allowKeysTo` | Bundle IDs of apps that may receive key presses. Keys are never sent to any other app; Snapmark's own windows and its global shortcuts are always allowed. |
| `record` | `false` runs the steps without recording: signing in, setting up a page, anything that must not be on video. Pasted text is marked so clipboard managers skip it, and the clipboard is restored afterwards |
| `export` | `false` keeps only the recording folder (`project.json` with one caption per step as time markers) and skips `demo.mp4`/`demo.gif`, for takes you will stitch together later |
| `dryRun`, `dryRunSeconds` | Show the stage only (no recording, no input) so you can screenshot it and pick coordinates |
| `steps[].caption` | Caption shown while the step runs |
| `steps[].zoom` | Zoom scale that follows the cursor during the step, e.g. `1.6` |
| `steps[].speed` | Play the step faster, e.g. `2.5` for waiting and countdowns; captions are retimed |

| Action | Meaning |
|---|---|
| `{"move": [x, y], "seconds": 0.6}` | Glide the cursor there |
| `{"click": [x, y]}` | Glide, then click |
| `{"drag": [[x1, y1], [x2, y2]], "seconds": 0.8}` | Press, glide, release |
| `{"scroll": 400, "seconds": 1.5}` | Scroll the window under the cursor by that many points (positive = down) with the mouse wheel. Works whatever app is in front, unlike key presses, so use it for web pages |
| `{"keys": "opt+shift+r"}` | Press a key with modifiers: `cmd`, `opt`, `shift`, `ctrl` + a letter, digit, `[`, `]`, `return`, `esc`, `space`, `tab`, `delete`, `left`, `right`, `up`, `down` |
| `{"paste": "text"}` | Replace the focused field's text via the clipboard (⌘A, ⌘V). Use this for anything but plain ASCII: typing through an input method such as Korean is unreliable |
| `{"type": "text"}` | Type character by character (plain ASCII) |
| `{"resign": true}` | Take focus out of a text field, so following shortcuts are not typed into it |
| `{"open": "com.apple.TextEdit"}` | Open or bring forward an app by bundle ID or `.app` path. It is brought to the front through Accessibility, so following keys reach it even while recording |
| `{"wait": 1.0}` | Pause |

Snapmark's own shortcuts work inside a storyboard: `opt+a` captures, `opt+shift+r` starts and stops a recording (its editor opens inside the recorded area), and the editor's single-key shortcuts (`t`, `m`, `z`, `space`…) work once its window is in front. If the user changed these global shortcuts, keep writing the defaults (`opt+a`, `opt+shift+r`, `opt+shift+p`): the runner presses whatever is set now.

### The loop an agent should follow

1. **Look before clicking.** Take a screenshot (`screencapture -x shot.png`; Retina screenshots are 2× pixels, so divide by 2 for points) or run with `"dryRun": true` for the stage. Read coordinates off the image; do not guess.
2. **Run** `Snapmark --storyboard board.json` and wait for `exported …/demo.mp4`.
3. **Review frames** instead of trusting the run:
   ```sh
   ffmpeg -ss 5 -i demo.mp4 -frames:v 1 frame-05.png    # one frame
   ffmpeg -i demo.mp4 -vf "fps=1/3,scale=480:-1,tile=4x3" sheet.png   # contact sheet
   ```
   Check that every caption matches what is on screen, that clicks and typing landed, and that **nothing private is visible** (other windows, notifications, terminals).
4. **Fix the storyboard and run again.** Delete the recording folders that the failed runs left in `~/Movies/Snapmark`.

### Safety built into the runner

- Records only `region`; Snapmark's stage and editor windows float above other apps so nothing behind them is recorded.
- Never sends ordinary keys to an app outside `allowKeysTo`; such keys are skipped and logged.
- Turns the microphone off, and restores the clipboard, app language and text font afterwards.

## Web pages in the background

For a website or web app, the recording does not need the user's mouse, keyboard or screen. The plugin's `scripts/web-record.mjs` ([source](https://github.com/kimmin1kk/snapmark/blob/main/plugin/skills/video/scripts/web-record.mjs)) plays the steps in a headless Chrome and writes a project folder with `recording.mov`, `cursor.json` and `project.json`. Snapmark then renders it like any other recording, drawing the cursor, click ripples, zooms and captions. Mac apps still need workflow A.

It needs Google Chrome, Node.js, FFmpeg, and `playwright-core` in the folder you run it from. It does not need Snapmark to be closed, or any macOS permission.

```sh
npm i playwright-core
node web-record.mjs board.json --shot shot.png   # open the page, run "setup", take a screenshot
node web-record.mjs board.json --out take1       # record into a new folder
Snapmark --export take1 --preset youtube
```

```json
{
  "url": "https://example.com/app",
  "viewport": [1280, 720],
  "setup": [{ "waitFor": "#dashboard" }],
  "steps": [
    { "caption": "Open a report", "zoom": 1.5, "actions": [{ "click": "text=Reports" }, { "waitFor": "h1" }, { "wait": 1 }] },
    { "caption": "Search", "actions": [{ "click": "#search" }, { "type": "invoices" }, { "press": "Enter" }, { "wait": 1.5 }] }
  ]
}
```

| Field | Meaning |
|---|---|
| `url` | Page to open. `setup` actions run before the recording starts |
| `viewport` | Page size in points, default `[1280, 720]`; recorded at 2× pixels. For `portrait9x16` use a tall one such as `[450, 800]` |
| `aspect`, `look`, `outro` | As in a storyboard |
| `css` | Extra CSS for the first page, for example to hide a cookie banner. It is gone after moving to another page |
| `locale`, `colorScheme` | Browser language (`"en-US"`) and `"light"` or `"dark"` |
| `storageState` | File with a saved sign-in, relative to the storyboard. See below |
| `steps[].caption`, `zoom`, `speed` | As in a storyboard. `zoomOn` (a selector or `[x, y]`, read at the end of the step) holds the zoom there instead of following the cursor |

A target is a [Playwright selector](https://playwright.dev/docs/other-locators) (`"#save"`, `"text=Save"`) or `[x, y]` in points from the top left of the page's visible area.

| Action | Meaning |
|---|---|
| `{"move": target}`, `{"click": target}` | Glide there, and click. `"seconds"` sets the pace, `"button": "right"` right-clicks |
| `{"drag": [[x, y], [x, y]], "seconds": 0.8}` | Press, glide through the points, release |
| `{"type": "text"}`, `{"press": "Enter"}` | Type into the focused field (any language), press a key (`"ControlOrMeta+A"`) |
| `{"scroll": 400, "seconds": 1}` | Scroll what is under the cursor, positive = down |
| `{"waitFor": "selector"}`, `{"wait": 1}`, `{"goto": "url"}` | Wait for an element, pause, open another page |
| `{"highlight": target}` | Orange outline around an element or `[x, y, width, height]`, drawn only for the video; `null` hides it |
| `{"run": async ({ page, click, wait }) => { … }}` | Anything else, in a `.mjs` storyboard (`export default { … }`). It gets the Playwright `page` and the actions above as functions |

- A step that fails stops the run, and the message names the action and a screenshot of the page at that moment.
- Sound is not recorded, and only the first tab is. Add music or narration in the edit.
- Sign-in: the browser starts empty. The user runs `npx playwright-core open --channel chrome --save-storage=auth.json <url>`, signs in themselves and closes the window; then set `"storageState": "auth.json"`. That file is a live login: keep it out of git and delete it afterwards.
- The page is real. Clicks submit, post and buy, so use a test account or a practice mode, and look for other people's names on screen.

## B. Timeline as data

The editor saves everything in `project.json`. An agent can write that file directly and render it, with no clicking at all. Open the folder in the editor afterwards to fine-tune by hand (menu **Open Video to Edit…** or **Recent Videos**).

```json
{
  "assets": [
    { "id": "A1000000-0000-0000-0000-000000000001", "kind": "video", "path": "/Users/me/clips/scene1.mov", "name": "scene 1", "duration": 0, "width": 0, "height": 0, "hasAudio": false, "isRecording": false },
    { "id": "A1000000-0000-0000-0000-000000000002", "kind": "image", "path": "/Users/me/clips/title.png", "name": "title", "duration": 0, "width": 0, "height": 0, "hasAudio": false, "isRecording": false },
    { "id": "A1000000-0000-0000-0000-000000000003", "kind": "audio", "path": "/Users/me/music/bed.m4a", "name": "music", "duration": 0, "width": 0, "height": 0, "hasAudio": true, "isRecording": false }
  ],
  "clips": [
    { "id": "C1000000-0000-0000-0000-000000000001", "assetID": "A1000000-0000-0000-0000-000000000002", "start": 0, "end": 2, "speed": 1, "volume": 1, "fadeIn": 0.5, "fadeOut": 0 },
    { "id": "C1000000-0000-0000-0000-000000000002", "assetID": "A1000000-0000-0000-0000-000000000001", "start": 1, "end": 7, "speed": 1.5, "volume": 1, "fadeIn": 0, "fadeOut": 0.5 }
  ],
  "audioClips": [
    { "id": "D1000000-0000-0000-0000-000000000001", "assetID": "A1000000-0000-0000-0000-000000000003", "start": 0, "end": 6, "at": 0, "volume": 0.6, "fadeIn": 0.3, "fadeOut": 1 }
  ],
  "texts": [
    { "id": "E1000000-0000-0000-0000-000000000001", "text": "Episode 1", "at": 0.3, "duration": 2.5, "size": 0.06, "color": { "r": 1, "g": 1, "b": 1, "a": 1 }, "position": [0.5, 0.85], "boxed": true }
  ],
  "blurs": [], "zooms": [],
  "look": { "background": { "gradient": { "_0": 1 } }, "padding": 0.06, "cornerRadius": 0.03, "shadow": 0.5 },
  "aspect": "portrait9x16", "volume": 1, "muted": false
}
```

```sh
Snapmark --export ~/Desktop/episode1 --format mp4 --resolution 1080p   # mp4 | hevc | gif, original | 1080p | 720p
Snapmark --export ~/Desktop/episode1 --preset shorts                   # youtube | shorts | messenger | gif
```

`--preset` sets the format and resolution in one go; `youtube` and `shorts` also set the aspect ratio (16:9, 9:16) for this export without changing `project.json`, and `messenger` writes 720p H.264 at a lower bitrate. `--format` and `--resolution` given alongside override the preset.

Rules that keep a hand-written project valid:

- Every `id` is a UUID string; `assetID` must point to an entry in `assets`. `path` may be absolute, or relative to the project folder.
- `duration`, `width`, `height`, `hasAudio` can be `0`/`false`: Snapmark reads them from the files.
- Times are seconds. `clips` play in order on the video track; `start`/`end` are times inside the media (for an image, `end` is how long it shows). `speed` runs from 0.25 to 8.
- `clips[].transition` (seconds, up to 2) crossfades a clip in from the one before it; the clips overlap, so the video gets that much shorter and later `at` times move earlier.
- `audioClips[].at`, `texts[].at` and `blurs[].at` are times in the final video.
- Music layers: `audioClips[].loopLength` repeats `[start, end)` until the clip is that long. `audioClips[].levels` is a list of `{ "t": 12, "volume": 0, "ramp": 1 }`: from `t` seconds into the clip, move to `volume` (0–1, multiplied by the clip's `volume`) over `ramp` seconds (default 1) and hold until the next change. Before the first change it plays at full level. Put several loops of one song at `at: 0` with the same `loopLength` and switch each on and off at scene times.
- Narration-paced edits: put each scene's narration as an audio clip at the scene's start, open the folder in the editor, select a narration and press **Fit** (or compute `speed` yourself: scene clips' source length ÷ narration length). Fit changes the speed of the clips from the one under the narration's start up to the clip where the next non-looping audio clip starts (or the end of the video), by one ratio within 0.25×–8×, and moves later texts, blurs and audio by the difference.
- Positions and sizes are fractions: `texts[].position` is the text's center on the canvas (`[0.5, 0.85]` is bottom center), `size` is a fraction of the canvas height, `blurs[].rect` is `[[x, y], [width, height]]` of the video content, `zooms[]` use the media's own time with `scale` and `center`.
- To stitch several Snapmark recordings (for example one storyboard run per scene), add each `recording.mov` as a `video` asset with `"isRecording": true` and an absolute `path`: its `cursor.json` next to it supplies auto zoom and click highlights, and you can point `micPath` at its `mic.m4a`.
- A recording asset may have `"micPath": "mic.m4a"` (the microphone, recorded separately). It follows the clip's cuts and speed; set its level with `clips[].micVolume` (0–2), while `clips[].volume` is the system audio in the video file.
- A recording asset may also have `"cameraPath": "camera.mov"` and `"cameraOffset"` (seconds the camera file started after the screen). The top-level `camera` places it on every clip of that recording: `{ "visible": true, "position": [0.86, 0.8], "size": 0.26, "shape": "circle", "mirrored": true }` (`position` is the center as a fraction of the canvas, `size` the height as a fraction of the canvas's short side, 0.1–0.5, `shape` `"circle"` or `"rounded"`). Storyboard runs never record the camera.
- Recordings made with **Redraw Cursor** on have `"cursorOverlay": true` on their asset: the video has no cursor, and `cursor` (`{ "visible": true, "size": 1.5, "smoothing": 0.5 }`, size 0.5–4, smoothing 0–1) draws an arrow from `cursor.json`.
- `clickEffect` is `{ "enabled": true, "color": { "r": 1, "g": 0.47, "b": 0.36, "a": 1 }, "size": 0.035 }`: a ripple at each recorded click (recordings only; `size` is a fraction of the video's short side). New recordings have it on; hand-written projects default to off.
- `texts[].boxed` puts a translucent box behind the text; `texts[].outline` draws a black outline around the letters instead, readable without a box. `texts[].boxOpacity` (0–1, default 0.55) darkens the box; frames blend in linear light, so a dark box over a white page needs about 0.95 or more.
- `blurs[]` need only `at` and `rect`. `style` is `"pixelate"` (default) or `"blur"`, `strength` is 0–1 (default 0.5), `duration` defaults to 3 seconds.
- `captionStyle` is the look of auto captions: `{ "id": "classic", "name": "", "size": 0.045, "color": {…}, "boxed": true, "outline": false, "y": 0.88 }` plus an optional `fontName`. `--captions` uses it for new captions. Built-in looks in the editor: classic (box), bold yellow (outline), minimal (outline), top title.
- `look.background` is `{ "none": {} }`, `{ "gradient": { "_0": 0…7 } }` or `{ "solid": { "_0": { "r": 1, "g": 1, "b": 1, "a": 1 } } }`.

Captions from speech: `Snapmark --captions <folder> --lang en-US` transcribes the project's speech on-device (the mic track when there is one) and writes captions into `project.json` as texts with `"isAutoCaption": true`, timed to the current cuts and speeds. Run it after the edit is final, or again after changing cuts; it replaces earlier auto captions and keeps hand-written texts. The first run asks for Speech Recognition permission and may download the language model; run it through the app bundle (`open -W -n /Applications/Snapmark.app --stdout out.txt --args --captions …`) so the permission prompt names Snapmark.

Review the result with the same frame commands as above.
