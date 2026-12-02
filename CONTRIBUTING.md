# Contributing to Recordme

Thanks for helping. Recordme is a small, focused project, so a few ground rules keep it that way.

## Principles first

Read [specs/00-constitution.md](specs/00-constitution.md). In short: raw transcripts only, everything on-device, never lose a recording, consent is a feature. Pull requests that add AI summarisation, cloud upload by default or meeting bots will be declined.

## Good ways to help

* **Test on your Mac** using [docs/testing/](docs/testing) and open an issue with your macOS version, Mac model and what you saw.
* **Report bugs** with the bug report template. For transcription problems, say which engine and language were used (shown in the transcript window subtitle).
* **Pick up a task** from [specs/03-tasks.md](specs/03-tasks.md). Comment on or open an issue first so work is not duplicated.

## Spec-driven workflow

1. Behaviour changes start with a requirement in `specs/01-requirements.md` (new or amended `REQ-` ID).
2. Design changes go in `specs/02-design.md` or a new ADR in `docs/adr/`.
3. Code and tests reference the requirement ID, for example `// REQ-CAP-003` or `test_REQ_EXP_001_...`.

Small fixes do not need a spec change.

## Development setup

```bash
brew install xcodegen
xcodegen generate
open Recordme.xcodeproj
swift test
```

* Swift + SwiftUI, Apple frameworks first. Add a dependency only when it saves substantial work, and explain why in the PR.
* Logic that does not need Apple-only frameworks belongs in `Sources/RecordmeCore` with unit tests.
* Never block the real-time audio thread: copy buffers and hand them to a queue.
* CI must pass: core tests and the macOS app build.

## Releasing (maintainers)

Add a `## x.y.z (date)` entry at the top of `CHANGELOG.md` and merge to the default branch. The packaging workflow builds the app with that version and publishes release `vx.y.z` with the DMG. Every push also refreshes the rolling `beta-latest` pre-release.

## Pull requests

* One topic per PR, with a clear description and the requirement IDs it touches.
* Include test results from a real Mac for capture or transcription changes.
* By contributing you agree your work is licensed under the [MIT License](LICENSE).
