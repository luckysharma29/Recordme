import XCTest
@testable import RecordmeCore

final class TranscriptSearchTests: XCTestCase {
    private func recording(_ title: String, at t: TimeInterval, _ lines: [(TimeInterval, String)]) -> Recording {
        let me = Speaker.me()
        return Recording(title: title, startedAt: Date(timeIntervalSince1970: t), source: .teams, status: .completed,
                         speakers: [me], segments: lines.map { Segment(start: $0.0, end: $0.0 + 1, speakerID: me.id, text: $0.1) })
    }

    func test_REQ_LIB_003_allWordsNewestFirstWithLimit() {
        let old = recording("Old", at: 100, [(5, "Budget is due Friday."), (9, "Nothing here.")])
        let new = recording("New", at: 200, [(1, "friday, the BUDGET review"), (3, "budget only")])
        let r = TranscriptSearch.search([old, new], query: "Budget friday")
        XCTAssertEqual(r.total, 2)
        XCTAssertEqual(r.hits.map(\.recordingTitle), ["New", "Old"])
        XCTAssertEqual(r.hits.first?.speaker, "Me")
        XCTAssertEqual(TranscriptSearch.search([old, new], query: "budget", limit: 1).hits.count, 1)
        XCTAssertEqual(TranscriptSearch.search([old, new], query: "budget", limit: 1).total, 3)
        XCTAssertEqual(TranscriptSearch.search([old], query: "  ...  ").total, 0)
    }

    func test_REQ_LIB_002_segmentAtTime() {
        let segs = recording("R", at: 0, [(0, "a"), (5, "b"), (9, "c")]).orderedSegments
        XCTAssertNil(TranscriptSearch.segmentIndex(at: -1, in: segs))
        XCTAssertEqual(TranscriptSearch.segmentIndex(at: 0, in: segs), 0)
        XCTAssertEqual(TranscriptSearch.segmentIndex(at: 7.5, in: segs), 1)
        XCTAssertEqual(TranscriptSearch.segmentIndex(at: 100, in: segs), 2)
        XCTAssertNil(TranscriptSearch.segmentIndex(at: 3, in: []))
    }

    func test_renameRecordingIgnoresBlank() {
        var r = recording("Call", at: 0, [])
        r.rename(to: "  Weekly sync ")
        XCTAssertEqual(r.title, "Weekly sync")
        r.rename(to: "   ")
        XCTAssertEqual(r.title, "Weekly sync")
    }
}
