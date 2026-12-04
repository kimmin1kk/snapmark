# Notes for AI agents

- **Making videos with Snapmark** (screen demos from a storyboard, or editing clips by writing `project.json`): read [docs/ai-video.md](docs/ai-video.md). Claude Code also picks this up from the `snapmark-video` skill in `.claude/skills/`.
- **Working on the code:** `swift test` runs the core tests (geometry, rendering, timeline, zoom, frame compositing). `.build/debug/Snapmark --render-check <folder>` exports a project without the UI, `--open <folder>` opens it in the editor. Build the app with `scripts/bundle.sh`.
- UI strings are bilingual: write them as `L("한국어", "English")` (see `Sources/Snapmark/Language.swift`).
- Recording and the video editor need macOS 26; screenshots work on macOS 14. Do not use APIs deprecated in the current SDK.
- **Releasing:** add a `## vX.Y.Z` section to `CHANGELOG.md` (English, then **한국어**) and bump the default in `scripts/bundle.sh`, commit, then push the `vX.Y.Z` tag. The release workflow uses that section as the GitHub release notes, fails before building if it is missing, and updates the Homebrew cask through the `TAP_TOKEN` secret.
