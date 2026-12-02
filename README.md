<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Recordme icon">
</p>

<h1 align="center">Recordme</h1>

<p align="center">
  <b>Private, on-device meeting recorder for macOS that gives you the raw transcript. Nothing else.</b><br>
  Teams, Zoom, Google Meet or in-person. No bots join your call. No cloud. No AI summaries.
</p>

<p align="center">
  <a href="https://github.com/luckysharma29/Recordme/releases/latest/download/Recordme.dmg"><b>Download for Mac</b></a> ·
  <a href="INSTALL.md">Install guide</a> ·
  <a href="CONTRIBUTING.md">Contribute</a> ·
  <a href="specs/01-requirements.md">Specs</a>
</p>

<p align="center">
  <a href="https://github.com/luckysharma29/Recordme/actions/workflows/ci.yml"><img src="https://github.com/luckysharma29/Recordme/actions/workflows/ci.yml/badge.svg" alt="CI"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg" alt="MIT license"></a>
  <img src="https://img.shields.io/badge/macOS-14.4%2B-black.svg" alt="macOS 14.4+">
</p>

## Why Recordme

Most meeting tools upload your audio, add a bot to the call and hand you an AI summary. Recordme does the opposite:

* **Raw transcript only.** What was said, as it was said. No summaries, no action items, no rewriting.
* **Stays on your Mac.** Capture, storage and transcription run locally. Nothing is uploaded.
* **No meeting bot.** It records the audio your Mac already plays and hears, so nobody sees a "Recordme joined" notice.
* **Knows who is who.** Your microphone and the call audio are recorded as separate tracks, so lines are labelled **Me** and **Remote**.

![Recordme on first launch](docs/images/first-launch.jpg)

## Features

| | |
| --- | --- |
| Capture | Any app's audio via Core Audio process taps (Teams, Zoom, browser for Meet), or all system audio, plus your mic. Microphone-only mode for in-person meetings |
| Crash safe | Audio is saved every 10 seconds; an interrupted recording is recovered on next launch |
| Transcription | Apple on-device speech (macOS 26) or Whisper via [WhisperKit](https://github.com/argmaxinc/WhisperKit), 12 languages in Settings, auto language detection with Whisper |
| Accuracy guards | Echo of the remote side on your mic is not duplicated under Me; silent tracks are skipped so no text is invented |
| Library | Search across all transcripts, rename recordings and speakers, re-transcribe with other settings |
| Player | Playback synced to the transcript: the current line is highlighted, click any line to play from it |
| Export | TXT, Markdown, SRT, WebVTT, JSON; audio combined or as separate Me and Remote tracks; Share menu and drag-and-drop |
| Auto-export | Save transcripts to a folder automatically; point it at OneDrive/SharePoint, iCloud Drive or Dropbox to sync ([guide](docs/sync-to-onedrive-sharepoint.md)) |
| Claude integration | Built-in local MCP server: let Claude Desktop or Claude Code list, read and search your transcripts when you ask. Off until you connect it ([guide](docs/claude-integration.md)) |
| Consent | First-run legal notice and a one-click consent message to paste into the meeting chat |

## Install

1. Download **[Recordme.dmg](https://github.com/luckysharma29/Recordme/releases/latest/download/Recordme.dmg)** and drag Recordme to Applications.
2. Builds are not notarized yet, so run once in Terminal:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Recordme.app
   open /Applications/Recordme.app
   ```
3. Allow **Microphone** and **System Audio Recording** on your first recording.

Requires macOS 14.4 or later, Apple Silicon or Intel. Details and troubleshooting: [INSTALL.md](INSTALL.md). Want the newest unreleased build? Use the [beta](https://github.com/luckysharma29/Recordme/releases/tag/beta-latest).

## Use with Claude

Settings > **Claude** > **Connect to Claude**, restart Claude Desktop, then ask things like *"Get my latest Recordme transcript and draft follow-up notes"*. Claude Code works too. Recordme stays raw-transcript-only; Claude just gets read access to the text when you ask. See [docs/claude-integration.md](docs/claude-integration.md).

## Privacy

Audio and transcripts are stored in `~/Library/Application Support/Recordme`. Recordme makes no network requests except a one-time download of the speech model (from Apple, or from Hugging Face for Whisper). There is no telemetry and no account. If you connect Claude, transcript text that Claude requests is sent to your Claude account; audio never is.

**Recording laws differ by place.** Many require every participant's consent. You are responsible for telling people and getting consent where required.

## Status and roadmap

Recordme is early (v0.x). It works for daily use on macOS; expect rough edges.

* **Done:** macOS capture, on-device transcription, synced player, search, export, Claude integration.
* **Next:** performance and accuracy measurements on real Macs, auto-titles from your calendar ([task plan](specs/03-tasks.md)).
* **Later:** iPhone app, auto start when a call begins, speaker diarisation (Speaker 1, 2...), iCloud sync, signed and notarized builds.
* **Not planned:** AI summaries or meeting bots. That is a [design principle](specs/00-constitution.md), not a gap.

iPhone note: iOS does not allow any app to record another app's call audio. The planned iPhone app records in-person meetings and imports iOS call recordings; see [ADR 0004](docs/adr/0004-ios-call-capture-strategy.md).

## Build from source

```bash
brew install xcodegen
xcodegen generate
open Recordme.xcodeproj   # run the RecordmeMac scheme
swift test                # core unit tests
```

Xcode 26 or later. The project is spec-driven: requirements, design and decisions live in [`specs/`](specs) and [`docs/adr/`](docs/adr).

| Path | Purpose |
| --- | --- |
| `Sources/RecordmeCore` | Platform-neutral Swift package: models, transcript building, storage, export |
| `Apps/macOS` | SwiftUI app: capture, transcription engines, UI |
| `specs/` | Constitution, requirements (EARS), design, task plan |
| `docs/adr/` | Architecture decision records |
| `docs/testing/` | On-device test checklists |

## Contributing

Bug reports, test results on different Macs and pull requests are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md). Please follow the [Code of Conduct](CODE_OF_CONDUCT.md) and report security issues privately as described in [SECURITY.md](SECURITY.md).

## Maintainer

Maintained by Lucky ([lucky@cloud202.com](mailto:lucky@cloud202.com)).

## License

[MIT](LICENSE). Third-party components are listed in [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md).
