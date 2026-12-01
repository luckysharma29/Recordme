import XCTest
@testable import RecordmeCore

final class WordErrorRateTests: XCTestCase {
    func test_NFR_03_identicalIsZero() {
        XCTAssertEqual(WordErrorRate.compute(reference: "Hello, World!", hypothesis: "hello world").value, 0)
    }

    func test_NFR_03_operationMix() {
        let w = WordErrorRate.compute(reference: "the cat sat on the mat", hypothesis: "the cat sit on mat today")
        XCTAssertEqual(w.referenceWords, 6)
        XCTAssertEqual(w.errors, 3) // sat->sit, delete "the", insert "today"
        XCTAssertEqual(w.value, 0.5, accuracy: 1e-9)
    }

    func test_emptyInputs() {
        XCTAssertEqual(WordErrorRate.compute(reference: "", hypothesis: "").value, 0)
        XCTAssertEqual(WordErrorRate.compute(reference: "a b", hypothesis: "").deletions, 2)
        XCTAssertEqual(WordErrorRate.compute(reference: "", hypothesis: "x").insertions, 1)
    }

    func test_normalizerKeepsApostrophes() {
        XCTAssertEqual(TextNormalizer.words("Don't stop...now!"), ["don't", "stop", "now"])
    }
}

final class TranscriptBuilderTests: XCTestCase {
    private func manifest(tracks: [TrackKind]) -> RecordingManifest {
        RecordingManifest(title: "Call", source: .teams, captureScope: "Microsoft Teams",
                          startedAt: Date(timeIntervalSince1970: 0),
                          tracks: tracks.map { .init(kind: $0, sampleRate: 48_000) })
    }

    func test_REQ_TRN_004_meAndRemoteAttributionAndOrdering() {
        let placeholder = UUID()
        let mic = TrackTranscript(kind: .microphone, fileName: "mic.m4a", segments: [
            Segment(start: 4, end: 6, speakerID: placeholder, text: "Sounds good to me."),
        ])
        let sys = TrackTranscript(kind: .system, fileName: "system.m4a", offset: 0.5, segments: [
            Segment(start: 0, end: 3, speakerID: placeholder, text: "Shall we start?",
                    words: [Word(start: 0, end: 0.4, text: "Shall")]),
        ])
        let out = TranscriptBuilder.build(manifest: manifest(tracks: [.microphone, .system]), tracks: [mic, sys],
                                          engine: "test", localeIdentifier: "en-US")
        let r = out.recording
        XCTAssertEqual(r.speakers.map(\.label), ["Me", "Remote"])
        XCTAssertEqual(r.segments.map(\.text), ["Shall we start?", "Sounds good to me."])
        XCTAssertEqual(r.speaker(for: r.segments[0].speakerID)?.label, "Remote")
        XCTAssertEqual(r.segments[0].start, 0.5)
        XCTAssertEqual(r.segments[0].words.first?.start, 0.5)
        XCTAssertEqual(r.status, .completed)
        XCTAssertEqual(TranscriptExporter.plainText(r), "[00:00:00] Remote: Shall we start?\n[00:00:04] Me: Sounds good to me.\n")
    }

    func test_micOnlyIsLabelledRoom() {
        let mic = TrackTranscript(kind: .microphone, fileName: "mic.m4a", segments: [
            Segment(start: 0, end: 1, speakerID: UUID(), text: "Morning all."),
        ])
        let r = TranscriptBuilder.build(manifest: manifest(tracks: [.microphone]), tracks: [mic],
                                        engine: "test", localeIdentifier: "en-US").recording
        XCTAssertEqual(r.speakers.map(\.label), ["Room"])
    }

    func test_REQ_TRN_004_echoOfRemoteOnMicIsRemoved() {
        let id = UUID()
        let remote = [Segment(start: 10, end: 13, speakerID: id, text: "The budget review is on Friday.")]
        let mic = [
            Segment(start: 10.3, end: 13.2, speakerID: id, text: "budget review is on Friday"),   // echo
            Segment(start: 14, end: 15, speakerID: id, text: "Friday works for me."),             // real reply
            Segment(start: 40, end: 42, speakerID: id, text: "The budget review is on Friday."), // not overlapping
        ]
        let result = EchoSuppressor().filter(mic: mic, remote: remote)
        XCTAssertEqual(result.removed, 1)
        XCTAssertEqual(result.kept.map(\.text), ["Friday works for me.", "The budget review is on Friday."])
    }

    func test_REQ_TRN_002_textIsNeverRewritten() {
        let raw = "  um so, like, yeah  "
        let mic = TrackTranscript(kind: .microphone, fileName: "mic.m4a", segments: [
            Segment(start: 0, end: 1, speakerID: UUID(), text: raw),
        ])
        let r = TranscriptBuilder.build(manifest: manifest(tracks: [.microphone]), tracks: [mic],
                                        engine: "t", localeIdentifier: "en").recording
        XCTAssertEqual(r.segments.first?.text, raw)
        XCTAssertEqual(r.segments.first?.originalText, raw)
    }
}

final class TranscriptionQueueTests: XCTestCase {
    func test_T_02_04_pendingIncludesInterruptedAndRespectsAttempts() {
        func m(_ t: TimeInterval, _ status: RecordingStatus, attempts: Int? = nil) -> RecordingManifest {
            var m = RecordingManifest(title: "\(t)", source: .other, captureScope: "", startedAt: Date(timeIntervalSince1970: t), tracks: [])
            m.status = status
            m.transcriptionAttempts = attempts
            return m
        }
        let all = [m(3, .queued), m(1, .transcribing, attempts: 1), m(2, .completed), m(4, .queued, attempts: 2), m(5, .needsRetry)]
        XCTAssertEqual(TranscriptionPlanner.pending(all).map(\.title), ["1.0", "3.0"])

        let again = TranscriptionPlanner.requeue(all[4])
        XCTAssertEqual(again.status, .queued)
        XCTAssertEqual(again.transcriptionAttempts, 0)
    }

    func test_transcriptRoundTrip() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("rm-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = ManifestStore(layout: RecordingLayout(root: root))
        let manifest = RecordingManifest(title: "T", source: .zoom, captureScope: "Zoom", startedAt: Date(timeIntervalSince1970: 100), tracks: [])
        try store.write(manifest)
        let r = Recording(id: manifest.id, title: "T", startedAt: manifest.startedAt, source: .zoom,
                          speakers: [.me()], segments: [])
        XCTAssertFalse(store.hasTranscript(manifest.id))
        try store.writeTranscript(r)
        XCTAssertEqual(try store.readTranscript(manifest.id), r)
    }
}
