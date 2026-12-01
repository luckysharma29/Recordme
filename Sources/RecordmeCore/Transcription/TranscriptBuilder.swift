import Foundation

/// Engine output for one track, with times relative to the start of that track's audio.
public struct TrackTranscript: Sendable {
    public var kind: TrackKind
    public var fileName: String
    public var offset: TimeInterval
    public var segments: [Segment]

    public init(kind: TrackKind, fileName: String, offset: TimeInterval = 0, segments: [Segment]) {
        self.kind = kind
        self.fileName = fileName
        self.offset = offset
        self.segments = segments
    }
}

/// Removes mic segments that are only the remote side leaking through the speakers.
///
/// This changes attribution, never wording: a mic segment is dropped only when it
/// overlaps a remote segment in time and repeats essentially the same words.
/// Design 3.3 (cross-track gate), REQ-TRN-004
public struct EchoSuppressor: Sendable {
    public var timeTolerance: TimeInterval
    public var minimumSimilarity: Double

    public init(timeTolerance: TimeInterval = 1.5, minimumSimilarity: Double = 0.6) {
        self.timeTolerance = timeTolerance
        self.minimumSimilarity = minimumSimilarity
    }

    public func filter(mic: [Segment], remote: [Segment]) -> (kept: [Segment], removed: Int) {
        guard !remote.isEmpty else { return (mic, 0) }
        let remoteWords = remote.map { (seg: $0, words: Set(TextNormalizer.words($0.text))) }
        var kept: [Segment] = []
        var removed = 0
        for m in mic {
            let words = Set(TextNormalizer.words(m.text))
            let isEcho = !words.isEmpty && remoteWords.contains { r in
                let overlaps = m.start <= r.seg.end + timeTolerance && r.seg.start <= m.end + timeTolerance
                guard overlaps, !r.words.isEmpty else { return false }
                // Share of the mic words also heard on the remote track.
                let shared = Double(words.intersection(r.words).count) / Double(words.count)
                return shared >= minimumSimilarity
            }
            if isEcho { removed += 1 } else { kept.append(m) }
        }
        return (kept, removed)
    }
}

/// Assembles a `Recording` from per-track engine output. T-02-03, REQ-TRN-003, REQ-TRN-004
public enum TranscriptBuilder {
    public struct Output: Sendable {
        public var recording: Recording
        public var echoSegmentsRemoved: Int
    }

    public static func build(
        manifest: RecordingManifest,
        tracks: [TrackTranscript],
        engine: String,
        localeIdentifier: String,
        suppressEcho: Bool = true
    ) -> Output {
        let hasRemote = tracks.contains { $0.kind == .system }
        // Mic-only recordings capture everyone in the room, so "Me" would be wrong.
        let me = Speaker(label: hasRemote ? "Me" : "Room", isMe: hasRemote)
        let remote = Speaker.remote()

        func place(_ t: TrackTranscript, speaker: Speaker) -> [Segment] {
            t.segments.map { s in
                var s = s
                s.speakerID = speaker.id
                s.start += t.offset
                s.end += t.offset
                s.words = s.words.map { w in
                    var w = w
                    w.start += t.offset
                    w.end += t.offset
                    return w
                }
                return s
            }
        }

        var micSegments = tracks.filter { $0.kind != .system }.flatMap { place($0, speaker: me) }
        let remoteSegments = tracks.filter { $0.kind == .system }.flatMap { place($0, speaker: remote) }

        var removed = 0
        if suppressEcho {
            let result = EchoSuppressor().filter(mic: micSegments, remote: remoteSegments)
            micSegments = result.kept
            removed = result.removed
        }

        var speakers = [me]
        if hasRemote { speakers.append(remote) }

        let recording = Recording(
            id: manifest.id,
            title: manifest.title,
            startedAt: manifest.startedAt,
            duration: manifest.duration,
            source: manifest.source,
            status: .completed,
            localeIdentifier: localeIdentifier,
            engine: engine,
            tracks: tracks.map { Track(kind: $0.kind, fileName: $0.fileName, offset: $0.offset) },
            speakers: speakers,
            segments: TranscriptMerger.merge([micSegments, remoteSegments])
        )
        return Output(recording: recording, echoSegmentsRemoved: removed)
    }
}
