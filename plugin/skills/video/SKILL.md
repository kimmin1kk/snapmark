---
name: video
description: Make a video with the Snapmark macOS app from a storyboard the user describes in plain words. Use when the user asks to record a screen demo, tutorial, product walkthrough or feature tour, to turn a script or storyboard into a video, or to assemble existing clips, images, narration and music into an edited video with captions, zooms, mosaic, background, music layers or 9:16 export.
---

# Make a video with Snapmark

Snapmark records the screen while it drives the mouse and keyboard from a storyboard file, and renders an edit written as `project.json`. You plan, write those files, run Snapmark, review the frames, and iterate with the user.

- Full reference (every field and action): [reference.md](reference.md). Read it before writing a storyboard or a `project.json`.
- A working storyboard: [examples/demo-storyboard.json](examples/demo-storyboard.json).
- Talk to the user in their language. Keep captions in the language they ask for.

## 0. Check the setup

```sh
ls /Applications/Snapmark.app ~/Applications/Snapmark.app 2>/dev/null
sw_vers -productVersion
```

- Needs macOS 26 or later for recording and editing. If Snapmark is missing, offer `brew install --cask kimmin1kk/tap/snapmark`; installing is the user's decision.
- Binary: `<app>/Contents/MacOS/Snapmark`. Below it is written `Snapmark`.
- Snapmark records and edits; it does not generate footage. For scenes that don't exist on screen (live action, animation), say so and offer to assemble clips once the user has them.

## 1. Turn the request into a scene table, and get it approved

Before touching the screen, write a short table and wait for the user's go-ahead:

| # | Scene | What is on screen | Caption / narration | Length |
|---|---|---|---|---|

Then ask only what you can't decide yourself:
- Target length, aspect (16:9, 9:16 for Shorts, 1:1) and caption language.
- Which app, page or account to show. Anything that needs signing in, a real account or private data is set up by the user or in a step with `"record": false`.
- Narration: none, the user records it (one file per scene), or a temporary voice from macOS `say` for timing (`say -v '?'` lists voices; `say -o s1.aiff "text"`).
- Music: a file the user owns, or none. Never download music without a clear license.

## 2. Record each scene (storyboard)

1. Warn the user before every run: Snapmark will move the mouse and press keys; they should turn on Do Not Disturb, close private windows near the area, and not touch the Mac until it ends. Get an explicit go.
2. `pkill -x Snapmark` first (two copies fight over global shortcuts). Reopen it at the end: `open -a Snapmark`.
3. Get real coordinates from a screenshot (`screencapture -x shot.png`, then divide Retina pixels by 2) or `"dryRun": true`. Never guess coordinates.
4. One storyboard per scene or per take is easier to fix than one long one. Use `"export": false` for takes you will stitch later, `"record": false` for sign-in and setup.
5. Rules that prevent most failures:
   - `paste` for anything that is not plain ASCII (Korean, emoji); `type` only for ASCII.
   - `resign` after editing a field, before shortcuts.
   - `scroll` for web pages (works whatever app is in front); `keys` only reach apps in `allowKeysTo`.
   - `open` the app at the start of its scene; `wait` after page loads; `speed` on waits and countdowns.
6. Run `Snapmark --storyboard board.json` and wait for `exported …` (or the recording folder when `export` is false). If it stops asking for Accessibility or Screen Recording permission, tell the user exactly where to turn it on (System Settings → Privacy & Security) and run again.

## 3. Edit (project.json)

Recording folders are in `~/Movies/Snapmark/<name>/` with a `project.json`. To combine takes, write a new folder with one `project.json` that lists the recordings as assets (rules and example in the reference, section B):

- Cut each take to what the scene needs (`clips[].start/end`), speed up waits (`speed`).
- Captions as `texts[]`; big callouts with `boxed` and `boxOpacity` about 0.95 over bright pages.
- Hide private content with `blurs[]` (only `at` and `rect` needed; pixel mosaic by default). Rects are fractions of the video content and follow zooms.
- Zooms on what matters (`zooms[]`, media time).
- Narration: one audio clip per scene at the scene's start. Make each scene as long as its narration: set `speed` = scene source length ÷ (narration length + 0.5 s), or tell the user to press **Fit** on the narration clip in the editor.
- Music: `audioClips[]` with `loopLength` to fill the video, and `levels` to bring layers in and out by scene (several loops of one song at `at: 0`, switched at scene times). Keep music around 0.2 volume under a voice.
- Presenter camera: recordings made with **Record Camera Too** have `cameraPath`; place it with the top-level `camera` (corner, size, circle or rounded). Storyboard runs never film the camera, so ask the user to record talking-head takes themselves.
- Captions from the voice: `Snapmark --captions <folder> --lang ko-KR` after the cuts are final.

Render: `Snapmark --export <folder> --preset youtube` (or `shorts`, `messenger`, `gif`; or `--format mp4 --resolution 1080p`). For another editor: `Snapmark --handoff <folder>`.

## 4. Review before showing anything

```sh
ffmpeg -i export.mp4 -vf "fps=1/3,scale=480:-1,tile=4x3" sheet.png   # contact sheet
ffmpeg -ss 12 -i export.mp4 -frames:v 1 f12.png                        # one frame
```

Look at the frames yourself: captions match the screen, clicks and typing landed, scenes are in order, and **nothing private is visible** (names, emails, tokens, other windows, notifications, browser profile icons). Mask or reshoot before handing it over.

## 5. Hand over and iterate

- Give the user the file path, the length, and anything you could not do.
- They can fine-tune in Snapmark's editor: menu bar → Open Video to Edit…, pick the folder.
- When they ask for changes, never overwrite a version they have seen: keep `versions/v1`, `v2`… next to it.
- Clean up recording folders that your failed runs left in `~/Movies/Snapmark` (check names and contents first; never delete what you did not create).

## Never

- Run a storyboard without the user's go-ahead for that run.
- Send keys to apps not in `allowKeysTo`, or work around that check.
- Publish or upload a video; that is the user's call after they have watched it.
- Leave Snapmark closed or the clipboard changed (the runner restores the clipboard; check Snapmark is running again).
