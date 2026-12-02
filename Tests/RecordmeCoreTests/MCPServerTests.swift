import XCTest
@testable import RecordmeCore
@testable import RecordmeMCP

final class MCPServerTests: XCTestCase {
    private var root: URL!
    private var server: RecordmeMCPServer!
    private var recordingID: UUID!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("rm-mcp-\(UUID().uuidString)")
        let layout = RecordingLayout(root: root)
        let store = ManifestStore(layout: layout)

        var manifest = RecordingManifest(title: "Budget sync", source: .teams, captureScope: "Microsoft Teams",
                                         startedAt: Date(timeIntervalSince1970: 1_780_000_000),
                                         tracks: [.init(kind: .microphone, sampleRate: 48_000), .init(kind: .system, sampleRate: 48_000)])
        manifest.status = .completed
        manifest.duration = 65
        try store.write(manifest)
        recordingID = manifest.id

        let me = Speaker.me(), remote = Speaker.remote()
        try store.writeTranscript(Recording(
            id: manifest.id, title: manifest.title, startedAt: manifest.startedAt, duration: 65, source: .teams,
            status: .completed, speakers: [me, remote],
            segments: [
                Segment(start: 2, end: 5, speakerID: remote.id, text: "The budget review moves to Friday."),
                Segment(start: 6, end: 8, speakerID: me.id, text: "Friday works for me."),
            ]))

        var pending = RecordingManifest(title: "Standup", source: .zoom, captureScope: "Zoom",
                                        startedAt: Date(timeIntervalSince1970: 1_790_000_000), tracks: [])
        pending.status = .queued
        try store.write(pending)

        server = RecordmeMCPServer(layout: layout, version: "9.9.9")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func call(_ json: String) throws -> [String: Any] {
        let line = try XCTUnwrap(server.handle(line: json))
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any])
    }

    private func toolText(_ name: String, _ args: String) throws -> (String, Bool) {
        let r = try call(#"{"jsonrpc":"2.0","id":7,"method":"tools/call","params":{"name":"\#(name)","arguments":\#(args)}}"#)
        let result = try XCTUnwrap(r["result"] as? [String: Any])
        let content = try XCTUnwrap(result["content"] as? [[String: Any]])
        return (content.first?["text"] as? String ?? "", result["isError"] as? Bool ?? false)
    }

    func test_REQ_INT_001_initializeNegotiatesVersion() throws {
        let r = try call(#"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-03-26","capabilities":{},"clientInfo":{"name":"test","version":"1"}}}"#)
        XCTAssertEqual(r["id"] as? Int, 1)
        let result = try XCTUnwrap(r["result"] as? [String: Any])
        XCTAssertEqual(result["protocolVersion"] as? String, "2025-03-26")
        XCTAssertEqual((result["serverInfo"] as? [String: Any])?["version"] as? String, "9.9.9")
        XCTAssertNotNil((result["capabilities"] as? [String: Any])?["tools"])
    }

    func test_notificationsGetNoResponse() {
        XCTAssertNil(server.handle(line: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#))
        XCTAssertNil(server.handle(line: "   "))
    }

    func test_errors() throws {
        XCTAssertEqual(((try call(#"{"jsonrpc":"2.0","id":"a","method":"nope"}"#))["error"] as? [String: Any])?["code"] as? Int, -32601)
        XCTAssertEqual(((try call("{not json"))["error"] as? [String: Any])?["code"] as? Int, -32700)
    }

    func test_REQ_INT_001_toolsList() throws {
        let r = try call(#"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)
        let tools = try XCTUnwrap((r["result"] as? [String: Any])?["tools"] as? [[String: Any]])
        XCTAssertEqual(tools.compactMap { $0["name"] as? String }, ["list_recordings", "get_transcript", "search_transcripts"])
    }

    func test_listRecordings() throws {
        let (text, isError) = try toolText("list_recordings", "{}")
        XCTAssertFalse(isError)
        XCTAssertTrue(text.contains("2 recording(s)"))
        XCTAssertTrue(text.contains("Budget sync"))
        XCTAssertTrue(text.contains("| ready | Me, Remote |"))
        XCTAssertTrue(text.contains("| waiting |"))
        let (filtered, _) = try toolText("list_recordings", #"{"title_contains":"stand"}"#)
        XCTAssertTrue(filtered.contains("1 recording(s)"))
    }

    func test_REQ_INT_002_getTranscriptVerbatimByPrefixAndLatest() throws {
        let prefix = String(recordingID.uuidString.prefix(8))
        let (md, isError) = try toolText("get_transcript", #"{"recording_id":"\#(prefix)"}"#)
        XCTAssertFalse(isError)
        XCTAssertTrue(md.contains("**Remote** (00:00:02): The budget review moves to Friday."))
        let (srt, _) = try toolText("get_transcript", #"{"recording_id":"latest","format":"srt"}"#)
        XCTAssertTrue(srt.contains("00:00:06,000 --> 00:00:08,000\nMe: Friday works for me."))
    }

    func test_getTranscriptErrors() throws {
        let (missing, e1) = try toolText("get_transcript", #"{"recording_id":"zzzz"}"#)
        XCTAssertTrue(e1)
        XCTAssertTrue(missing.contains("No recording"))
        let (badFormat, e2) = try toolText("get_transcript", #"{"recording_id":"latest","format":"pdf"}"#)
        XCTAssertTrue(e2)
        XCTAssertTrue(badFormat.contains("Unknown format"))
    }

    func test_searchTranscripts() throws {
        let (text, isError) = try toolText("search_transcripts", #"{"query":"friday BUDGET"}"#)
        XCTAssertFalse(isError)
        XCTAssertTrue(text.hasPrefix("1 matching line(s)"))
        XCTAssertTrue(text.contains("at 00:00:02, Remote: The budget review moves to Friday."))
        let (none, _) = try toolText("search_transcripts", #"{"query":"invoice"}"#)
        XCTAssertTrue(none.hasPrefix("No lines"))
    }

    func test_libraryIsNeverModified() throws {
        let before = try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted()
        _ = try toolText("list_recordings", "{}")
        _ = try toolText("get_transcript", #"{"recording_id":"latest"}"#)
        _ = try toolText("search_transcripts", #"{"query":"friday"}"#)
        XCTAssertEqual(try FileManager.default.subpathsOfDirectory(atPath: root.path).sorted(), before)
    }
}
