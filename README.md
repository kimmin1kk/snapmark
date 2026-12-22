<div align="center">

<br>

<img src="assets/wordmark.png" alt="SNAPMARK" width="62%">

<br>
<br>

<img src="assets/icon.png" alt="Snapmark icon: white viewfinder corners, an arrow and a yellow highlighter stroke on a coral-to-violet rounded square" width="168">

<br>
<br>

**Press <kbd>⌥</kbd> <kbd>A</kbd>. Click a window. Mark it up. Hit <kbd>↩</kbd>. Done.**

[![macOS 14+](https://img.shields.io/badge/macOS-14%2B-ff7a5c?labelColor=black&logo=apple&logoColor=white&style=flat-square)](#requirements)
[![Swift 6](https://img.shields.io/badge/Swift-6-f54085?labelColor=black&logo=swift&logoColor=white&style=flat-square)](Package.swift)
[![Offline](https://img.shields.io/badge/network-none-6b45f5?labelColor=black&style=flat-square)](#privacy)
[![License: MIT](https://img.shields.io/badge/license-MIT-white?labelColor=black&style=flat-square)](LICENSE)
[![Vibe coded](https://img.shields.io/badge/vibe%20coded-Claude%20Code-d97757?labelColor=black&style=flat-square)](#vibe-coded)
[![Sponsor](https://img.shields.io/badge/sponsor-%E2%9D%A4-ea4aaa?labelColor=black&logo=githubsponsors&logoColor=white&style=flat-square)](https://github.com/sponsors/kimmin1kk)

[English](README.md) | [한국어](README.ko.md)

**Snapmark** is a menu bar screenshot and screen recording tool for **macOS only**.<br>
Freeze the screen, take a window or an area, draw on it right where it is, and copy it in one keystroke.<br>
Or record it and finish the video in a multitrack editor with auto zoom, backgrounds, text and music. No account, no network.

Why and how it was built: [blog post (in Korean)](https://blog.kimmin1.com/posts/snapmark-mac-screenshot-recorder/).

<br>

<img src="assets/demo.gif" alt="Snapmark demo: Option+A captures an area, an arrow, a mosaic over an API key and a text are added, a box is drawn and resized, and Command+P pins it on screen; Option+Shift+R records part of the screen with auto zoom on clicks; the editor opens, a gradient background, a caption dragged on the preview and a mosaic region are added, and it plays" width="880">

<sub>🎬 <b>Made with Snapmark.</b> Recorded with Snapmark, edited and exported by Snapmark's own editor. The storyboard is <a href="scripts/demo-storyboard.json">scripts/demo-storyboard.json</a>.</sub>

</div>

## Install

```sh
brew install --cask kimmin1kk/tap/snapmark
```

Or download `Snapmark-x.y.z.zip` from [Releases](https://github.com/kimmin1kk/snapmark/releases) and move `Snapmark.app` to Applications. No Xcode or Swift needed; it runs on Apple Silicon and Intel.

**Updating.** With Homebrew, `brew outdated --cask` shows whether a new version is out and `brew upgrade --cask snapmark` installs it. If you downloaded the zip, download the new one; to hear about new versions, choose **Watch → Custom → Releases** on this repository. The menu bar menu shows your version, and **Check for Updates…** opens the latest release page. **Sponsor Snapmark…** opens the GitHub Sponsors page.

> [!IMPORTANT]
> Snapmark is not notarized by Apple yet. The first time you open it, macOS blocks it: click **Done** in the warning, then go to System Settings → Privacy & Security, click **Open Anyway**, and enter your login password. The button only shows for about an hour after the block, so if it's missing, open Snapmark again ([Apple's guide](https://support.apple.com/guide/mac-help/open-a-mac-app-from-an-unknown-developer-mh40616/mac)). [Sponsoring](https://github.com/sponsors/kimmin1kk) goes to the $99/year Apple fee that makes this warning go away.<br>
> Then allow **Screen & System Audio Recording** in the same place and reopen Snapmark. Until builds are signed, macOS may ask for that permission again after an upgrade.<br>
> If Homebrew refuses the tap as untrusted (Homebrew 7), run `brew trust kimmin1kk/tap` first.

<details>
<summary>Build from source</summary>

```sh
git clone https://github.com/kimmin1kk/snapmark.git
cd snapmark
scripts/setup-signing.sh        # once: a local signing cert so permissions survive rebuilds
scripts/bundle.sh --install     # builds Snapmark.app into ~/Applications and opens it
```

Needs Xcode 26 or later. `UNIVERSAL=1` builds for Apple Silicon and Intel.

</details>

<br>

## What you get

- **Window or area, your call.**<br>
  <kbd>⌥</kbd> <kbd>A</kbd> freezes every display and highlights the window under the cursor.<br>
  Click to take that window only. Windows stacked on top of it are left out.<br>
  Drag to take an area; hold <kbd>⇧</kbd> for a square.

- **Long pages in one shot.**<br>
  Select an area and press <kbd>S</kbd> (or the scroll button): the overlay steps aside, leaving a frame. Scroll down inside it and Snapmark stitches what comes into view into one tall image, keeping a fixed header and footer only once. **Auto** scrolls for you (needs Accessibility permission). <kbd>↩</kbd> copies, <kbd>⌘</kbd> <kbd>S</kbd> saves.

- **Mark it up in place.**<br>
  The toolbar sticks to your selection: rectangle, ellipse, arrow, line, pen, mosaic, text.<br>
  One key per tool, <kbd>1</kbd>–<kbd>6</kbd> for preset colors, <kbd>⇧</kbd> snaps lines to 45° and shapes to squares.<br>
  Need another color? <kbd>C</kbd> opens the macOS color panel right next to the toolbar: wheel, sliders, your saved colors, and an eyedropper for the frozen screen.<br>
  The last color you used is remembered for the next capture.<br>
  Right-click any of the six preset swatches to change it from the color panel; your palette is kept for <kbd>1</kbd>–<kbd>6</kbd> and future captures (reset it from the menu).

- **Text you can come back to.**<br>
  Click a text with the text tool (or double-click it with no tool) to edit it again; color, size and font changes apply while you type.<br>
  Pick a font from the list attached to the toolbar: the system font, Apple SD Gothic Neo, Nanum Gothic, Nanum Myeongjo, Nanum Pen, Helvetica Neue, Avenir Next and more, each shown in its own face. **All fonts…** opens the macOS font panel for anything else.

- **Mosaic you can dial.**<br>
  Pick a tool and a slider attaches to the toolbar: mosaic strength (3–48), stroke width (1–20) or text size (10–72).<br>
  Drag it, or nudge with <kbd>[</kbd> <kbd>]</kbd> and the scroll wheel. Each value is remembered for the next capture.

- **One keystroke out.**<br>
  <kbd>↩</kbd> copies to the clipboard as PNG and TIFF, sized for Retina so it pastes at the size you saw.<br>
  <kbd>⌘</kbd> <kbd>S</kbd> saves a PNG to `~/Pictures/Snapmark`, or any folder you pick under **Save Location** in the menu.<br>
  <kbd>⌘</kbd> <kbd>P</kbd> pins it to the screen: it floats above other windows right where you took it, so you can keep a reference in view. Drag to move, scroll or pinch to resize, double-click or <kbd>Esc</kbd> to close; right-click to copy, save or make it see-through.

- **Get it back later.**<br>
  **Recent Captures** in the menu keeps your last 20 captures, including ones you only copied. Copy one again, pin it, save it, or open it.<br>
  They stay in `~/Library/Application Support/Snapmark/History`. Turn off **Keep Capture History** to stop and delete them.

- **What you see is what you save.**<br>
  The overlay and the exported image are drawn by the same renderer.<br>
  Cropping, flipping, mosaic and window compositing are covered by tests.

- **Record, then polish.** <sub>macOS 26+</sub><br>
  <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd> picks a window, an area or the whole screen the same way, and records it with system audio and your microphone, kept separate so you can set their levels independently in the editor. Turn on **Record Camera Too** in the menu to film yourself as well: the editor puts the camera in a circle or rounded box you can resize, move to any corner or turn off afterwards.<br>
  A 3-second countdown, a dashed red frame around what is being recorded, and a floating bar with the timer, **Pause**, **Stop** and **Discard** (none of it ends up in the video).<br>
  While recording, the screen stays awake. If it locks anyway, the recording pauses so the lock screen never ends up in the video; resume when you are back.<br>
  Pause and resume as often as you like with the bar, the menu or <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd>; the pieces are joined into one recording without re-encoding, and cursor clicks stay in sync.<br>
  Stop with the bar, the menu bar timer or <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd>; the editor opens right away.

- **Auto zoom on clicks.**<br>
  Every click is recorded, so the editor zooms in where you clicked and the camera follows your cursor smoothly.<br>
  Add your own zooms with <kbd>Z</kbd>, change the scale and length, or pin a zoom to a fixed spot.<br>
  Each click also shows a ripple, so viewers see what was clicked; change its color and size, or turn it off, under **Click highlight**.<br>
  The cursor is recorded separately and redrawn, so you can make it bigger, smooth out shaky movement or hide it under **Cursor**; it presses down on each click. It is always drawn as the macOS arrow; turn off **Redraw Cursor** in the menu to keep the system cursor (I-beam, hand…) in the video instead.

- **Captions from your voice.**<br>
  **Auto captions** transcribes what you said on this Mac and lays it out as captions that follow your cuts and speed changes; edit and move them like any text. It uses the separate mic track when there is one.<br>
  Pick a caption **Style** (boxed, bold yellow with an outline, minimal, top title) and every auto caption changes at once; save any text's look as your own style.<br>

- **Backgrounds that make it look finished.**<br>
  Eight gradients or any solid color, with padding, rounded corners and a soft shadow around the recording.

- **A media library and a multitrack timeline.**<br>
  Bring in videos, images and music with <kbd>⌘</kbd> <kbd>I</kbd> or by dropping files from Finder, then drag them onto the video or audio track, or double-click to append.<br>
  Add another Snapmark recording folder the same way to stitch several takes: each keeps its clicks (auto zoom, click highlight) and its microphone.<br>
  Video, zoom, text and audio tracks with filmstrip thumbnails; zoom the timeline in and out, and it follows the playhead while playing.<br>
  Drag clips to reorder (a blue marker shows where it lands), drag edges to trim, split with <kbd>S</kbd>, delete with <kbd>⌫</kbd>.<br>
  Click or drag anywhere empty to move the playhead, or drag its red head. Pinch, <kbd>⌘</kbd>/<kbd>⌥</kbd> + scroll or <kbd>⌘</kbd> <kbd>+</kbd>/<kbd>−</kbd> zooms down to single frames, around the mouse.<br>
  Blocks snap to the playhead and to every other block's edges; a yellow guide and a trackpad tick tell you it clicked into place (toggle with **Snap**).<br>
  Drag an edge past the end of the media to slow the clip down, or hold <kbd>⌥</kbd> while dragging to change its speed without cutting.<br>
  Every button shows its shortcut on hover, and a shortcut strip under the player can be toggled with the ⌨ button.<br>
  Zooms move and resize on their track like text and audio. Click a library item and press <kbd>⌫</kbd> to remove it (with a confirmation when it is in use).<br>
  Edits are saved as you go, so closing or quitting never loses work.

- **Pace, fade and mix.**<br>
  Per-clip speed from 0.25× to 8× (the voice keeps its pitch), fade in and out, crossfades between clips (picture and sound), per-clip volume, and background music with its own volume and fades. Music can loop to the end of the video, and each layer can be switched on, down or off from the playhead, so stems of one song come in and drop out scene by scene. Select a narration clip and **Fit** speeds up or slows down the clips under it, all by the same ratio, so the scene ends just after the voice.

- **Hide what should not be seen.** Press <kbd>M</kbd> to add a mosaic (or blur) region on its own track, then drag and resize it right on the preview. It sticks to the content, so it stays on target through zooms and cursor follow.

- **Copy, paste, duplicate.** <kbd>⌘</kbd> <kbd>C</kbd> / <kbd>⌘</kbd> <kbd>X</kbd> / <kbd>⌘</kbd> <kbd>V</kbd> at the playhead and <kbd>⌘</kbd> <kbd>D</kbd> right after, for clips, text, audio, zooms and mosaics, even between editor windows.

- **Text and captions.** Press <kbd>T</kbd>, then drag the text anywhere on the preview (it snaps to the center). Pick the font, size and color, with an optional box behind it for readable captions.

- **Any shape.** Original, 16:9, 9:16 for Shorts and Reels, 1:1 or 4:3; the recording is fitted onto the background.

- **Export the way you need it.**<br>
  MP4 in H.264 or HEVC at original, 1080p or 720p (short side), or a looping GIF. Volume and mute apply to the export.<br>
  Or pick what it's for: **YouTube** (16:9, 1080p), **Shorts, Reels, TikTok** (9:16, 1080p), **Messenger, email** (720p at a lower bitrate, about a third of the size) or **GIF**.<br>
  When it's done, **Share…** sends it to KakaoTalk, Messages, AirDrop or Mail, and **Copy File** lets you paste it into a chat.<br>
  **Export for Other Editors…** hands the edit to Final Cut Pro, Premiere Pro or DaVinci Resolve: one file per clip (trimmed, at its speed, with zoom, cursor and mosaic burned in), each audio clip, an FCPXML and a Final Cut 7 XML timeline, and the texts as SRT.<br>
  **Export Step Guide…** makes a PDF and a Markdown guide (guide.md plus images) with one screenshot per recorded click, the spot marked with a red ring and a number, and a draft caption, for manuals and how-tos. It follows the edit, so clicks in cut parts are left out. Captions name the app you clicked in, and with Accessibility on, the button too, like "In TextEdit, click the “Save” button". Password fields and typed text are never read.

- **Let an AI agent make the video.** <a id="ai"></a><br>
  Describe a storyboard to Claude Code or another agent: it writes a storyboard file, Snapmark records it while driving the mouse and keyboard, then captions, zooms and exports it. The demo above was made this way.<br>
  Or have the agent write the edit itself (`project.json`) and render clips, images and music with `Snapmark --export`. See [Make videos with an AI agent](docs/ai-video.md).<br>
  With Claude Code, install the skill and describe the video in plain words: `/plugin install snapmark --marketplace kimmin1kk/snapmark` (Claude Code 2.1.275 or later; older: `/plugin marketplace add kimmin1kk/snapmark`, then `/plugin install snapmark@snapmark`). It plans the scenes with you, records them, edits and reviews the frames before handing the video over. Web pages are recorded in a background browser, so you can keep using your Mac.

- **Nothing leaves your Mac.** <a id="privacy"></a><br>
  No analytics, no account, and nothing is uploaded. Auto captions run on-device; the first time you use a language, macOS downloads its speech model.<br>
  Permissions: screen recording, the microphone if you record your voice, the camera if you record yourself, and speech recognition for auto captions, and Accessibility only for auto scroll in scrolling capture or button names in step guides.

<br>

## Keys

The global shortcuts <kbd>⌥</kbd> <kbd>A</kbd>, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd> and <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd> can be changed from **Change Shortcuts…** in the menu bar menu, for example when another capture app already uses <kbd>⌥</kbd> <kbd>A</kbd>.

<div align="center">

| | Capture | | Draw | | Finish |
|:--:|:--|:--:|:--|:--:|:--|
| <kbd>⌥</kbd> <kbd>A</kbd> | Start | <kbd>R</kbd> | Rectangle | <kbd>↩</kbd> | Copy |
| click | Window under cursor | <kbd>O</kbd> | Ellipse | <kbd>⌘</kbd> <kbd>C</kbd> | Copy |
| drag | Area | <kbd>A</kbd> | Arrow | double-click | Copy |
| drag inside | Move selection | <kbd>L</kbd> | Line | <kbd>⌘</kbd> <kbd>S</kbd> | Save PNG |
| <kbd>⇧</kbd> | Square / 45° | <kbd>M</kbd> | Mosaic | <kbd>⌘</kbd> <kbd>Z</kbd> | Undo |
| <kbd>S</kbd> | Scrolling capture | | | | |
| edge dots | Resize selection | <kbd>P</kbd> | Pen (freehand) | <kbd>⌘</kbd> <kbd>P</kbd> | Pin to screen |
| | | <kbd>V</kbd> | Select (no tool) | | |
| | | <kbd>⌫</kbd> | Delete the selected shape | | |
| | | <kbd>T</kbd> | Text (click a text to edit it) | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>Z</kbd> | Redo |
| | | <kbd>1</kbd>–<kbd>6</kbd> | Preset color (right-click a swatch to change it) | <kbd>Esc</kbd> | Cancel |
| | | <kbd>C</kbd> | Color panel | | |
| | | <kbd>[</kbd> <kbd>]</kbd> | Size / strength | right-click | Cancel (outside the swatches) |

</div>

Press a tool key again (or <kbd>V</kbd>) to put the tool down. With no tool, click a shape you drew to select it: drag to move it, change its color or size from the toolbar, number keys, <kbd>[</kbd> <kbd>]</kbd> or scrolling, and press <kbd>⌫</kbd> to delete it. Dragging elsewhere inside the selection moves the selection. Undo covers all of these.<br>
Rectangles, ellipses and mosaics don't need the tool put down: one you just drew stays selected with eight handles to resize it, and with the same tool still on, dragging inside one moves it instead of drawing a new one.

<div align="center">

| Recording | | Editor | |
|:--:|:--|:--:|:--|
| <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd> | Choose what to record / stop | <kbd>Space</kbd> | Play / pause |
| <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd> | Pause / resume recording | | |
| click | Window under cursor | <kbd>S</kbd> | Split at playhead |
| drag | Area | <kbd>Z</kbd> | Add zoom at playhead |
| click empty space | Whole screen | <kbd>Esc</kbd> | Cancel | <kbd>T</kbd> | Add text at playhead |
| | | <kbd>M</kbd> | Add mosaic at playhead |
| | | <kbd>⌘</kbd> <kbd>C</kbd> / <kbd>⌘</kbd> <kbd>X</kbd> / <kbd>⌘</kbd> <kbd>V</kbd> | Copy / cut / paste at playhead |
| | | <kbd>⌘</kbd> <kbd>D</kbd> | Duplicate right after |
| | | <kbd>⌫</kbd> | Delete the selected item (or library media) |
| | | <kbd>←</kbd> <kbd>→</kbd> | One frame (hold <kbd>⇧</kbd> for one second) |
| | | <kbd>⌘</kbd> <kbd>I</kbd> | Import media |
| | | <kbd>⌘</kbd> <kbd>+</kbd> / <kbd>⌘</kbd> <kbd>−</kbd> | Zoom the timeline (also pinch or ⌘ + scroll) |
| | | <kbd>Esc</kbd> | Clear the selection |
| | | <kbd>⌘</kbd> <kbd>Z</kbd> / <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>Z</kbd> | Undo / redo |
| | | <kbd>⌘</kbd> <kbd>E</kbd> | Export |

</div>

Shortcuts are read by key position, so they work with any input source (for example Korean).

<br>

## Vibe coded

> [!NOTE]
> **Snapmark is vibe coded.** Almost all of the code was written by an AI coding agent ([Claude Code](https://claude.com/claude-code)).<br>
> A human set the direction, used it every day and pointed out what felt wrong.<br>
> Geometry and image compositing are tested automatically; the on-screen interaction is checked by hand only.<br>
> If something breaks, please [open an issue](https://github.com/kimmin1kk/snapmark/issues).

<br>

## Troubleshooting

- **<kbd>⌥</kbd> <kbd>A</kbd>, <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>R</kbd> or <kbd>⌥</kbd> <kbd>⇧</kbd> <kbd>P</kbd> does nothing.** Another app (iShot, for example) already owns the shortcut. Quit it or change its shortcut, then choose **Register Shortcuts Again** from the Snapmark menu.
- **Where are my recordings?** Each recording is a folder in `~/Movies/Snapmark` (change it under **Save Location** in the menu; existing recordings stay where they are) with the raw `recording.mov` (screen and system audio), `mic.m4a` (your microphone, when it was on), `camera.mov` (your camera, when it was on), `cursor.json` (cursor and clicks) and `project.json` (your edits). Exports land next to them. Reopen one from **Recent Videos** or **Open Video to Edit…** in the menu. To edit without recording, choose **New Video Edit…** and bring in your own clips.
- **Screen recording is on in System Settings, but capture still fails.** The app was rebuilt with a different signature, and macOS keeps the permission tied to the old build. Run `scripts/setup-signing.sh` once so every build is signed with the same local certificate, rebuild, then run `tccutil reset ScreenCapture dev.snapmark.app`, reopen Snapmark and allow it again.
- **Start at login.** Toggle **Open at Login** in the Snapmark menu.

<br>

## Roadmap

What changed in each release: [CHANGELOG.md](CHANGELOG.md).

- [x] Window and area capture, window isolation
- [x] Rectangle, ellipse, arrow, line, pen, mosaic, text
- [x] Adjustable mosaic strength, stroke width and text size
- [x] Resize handles on the selection
- [x] Edit text again, choose its font
- [x] Editable preset colors
- [x] Choose where screenshots and recordings are saved
- [x] Select, move, recolor, resize and delete annotations
- [x] Custom global shortcuts
- [x] Recent captures history
- [x] Pin a capture to the screen
- [x] Scrolling capture
- [x] English and Korean UI (follows the system, or pick one under **Language** in the menu)
- [x] Screen recording with system audio and microphone
- [x] Editor: split, delete, trim, per-clip speed, undo
- [x] Auto zoom on clicks with cursor follow, manual zooms
- [x] Backgrounds, padding, rounded corners, shadow
- [x] MP4 (H.264 / HEVC) and GIF export
- [x] Media library, multitrack timeline (video, zoom, text, audio), reorder and snapping
- [x] Output aspect ratios (16:9, 9:16, 1:1, 4:3)
- [x] Text and captions, fades, per-clip volume, background music
- [x] Recording frame, countdown, pause, stop and discard bar
- [x] Stretch clips to change speed, hover shortcuts, shortcut strip
- [x] Mosaic and blur regions, copy / paste / duplicate
- [x] Frame-level timeline zoom, scrubbing, snapping guides, drag text on the preview
- [x] Crossfade transitions between clips
- [x] Click highlight (ripple)
- [x] Redrawn cursor: size, smoothing, hide
- [x] Auto captions from speech (on-device)
- [x] Separate mic and system audio volume
- [x] Caption style presets, text outline
- [x] Export presets (YouTube, Shorts, messengers, GIF)
- [x] Webcam overlay
- [x] Keep the screen awake while recording, pause when it locks
- [x] Export the edit to Final Cut, Premiere and DaVinci (FCPXML)
- [x] Text box opacity and pixel mosaic as the default in the editor
- [x] Music layers you switch on and off by scene
- [x] Fit clip speed to a narration track
- [x] Step guide export: a screenshot for each click while recording, with the spot marked and a caption, saved as Markdown or PDF (what Windows Steps Recorder did, now that it's going away)
- [ ] Apple notarization (once [sponsorships](https://github.com/sponsors/kimmin1kk) cover the $99/year Apple Developer Program): no more first-launch warning or permission prompts after updates

The video features take ideas from [Cap](https://github.com/CapSoftware/Cap). Cap is mostly AGPLv3, so Snapmark uses none of its code.

<br>

## Requirements

- Screenshots: macOS 14 Sonoma or later. Recording and the video editor: macOS 26 or later (they use the current AVFoundation composition APIs; the older ones are deprecated as of the macOS 27 SDK).
- Windows and Linux are not supported, and there are no plans to support them.
- English and Korean UI. It follows the system language; choose one under **언어 / Language** in the menu bar menu. Shortcuts work the same in any input source.
- Apple Silicon and Intel Macs (release builds are universal).
- To build from source: Xcode 26 or later. Last checked on 2026-12-04 with Xcode 27.2, Swift 6.4.2 and macOS 27.2; releases are built on GitHub's macOS 26 runner.

## Development

Releases are automatic: push a tag like `v0.4.1` and [the release workflow](.github/workflows/release.yml) tests, builds a universal app, and publishes the zip. With a `TAP_TOKEN` secret it also bumps the cask in [kimmin1kk/homebrew-tap](https://github.com/kimmin1kk/homebrew-tap).

```sh
swift test                     # core tests: geometry, cropping, tools, timeline, zoom, frame compositing
swift build                    # debug build
.build/debug/Snapmark --render-check <recording folder>   # run the editor's compositing and export (MP4 + GIF) without the UI
.build/debug/Snapmark --open <recording folder>           # launch straight into the editor for that folder
Snapmark --storyboard scripts/demo-storyboard.json         # record, drive, caption and export the README demo from a storyboard
Snapmark --export <project folder> --preset youtube         # render a project.json without the UI (see docs/ai-video.md)
Snapmark --handoff <project folder> [--out <folder>]         # files and timelines for Final Cut, Premiere, DaVinci
Snapmark --step-guide <project folder> [--out <folder>]      # PDF and Markdown with a marked screenshot per click
Snapmark --list-windows [--app <bundle id>] [--json]          # windows on screen: id, app, pid, frame, title
Snapmark --capture --window <id> --out shot.png              # one still, no mouse or keys (also --app, --pid, --title, --region x,y,w,h)
Snapmark --captions <project folder> --lang en-US           # transcribe speech into auto captions in project.json
swift scripts/make-icon.swift  # regenerate the app icon
swift scripts/make-brand.swift # regenerate the README wordmark
```

```
Sources/SnapmarkCore/   pure logic, tested without a screen
  Geometry.swift          coordinates, window hit-testing, Shift constraints
  Annotation.swift        tools, colors, size levels, annotation model
  Renderer.swift          drawing, mosaic, window compositing, export
  CaptureRequest.swift    options of --capture and --list-windows
  Video/VideoProject.swift  edit model: media, clips, audio, text, zooms, look, aspect ratio (opens v0.3 projects)
  Video/Timeline.swift      split, delete, trim, reorder, speed, audio and text placement, time mapping
  Video/Zoom.swift          auto zoom from clicks, easing, cursor follow
  Video/FrameCompositor.swift  one frame: clip or image, transitions, zoom, fades, background, corners, shadow, text
Sources/Snapmark/       the menu bar app
  AppDelegate.swift       menu, ⌥A, ⌥⇧R, permissions, recording state
  HotKey.swift            global shortcuts
  KeyMap.swift            shortcuts by key position (works in any input source)
  Capture.swift           ScreenCaptureKit display and window capture
  CaptureCommand.swift    --capture and --list-windows for scripts and agents
  Overlay.swift           per-display overlay panels and the capture session
  OverlayView.swift       selection, drawing, toolbar, text input
  ColorMemory.swift       color panel conversion, remembered color, sizes and palette
  Fonts.swift             text font list and remembered font
  Language.swift          English / Korean UI strings and the language setting
  SaveLocation.swift      screenshot and recording folders (default or chosen)
  Output.swift            clipboard and PNG
  Video/ScreenRecorder.swift   ScreenCaptureKit recording, pause as file segments joined on stop
  Video/CursorTracker.swift    cursor and clicks while recording
  Video/CompositionBuilder.swift  media → AVComposition, custom compositor (any canvas size), audio mix
  Video/Exporter.swift         MP4 and GIF
  Video/EditorModel.swift      editor state, undo, autosave, preview rebuilds
  Video/EditorView.swift       editor layout, player, transport (SwiftUI)
  Video/EditorControls.swift   hover buttons with shortcut bubbles, key caps, shortcut strip
  Video/LibraryView.swift      media library, import, drag to timeline
  Video/TimelineView.swift     multitrack timeline, trimming, reordering, snapping
  Video/InspectorView.swift    clip, text, audio, zoom and project settings, export
  Video/EditorWindow.swift     editor window and keys
  Video/BlurRegionEditor.swift  drag and resize mosaic regions on the preview
  Video/TextOverlayEditor.swift drag text on the preview, center snapping
  Video/StoryboardRunner.swift  plays a JSON storyboard (mouse, keys, captions) while recording, then exports
  Video/ProjectExport.swift     --export: renders a project.json folder without the UI
  Video/StepGuideExport.swift   step guide: a marked screenshot per click, guide.md, guide.pdf
  Video/RecordingIndicator.swift  recording frame, countdown, pause, stop and discard bar
```

<br>

<div align="center">

Workflow inspired by iShot · video features inspired by [Cap](https://github.com/CapSoftware/Cap)

[MIT](LICENSE) © 2026 kimmin1kk

</div>
