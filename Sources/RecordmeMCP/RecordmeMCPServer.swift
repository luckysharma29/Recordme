import Foundation
import RecordmeCore

/// Read-only MCP server over the Recordme library. ADR 0006, REQ-INT-001, REQ-INT-002
///
/// Transport-agnostic: feed it one JSON-RPC message (a line from stdin) and write back
/// whatever it returns. Notifications return nil.
public final class RecordmeMCPServer {
    public static let serverName = "recordme"
    public static let supportedProtocolVersions = ["2025-06-18", "2025-03-26", "2024-11-05"]

    private let store: ManifestStore
    private let version: String

    public init(layout: RecordingLayout, version: String = "0.1.0") {
        self.store = ManifestStore(layout: layout)
        self.version = version
    }

    // MARK: JSON-RPC

    public func handle(line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let data = trimmed.data(using: .utf8),
              let parsed = try? JSONSerialization.jsonObject(with: data) else {
            return Self.encode(Self.error(id: NSNull(), code: -32700, message: "Parse error"))
        }
        if let batch = parsed as? [[String: Any]] {
            let responses = batch.compactMap { handle(message: $0) }
            return responses.isEmpty ? nil : Self.encode(responses)
        }
        guard let message = parsed as? [String: Any] else {
            return Self.encode(Self.error(id: NSNull(), code: -32600, message: "Invalid Request"))
        }
        return handle(message: message).map { Self.encode($0) }
    }

    public func handle(message: [String: Any]) -> [String: Any]? {
        let id = message["id"]
        guard let method = message["method"] as? String else {
            return id == nil ? nil : Self.error(id: id!, code: -32600, message: "Invalid Request")
        }
        // Notifications (no id) never get a response.
        guard let id else { return nil }
        let params = message["params"] as? [String: Any] ?? [:]

        switch method {
        case "initialize":
            let requested = params["protocolVersion"] as? String ?? ""
            let version = Self.supportedProtocolVersions.contains(requested) ? requested : Self.supportedProtocolVersions[0]
            return Self.result(id: id, [
                "protocolVersion": version,
                "capabilities": ["tools": ["listChanged": false]],
                "serverInfo": ["name": Self.serverName, "title": "Recordme", "version": self.version],
                "instructions": "Recordme holds the user's meeting recordings and their raw, verbatim transcripts. Use list_recordings or search_transcripts to find a meeting, then get_transcript to read it. Speakers are labelled Me (the user), Remote (other call participants) or Room (in-person). Transcripts are unedited speech-to-text output and may contain recognition errors.",
            ])
        case "ping":
            return Self.result(id: id, [:])
        case "tools/list":
            return Self.result(id: id, ["tools": Self.tools])
        case "tools/call":
            guard let name = params["name"] as? String else {
                return Self.error(id: id, code: -32602, message: "Missing tool name")
            }
            let arguments = params["arguments"] as? [String: Any] ?? [:]
            return Self.result(id: id, callTool(name, arguments))
        default:
            return Self.error(id: id, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: Tools

    static let tools: [[String: Any]] = [
        [
            "name": "list_recordings",
            "title": "List recordings",
            "description": "List the user's Recordme recordings, newest first, with id, title, date, duration, source app and transcript status.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "limit": ["type": "integer", "description": "Maximum number of recordings (default 20, max 200)."],
                    "title_contains": ["type": "string", "description": "Only recordings whose title contains this text."],
                    "since": ["type": "string", "description": "Only recordings on or after this date (YYYY-MM-DD)."],
                ],
            ] as [String: Any],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": "get_transcript",
            "title": "Get transcript",
            "description": "Get the raw, verbatim transcript of one recording with timestamps and speaker labels.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "recording_id": ["type": "string", "description": "Recording id from list_recordings (the first 8 characters are enough), or \"latest\"."],
                    "format": ["type": "string", "enum": ["markdown", "text", "srt", "vtt", "json"], "description": "Output format (default markdown)."] as [String: Any],
                ] as [String: Any],
                "required": ["recording_id"],
            ] as [String: Any],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
        [
            "name": "search_transcripts",
            "title": "Search transcripts",
            "description": "Find lines across all transcripts that contain every word of the query. Returns recording, time, speaker and the matching line.",
            "inputSchema": [
                "type": "object",
                "properties": [
                    "query": ["type": "string", "description": "Words to look for (case-insensitive)."],
                    "limit": ["type": "integer", "description": "Maximum number of matching lines (default 30, max 200)."],
                ],
                "required": ["query"],
            ] as [String: Any],
            "annotations": ["readOnlyHint": true, "openWorldHint": false],
        ],
    ]

    func callTool(_ name: String, _ args: [String: Any]) -> [String: Any] {
        do {
            switch name {
            case "list_recordings": return Self.text(listRecordings(args))
            case "get_transcript": return Self.text(try getTranscript(args))
            case "search_transcripts": return Self.text(try searchTranscripts(args))
            default: throw ToolError("Unknown tool: \(name)")
            }
        } catch {
            return ["content": [["type": "text", "text": (error as? ToolError)?.message ?? error.localizedDescription]], "isError": true]
        }
    }

    private func listRecordings(_ args: [String: Any]) -> String {
        let limit = Self.clamp(args["limit"], default: 20)
        var recordings = store.all()
        if let filter = args["title_contains"] as? String, !filter.isEmpty {
            recordings = recordings.filter { $0.title.localizedCaseInsensitiveContains(filter) }
        }
        if let since = (args["since"] as? String).flatMap(Self.parseDay) {
            recordings = recordings.filter { $0.startedAt >= since }
        }
        guard !recordings.isEmpty else { return "No recordings found." }
        let rows = recordings.prefix(limit).map { m -> String in
            let speakers = (try? store.readTranscript(m.id)).map { $0.speakers.map(\.label).joined(separator: ", ") } ?? "-"
            return "| \(Self.shortID(m.id)) | \(m.title) | \(Self.formatDate(m.startedAt)) | \(TimeFormat.clock(m.duration)) | \(m.source.rawValue) | \(Self.statusText(m.status)) | \(speakers) |"
        }
        return """
        \(recordings.count) recording(s)\(recordings.count > limit ? ", showing \(limit)" : "").

        | id | title | date | duration | source | transcript | speakers |
        | --- | --- | --- | --- | --- | --- | --- |
        \(rows.joined(separator: "\n"))
        """
    }

    private func getTranscript(_ args: [String: Any]) throws -> String {
        guard let key = args["recording_id"] as? String, !key.isEmpty else { throw ToolError("recording_id is required") }
        let manifest = try resolve(key)
        guard manifest.status == .completed, let recording = try? store.readTranscript(manifest.id) else {
            throw ToolError("\"\(manifest.title)\" has no transcript yet (status: \(Self.statusText(manifest.status))).")
        }
        let formatName = (args["format"] as? String ?? "markdown").lowercased()
        let format: ExportFormat
        switch formatName {
        case "markdown", "md": format = .markdown
        case "text", "txt": format = .txt
        case "srt": format = .srt
        case "vtt", "webvtt": format = .vtt
        case "json": format = .json
        default: throw ToolError("Unknown format \"\(formatName)\". Use markdown, text, srt, vtt or json.")
        }
        let body = try TranscriptExporter.export(recording, as: format)
        if format == .txt {
            return "\(recording.title) (\(Self.formatDate(recording.startedAt)), \(TimeFormat.clock(recording.duration)))\n\n" + body
        }
        return body
    }

    private func searchTranscripts(_ args: [String: Any]) throws -> String {
        guard let query = args["query"] as? String else { throw ToolError("query is required") }
        let words = TextNormalizer.words(query)
        guard !words.isEmpty else { throw ToolError("query is empty") }
        let limit = Self.clamp(args["limit"], default: 30)

        var lines: [String] = []
        var total = 0
        for manifest in store.all() where manifest.status == .completed {
            guard let recording = try? store.readTranscript(manifest.id) else { continue }
            for segment in recording.orderedSegments {
                let segmentWords = Set(TextNormalizer.words(segment.text))
                guard words.allSatisfy(segmentWords.contains) else { continue }
                total += 1
                if lines.count < limit {
                    let speaker = recording.speaker(for: segment.speakerID)?.label ?? "Unknown"
                    lines.append("- [\(Self.shortID(manifest.id))] \(manifest.title), \(Self.formatDate(manifest.startedAt)) at \(TimeFormat.clock(segment.start)), \(speaker): \(segment.text)")
                }
            }
        }
        guard total > 0 else { return "No lines contain all of: \(words.joined(separator: " "))." }
        return "\(total) matching line(s)\(total > limit ? ", showing \(limit)" : ""):\n\n" + lines.joined(separator: "\n")
    }

    private func resolve(_ key: String) throws -> RecordingManifest {
        let all = store.all()
        if key.lowercased() == "latest" {
            guard let latest = all.first(where: { $0.status == .completed }) ?? all.first else { throw ToolError("There are no recordings yet.") }
            return latest
        }
        let needle = key.lowercased()
        let matches = all.filter { $0.id.uuidString.lowercased().hasPrefix(needle) }
        guard let match = matches.first else { throw ToolError("No recording with id \(key). Use list_recordings to see ids.") }
        guard matches.count == 1 else { throw ToolError("Id \(key) matches \(matches.count) recordings; use more characters.") }
        return match
    }

    // MARK: Helpers

    struct ToolError: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    static func shortID(_ id: UUID) -> String { String(id.uuidString.prefix(8)).lowercased() }

    static func statusText(_ status: RecordingStatus) -> String {
        switch status {
        case .recording: return "recording"
        case .finalizing: return "saving"
        case .queued: return "waiting"
        case .transcribing: return "transcribing"
        case .completed: return "ready"
        case .needsRetry: return "failed"
        }
    }

    static func formatDate(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: date)
    }

    static func parseDay(_ text: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f.date(from: text)
    }

    static func clamp(_ value: Any?, default fallback: Int) -> Int {
        let n = (value as? Int) ?? (value as? Double).map(Int.init) ?? (value as? String).flatMap(Int.init) ?? fallback
        return min(200, max(1, n))
    }

    static func text(_ text: String) -> [String: Any] {
        ["content": [["type": "text", "text": text]], "isError": false]
    }

    static func result(id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    static func error(id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message] as [String: Any]]
    }

    static func encode(_ object: Any) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: object, options: [.withoutEscapingSlashes]) else {
            return #"{"jsonrpc":"2.0","id":null,"error":{"code":-32603,"message":"Internal error"}}"#
        }
        return String(decoding: data, as: UTF8.self)
    }
}
