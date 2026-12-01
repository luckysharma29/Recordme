# Transcription: on-device test checklist

| # | Step | Expected | Req |
| --- | --- | --- | --- |
| 1 | macOS 26: record a 2 minute call, stop | Status goes Waiting to transcribe, Transcribing, Transcript ready; first run downloads Apple's speech model | REQ-TRN-001 |
| 2 | Double click the recording | Transcript window: time, Me / Remote, raw text | REQ-TRN-003, 004 |
| 3 | Compare transcript with what was said | No summary, no rewording, fillers kept as the engine heard them | REQ-TRN-002 |
| 4 | Settings > Engine: Whisper, right click > Transcribe again | First run downloads the Whisper model, transcript replaced, engine shown in subtitle | REQ-TRN-009 |
| 5 | Settings > Language: Hindi, transcribe a Hindi clip | Hindi text | REQ-TRN-005 |
| 6 | Record on laptop speakers (no headphones) | Remote speech not duplicated under Me | REQ-TRN-004 |
| 7 | "Microphone only" in-person recording | Speaker shown as Room | REQ-TRN-004 |
| 8 | "All system audio" recording with nothing playing | Remote track skipped, no invented text | REQ-TRN-002 |
| 9 | Quit the app while transcribing, relaunch | Transcription restarts and completes | T-02-04 |
| 10 | Export TXT, MD, SRT, VTT, JSON; open SRT in a video player | Files open and timestamps line up | REQ-EXP-001 |
| 11 | 60 minute recording on an M1 | Transcription finishes in under 6 minutes | NFR-02 |
| 12 | `swift run recordme-wer ref.txt ~/Library/Application\ Support/Recordme/recordings/<id>/transcript.json` | Prints WER; target at most 10% on clean English | NFR-03 |
