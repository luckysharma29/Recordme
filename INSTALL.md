# Installing Recordme on your Mac

## Option A: download the built app (no Xcode needed)

1. Download the latest test build: **https://github.com/luckysharma29/Recordme/releases/download/beta-latest/Recordme.dmg** (release page: https://github.com/luckysharma29/Recordme/releases/tag/beta-latest). It is rebuilt automatically on every push, so this link always gives the newest build.
2. Open `Recordme.dmg` and drag **Recordme** onto **Applications**.
3. The build is ad-hoc signed (no paid Apple Developer ID yet), so macOS blocks the first launch. Do one of these:
   * Open Terminal and run:
     ```bash
     xattr -dr com.apple.quarantine /Applications/Recordme.app
     open /Applications/Recordme.app
     ```
   * Or double click Recordme, dismiss the warning, then go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.
4. A waveform icon appears in the menu bar (there is no Dock icon). Click it, accept the recording notice, and start a recording.
5. On the first recording macOS asks for **Microphone** and **System Audio Recording** access. Allow both.

Requirements: macOS 14.4 or later. Apple's on-device transcription needs macOS 26; on older versions Recordme uses Whisper, which downloads its model (about 1.6 GB) on first use.

### Updating

Download the newer DMG and replace the app in Applications. Because each build has a new ad-hoc signature, macOS may ask for Microphone and System Audio Recording access again. Your recordings live in `~/Library/Application Support/Recordme` and are kept.

## Sharing with teammates

Send them the download link above and this page. No GitHub account is needed while the repository is public. Ask testers to work through `docs/testing/mac-recording-checklist.md` and `docs/testing/transcription-checklist.md` and report issues on GitHub with their macOS version and Mac model (Apple Silicon or Intel).

## Option B: build it yourself with Xcode

```bash
brew install xcodegen
xcodegen generate
open Recordme.xcodeproj
```

Select the **RecordmeMac** scheme, set your team under Signing & Capabilities, then Product > Archive (or just Run).

## Later: a properly signed build

With an Apple Developer ID ($99 per year) the CI can sign and notarize the DMG so it opens with no warnings (task T-05-08).
