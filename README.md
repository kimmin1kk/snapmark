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

[English](README.md) | [한국어](README.ko.md)

**Snapmark** is a menu bar screenshot tool for **macOS only**.<br>
Freeze the screen, take a window or an area, draw on it right where it is, and copy it in one keystroke.<br>
No editor window, no account, no network.

</div>

## Install

```sh
git clone https://github.com/kimmin1kk/snapmark.git
cd snapmark
scripts/setup-signing.sh        # once: a local signing cert so permissions survive rebuilds
scripts/bundle.sh --install     # builds Snapmark.app into ~/Applications and opens it
```

On first launch, allow **Screen & System Audio Recording** in System Settings → Privacy & Security, then reopen Snapmark.

<br>

## What you get

- **Window or area, your call.**<br>
  <kbd>⌥</kbd> <kbd>A</kbd> freezes every display and highlights the window under the cursor.<br>
  Click to take that window only. Windows stacked on top of it are left out.<br>
  Drag to take an area; hold <kbd>⇧</kbd> for a square.

- **Mark it up in place.**<br>
  The toolbar sticks to your selection: rectangle, ellipse, arrow, line, mosaic, text.<br>
  One key per tool, <kbd>1</kbd>–<kbd>6</kbd> for preset colors, <kbd>⇧</kbd> snaps lines to 45° and shapes to squares.<br>
  Need another color? <kbd>C</kbd> opens the macOS color panel right next to the toolbar: wheel, sliders, your saved colors, and an eyedropper for the frozen screen.<br>
  The last color you used is remembered for the next capture.

- **Mosaic you can dial.**<br>
  Pick a tool and a slider attaches to the toolbar: mosaic strength (3–48), stroke width (1–20) or text size (10–72).<br>
  Drag it, or nudge with <kbd>[</kbd> <kbd>]</kbd> and the scroll wheel. Each value is remembered for the next capture.

- **One keystroke out.**<br>
  <kbd>↩</kbd> copies to the clipboard as PNG and TIFF, sized for Retina so it pastes at the size you saw.<br>
  <kbd>⌘</kbd> <kbd>S</kbd> saves a PNG to `~/Pictures/Snapmark`.

- **What you see is what you save.**<br>
  The overlay and the exported image are drawn by the same renderer.<br>
  Cropping, flipping, mosaic and window compositing are covered by tests.

- **Nothing leaves your Mac.** <a id="privacy"></a><br>
  No network code, no analytics, no account.<br>
  The only permission is screen recording.

<br>

## Keys

<div align="center">

| | Capture | | Draw | | Finish |
|:--:|:--|:--:|:--|:--:|:--|
| <kbd>⌥</kbd> <kbd>A</kbd> | Start | <kbd>R</kbd> | Rectangle | <kbd>↩</kbd> | Copy |
| click | Window under cursor | <kbd>O</kbd> | Ellipse | <kbd>⌘</kbd> <kbd>C</kbd> | Copy |
| drag | Area | <kbd>A</kbd> | Arrow | double-click | Copy |
| drag inside | Move selection | <kbd>L</kbd> | Line | <kbd>⌘</kbd> <kbd>S</kbd> | Save PNG |
| <kbd>⇧</kbd> | Square / 45° | <kbd>M</kbd> | Mosaic | <kbd>⌘</kbd> <kbd>Z</kbd> | Undo |
| | | <kbd>T</kbd> | Text | <kbd>⇧</kbd> <kbd>⌘</kbd> <kbd>Z</kbd> | Redo |
| | | <kbd>1</kbd>–<kbd>6</kbd> | Preset color | <kbd>Esc</kbd> | Cancel |
| | | <kbd>C</kbd> | Color panel | | |
| | | <kbd>[</kbd> <kbd>]</kbd> | Size / strength | right-click | Cancel |

</div>

Press a tool key again to put the tool down; with no tool, dragging inside the selection moves it.

<br>

## Vibe coded

> [!NOTE]
> **Snapmark is vibe coded.** Almost all of the code was written by an AI coding agent ([Claude Code](https://claude.com/claude-code)).<br>
> A human set the direction, used it every day and pointed out what felt wrong.<br>
> Geometry and image compositing are tested automatically; the on-screen interaction is checked by hand only.<br>
> If something breaks, please [open an issue](https://github.com/kimmin1kk/snapmark/issues).

<br>

## Troubleshooting

- **<kbd>⌥</kbd> <kbd>A</kbd> does nothing.** Another app (iShot, for example) already owns the shortcut. Quit it or change its shortcut, then choose **⌥A 다시 등록** (register ⌥A again) from the Snapmark menu.
- **Screen recording is on in System Settings, but capture still fails.** The app was rebuilt with a different signature, and macOS keeps the permission tied to the old build. Run `scripts/setup-signing.sh` once so every build is signed with the same local certificate, rebuild, then run `tccutil reset ScreenCapture dev.snapmark.app`, reopen Snapmark and allow it again.
- **Start at login.** Toggle **로그인 시 자동 실행** in the Snapmark menu.

<br>

## Roadmap

- [x] Window and area capture, window isolation
- [x] Rectangle, ellipse, arrow, line, mosaic, text
- [x] Adjustable mosaic strength, stroke width and text size
- [ ] Resize handles on the selection
- [ ] Select, move and delete annotations
- [ ] Settings: shortcut and save folder
- [ ] English UI (menus and tooltips are Korean for now)
- [ ] Screen recording with trim and MP4/GIF export
- [ ] Cap-style polish: auto zoom on clicks, backgrounds, smooth cursor

Screen recording is planned in that order. For now, video is done in [Cap](https://github.com/CapSoftware/Cap).
Cap is mostly AGPLv3, so Snapmark takes ideas from it but none of its code.

<br>

## Requirements

- macOS 14 Sonoma or later. Windows and Linux are not supported, and there are no plans to support them.
- The menus and tooltips are in Korean for now; keyboard shortcuts work the same in any language.
- To build: Xcode 16 or later (Swift 6 toolchain). Last checked on 2026-12-03 with Xcode 27.2, Swift 6.4.2 and macOS 27.2.

## Development

```sh
swift test                     # core tests: geometry, cropping, every tool, window compositing
swift build                    # debug build
swift scripts/make-icon.swift  # regenerate the app icon
swift scripts/make-brand.swift # regenerate the README wordmark
```

```
Sources/SnapmarkCore/   pure logic, tested without a screen
  Geometry.swift          coordinates, window hit-testing, Shift constraints
  Annotation.swift        tools, colors, size levels, annotation model
  Renderer.swift          drawing, mosaic, window compositing, export
Sources/Snapmark/       the menu bar app
  AppDelegate.swift       menu, ⌥A, permissions
  HotKey.swift            global shortcut
  Capture.swift           ScreenCaptureKit display and window capture
  Overlay.swift           per-display overlay panels and the capture session
  OverlayView.swift       selection, drawing, toolbar, text input
  ColorMemory.swift       color panel conversion, remembered color and sizes
  Output.swift            clipboard and PNG
```

<br>

<div align="center">

Workflow inspired by iShot · video plans inspired by [Cap](https://github.com/CapSoftware/Cap)

[MIT](LICENSE) © 2026 kimmin1kk

</div>
