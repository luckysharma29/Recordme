import Foundation

extension RecordingLayout {
    /// Canonical transcript stored next to the audio (design 5). Portable even without the database.
    public func transcriptURL(_ id: UUID) -> URL {
        recordingDirectory(id).appendingPathComponent("transcript.json")
    }
}

extension ManifestStore {
    public func writeTranscript(_ recording: Recording) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        try encoder.encode(recording).write(to: layout.transcriptURL(recording.id), options: .atomic)
    }

    public func readTranscript(_ id: UUID) throws -> Recording {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(Recording.self, from: Data(contentsOf: layout.transcriptURL(id)))
    }

    public func hasTranscript(_ id: UUID) -> Bool {
        FileManager.default.fileExists(atPath: layout.transcriptURL(id).path)
    }
}

/// The transcription queue is derived from manifests on disk, so it survives restarts
/// and crashes without a separate database. REQ-TRN-009, T-02-04
public enum TranscriptionPlanner {
    public static let maxAutomaticAttempts = 2

    /// Recordings to transcribe, oldest first. A recording left in `transcribing`
    /// was interrupted (quit or crash) and is picked up again.
    public static func pending(_ manifests: [RecordingManifest]) -> [RecordingManifest] {
        manifests
            .filter { $0.status == .queued || $0.status == .transcribing }
            .filter { ($0.transcriptionAttempts ?? 0) < maxAutomaticAttempts }
            .sorted { $0.startedAt < $1.startedAt }
    }

    /// Puts a recording back in the queue, for example to retry or change engine/language.
    public static func requeue(_ manifest: RecordingManifest) -> RecordingManifest {
        var m = manifest
        m.status = .queued
        m.transcriptionAttempts = 0
        m.transcriptionError = nil
        return m
    }
}
