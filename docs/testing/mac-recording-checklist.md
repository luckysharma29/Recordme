# Mac recording: on-device test checklist

Run on a real Mac (CI can only compile). Tick each item and note the macOS version.

## Setup
1. `brew install xcodegen && xcodegen generate && open Recordme.xcodeproj`
2. Select the **RecordmeMac** scheme, set your team under Signing & Capabilities, Run.
3. A waveform icon appears in the menu bar (no Dock icon).

## Checks

| # | Step | Expected | Req |
| --- | --- | --- | --- |
| 1 | Click the menu bar icon on first launch | Consent notice; recording blocked until "I understand" | REQ-PRV-003 |
| 2 | Start recording with "All system audio + mic" | macOS asks for Microphone, then System Audio Recording access | REQ-PRV-001 |
| 3 | Play a YouTube video and talk | Both meters move; menu bar shows red dot and timer | REQ-CAP-001, 005 |
| 4 | Pause 10 s, resume, stop | Timer freezes while paused; Library shows one recording, status "Awaiting transcript" | REQ-CAP-006 |
| 5 | Library > right click > Play mic / Play remote | Mic track has only your voice; remote track has only the video | REQ-CAP-001 |
| 6 | Join a Teams test call, pick "Microsoft Teams + mic" | Remote track has only Teams audio, no Spotify or notifications | REQ-CAP-002 |
| 7 | Same with Zoom, and with Google Meet in Chrome ("Browser") | As above | REQ-CAP-002 |
| 8 | Pick "Microsoft Teams + mic" while Teams is closed | Clear "Teams is not running" message, no empty recording | REQ-CAP-002 |
| 9 | During a recording, `kill -9` the app, relaunch | Recording appears, saved up to the last 10 s, note in session.json | REQ-CAP-003, NFR-04 |
| 10 | Connect AirPods mid-recording | Mic keeps recording on the new input | REQ-CAP-009 |
| 11 | Record 60 min, check Activity Monitor | CPU under 10% of one core | NFR-01 |
| 12 | Check `~/Library/Application Support/Recordme/recordings/<id>/` | `mic.m4a`, `system.m4a`, `session.json`, no `chunks/` left | NFR-05 |
