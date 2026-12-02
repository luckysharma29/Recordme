# Recordme Implementation Plan

Each task lists the requirements it satisfies. A task is done when its acceptance tests pass and the requirement row is ticked.

## Milestone 0: Foundations (week 1)

| ID | Task | Traces to | Status |
| --- | --- | --- | --- |
| T-00-01 | Repo, specs, ADRs, XcodeGen project, Swift package skeleton | all | Done |
| T-00-02 | Core domain model (`Recording`, `Track`, `Segment`, `Word`, `Speaker`) | REQ-TRN-003 | Done (scaffold) |
| T-00-03 | Exporters TXT/MD/SRT/VTT/JSON + tests | REQ-EXP-001 | Done (scaffold) |
| T-00-04 | CI: GitHub Actions `swift test` (core done), `xcodebuild` app builds (todo) | NFR-10 | In progress |

## Milestone 1: macOS MVP capture (weeks 2 to 3)

| ID | Task | Traces to | Status |
| --- | --- | --- | --- |
| T-01-01 | `MicSource` with AVAudioEngine | REQ-CAP-001 | Built, needs on-device test |
| T-01-02 | `CoreAudioTapSource` (process taps, per-app scope) | REQ-CAP-001, 002 | Built, needs on-device test |
| T-01-03 | `ScreenCaptureKitSource` fallback | REQ-CAP-001 | Built, needs on-device test |
| T-01-04 | `ChunkedAudioWriter` + manifest + `RecoveryService` | REQ-CAP-003, NFR-04 | Built, needs on-device test |
| T-01-05 | `RecordingSession` state machine with pause/resume | REQ-CAP-006 | Built, needs on-device test |
| T-01-06 | Menu bar UI with indicator and levels | REQ-CAP-005 | Built, needs on-device test |
| T-01-07 | Permission onboarding + first-run consent notice | REQ-PRV-001, 003 | Built, needs on-device test |

## Milestone 2: Transcription MVP (weeks 3 to 4)

| ID | Task | Traces to | Status |
| --- | --- | --- | --- |
| T-02-01 | `TranscriptionEngine` protocol + `SpeechAnalyzerEngine` | REQ-TRN-001, 002, 005 | Built, needs on-device test |
| T-02-02 | `WhisperKitEngine` fallback with model download | REQ-TRN-001, NFR-07 | Built, needs on-device test. Download integrity relies on Hugging Face hub hashes; own SHA-256 pinning is backlog |
| T-02-03 | Per-track transcription, Me/Remote attribution, merger, echo suppression, silence gate | REQ-TRN-003, 004 | Built, unit tested |
| T-02-04 | Persistent queue (derived from manifests) + re-transcribe | REQ-TRN-009 | Built, unit tested |
| T-02-05 | Transcript window with search, copy and export | REQ-EXP-001, REQ-LIB-003 (partial) | Built |
| T-QA-01 | WER harness (`recordme-wer`) | NFR-03 | Harness built; benchmark audio set still to be recorded |

## Milestone 2b: Claude integration

| ID | Task | Traces to | Status |
| --- | --- | --- | --- |
| T-2B-01 | Read-only MCP server (`RecordmeMCP`, `recordme-mcp`) with list, get and search tools | REQ-INT-001, 002 | Built, unit tested |
| T-2B-02 | Bundle server in the app; Settings > Claude connect/disconnect for Claude Desktop, Claude Code command | REQ-INT-003, 004 | Built, needs on-device test |

## Milestone 3: Library (weeks 4 to 5)

| ID | Task | Traces to | Status |
| --- | --- | --- | --- |
| T-03-01 | Search across all transcripts (in-memory index shared with the MCP server; SQLite FTS5 deferred, see design 4.3) | REQ-LIB-001, 003 | Built, unit tested |
| T-03-02 | Transcript window with synced player: play/pause, scrubber, skip, speed, follow, click a line to play | REQ-LIB-002 | Built, needs on-device test |
| T-03-03 | Speaker rename, recording rename, delete with confirmation | REQ-TRN-010, REQ-LIB-005 | Built, needs on-device test |
| T-03-04 | Audio export (combined or per track), Share menu, drag a row out as Markdown | REQ-EXP-002, 003 | Built, needs on-device test |
| T-03-05 | Measure NFR-01/02/03/04 on real Macs | NFR-01..04 | Needs testers |
| T-03-06 | Auto-export to a synced folder (OneDrive/SharePoint, iCloud Drive, Dropbox) with stable tagged names and backfill | REQ-EXP-004 | Built, needs on-device test |

**MVP release gate (macOS):** M1 to M3 complete, NFR-01/02/03/04 measured and met.

## Milestone 4: iOS app (weeks 6 to 8)

| ID | Task | Traces to |
| --- | --- | --- |
| T-04-01 | iOS recorder, background audio, interruptions | REQ-CAP-004, C-4 |
| T-04-02 | Live Activity + stop App Intent | REQ-CAP-005 |
| T-04-03 | Import via Share extension / Files | REQ-CAP-010 |
| T-04-04 | iOS library, player, export (shared views) | REQ-LIB-*, REQ-EXP-* |
| T-04-05 | Battery and performance tuning | NFR-06 |

## Milestone 5: v1.0 (weeks 9 to 12)

| ID | Task | Traces to |
| --- | --- | --- |
| T-05-01 | `MeetingDetector` + auto start/stop | REQ-CAP-007, 008 |
| T-05-02 | Device change handling | REQ-CAP-009 |
| T-05-03 | Live transcript + final pass | REQ-TRN-006, 007 |
| T-05-04 | On-device diarisation | REQ-TRN-008 |
| T-05-05 | CloudKit sync + deferred transcription on Mac | REQ-SYN-001, 002 |
| T-05-06 | Auto-title from calendar | REQ-LIB-004 |
| T-05-07 | App lock, data protection, consent message | REQ-PRV-004, 005, 006 |
| T-05-08 | Notarised DMG + Sparkle, TestFlight | NFR-09 |

## Backlog (Could)

REQ-CAP-011 (ReplayKit spike), REQ-CAP-012, REQ-TRN-011, REQ-TRN-012, REQ-LIB-006, REQ-SYN-003 (S3 backup), REQ-PRV-007.
