import Foundation

/// One transcript line that matches a search.
public struct TranscriptHit: Sendable, Identifiable, Equatable {
    public var id: UUID { segmentID }
    public let recordingID: UUID
    public let recordingTitle: String
    public let recordingDate: Date
    public let segmentID: UUID
    public let start: TimeInterval
    public let speaker: String
    public let text: String
}

/// Full-text search across transcripts. REQ-LIB-003
///
/// A line matches when it contains every word of the query (case and punctuation
/// insensitive). An in-memory scan is fast for a personal library of hundreds of
/// recordings; SQLite FTS5 (ADR 0005) can replace it if libraries grow large.
public enum TranscriptSearch {
    public static func queryWords(_ query: String) -> [String] {
        TextNormalizer.words(query)
    }

    public static func matches(_ text: String, words: [String]) -> Bool {
        guard !words.isEmpty else { return false }
        let present = Set(TextNormalizer.words(text))
        return words.allSatisfy(present.contains)
    }

    /// Hits newest recording first, then in time order. `total` counts all matches before `limit`.
    public static func search(_ recordings: [Recording], query: String, limit: Int = 200) -> (hits: [TranscriptHit], total: Int) {
        let words = queryWords(query)
        guard !words.isEmpty else { return ([], 0) }
        var hits: [TranscriptHit] = []
        var total = 0
        for recording in recordings.sorted(by: { $0.startedAt > $1.startedAt }) {
            for segment in recording.orderedSegments where matches(segment.text, words: words) {
                total += 1
                guard hits.count < limit else { continue }
                hits.append(TranscriptHit(
                    recordingID: recording.id,
                    recordingTitle: recording.title,
                    recordingDate: recording.startedAt,
                    segmentID: segment.id,
                    start: segment.start,
                    speaker: recording.speaker(for: segment.speakerID)?.label ?? "Unknown",
                    text: segment.text
                ))
            }
        }
        return (hits, total)
    }

    /// The segment playing at `time`: the last one that started at or before it.
    public static func segmentIndex(at time: TimeInterval, in segments: [Segment]) -> Int? {
        var low = 0, high = segments.count - 1, found: Int?
        while low <= high {
            let mid = (low + high) / 2
            if segments[mid].start <= time { found = mid; low = mid + 1 } else { high = mid - 1 }
        }
        return found
    }
}

extension Recording {
    /// Renames the recording; transcripts and exports use the new title. Not in the spec yet,
    /// added with Milestone 3 for a usable library.
    public mutating func rename(to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { self.title = trimmed }
    }
}
