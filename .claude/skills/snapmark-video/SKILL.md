---
name: snapmark-video
description: Make a video with Snapmark from a storyboard or a script the user describes. Use when the user asks to record a screen demo, tutorial or feature walkthrough (storyboard recording), or to assemble existing clips, images and music into an edited video with captions, zooms, mosaic, background or 9:16 export (timeline as data). Also use for reshooting the README demo.
---

# Snapmark video

Full reference: `docs/ai-video.md` (Korean: `docs/ai-video.ko.md`). Read it before writing a storyboard or a project.json.

## Pick the workflow

- **Screen demo** (clicking through an app) → storyboard JSON → `Snapmark --storyboard board.json`
- **Edit of existing files** (clips, images, music) → `project.json` → `Snapmark --export <folder> --format mp4 --resolution 1080p`
- **Footage that does not exist yet** → Snapmark cannot generate it. Say so, and offer to assemble clips once they exist.

Binary: `/Applications/Snapmark.app/Contents/MacOS/Snapmark` (Homebrew) or `~/Applications/Snapmark.app/...`. Needs macOS 26.

## Storyboard recording: steps

1. Tell the user what will happen and get a go-ahead: Snapmark will move their mouse and press keys for about a minute. Ask them to turn on Do Not Disturb, close private windows near the area, and not touch the Mac.
2. `pkill -x Snapmark` (two copies fight over the global shortcuts). Reopen Snapmark at the end: `open /Applications/Snapmark.app`.
3. Get real coordinates: `screencapture -x shot.png` (divide Retina pixels by 2) or `"dryRun": true` with `"stage": true`. Never guess coordinates.
4. Write the storyboard. Use `paste` (not `type`) for non-ASCII text, `resign` after editing a field, `speed` for waits and countdowns, `allowKeysTo` for any app other than Snapmark that must receive keys.
5. Run it and wait for `exported …/demo.mp4`. If it stops asking for Accessibility, ask the user to enable Snapmark in System Settings → Privacy & Security → Accessibility.
6. Review frames with ffmpeg (contact sheet + close-ups). Check captions, clicks, typed text, and that no private content (terminal, other windows, notifications) is visible.
7. Fix and rerun as needed. Delete the recording folders your runs created in `~/Movies/Snapmark` (check names and contents first; never delete folders you did not create).

## Timeline as data: steps

1. Collect the media paths. Leave `duration`/`width`/`height` as 0; Snapmark fills them.
2. Write `project.json` in a new folder, following the rules in the doc (UUID ids, times in seconds, positions as fractions).
3. `Snapmark --export <folder> --format mp4 --resolution 1080p`, then review frames.
4. Tell the user they can open the folder in Snapmark's editor (menu: Open Video to Edit…, or Recent Videos) to fine-tune.

## Never

- Publish a video before reviewing its frames for private content.
- Send keys to apps that are not in `allowKeysTo`, or work around that check.
- Leave the user's Snapmark closed or their clipboard changed (the runner restores the clipboard; verify Snapmark is running again).
