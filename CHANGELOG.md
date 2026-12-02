# Changelog

All notable changes are listed here. Versions follow [Semantic Versioning](https://semver.org).

## Unreleased

* Claude integration: bundled read-only MCP server (`list_recordings`, `get_transcript`, `search_transcripts`) with one-click Connect to Claude Desktop and a Claude Code setup command (ADR 0006)
* Main window with recording controls and Dock icon; always-visible transcript status with Open, Retry or progress

## 0.1.0 (2026-12-02)

First public release for macOS.

* Record Teams, Zoom, Google Meet (browser) or all system audio plus your microphone, as separate tracks
* Microphone-only mode for in-person meetings
* Crash-safe recording in 10 second chunks with automatic recovery
* On-device transcription: Apple SpeechAnalyzer on macOS 26, WhisperKit (Large v3 Turbo or Small) elsewhere
* Me / Remote speaker labels, echo suppression, silence gate
* Library window with transcript status, transcript viewer with search, export to TXT, Markdown, SRT, WebVTT, JSON
* Consent notice and copyable consent message
