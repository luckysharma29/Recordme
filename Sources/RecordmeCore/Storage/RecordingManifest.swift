import Foundation

/// Crash-safe description of a recording, rewritten atomically on every chunk rotation. REQ-CAP-003
public struct RecordingManifest: Codable, Sendable, Identifiable, Equatable {
    public static let currentVersion = 1

    public struct TrackInfo: Codable, Sendable, Equatable {
        public var kind: TrackKind
        public var sampleRate: Double
        public var sealedChunks: Int
        public var sealedFrames: Int64
        /// Seconds between recording start and the first sample of this track.
        public var startOffset: TimeInterval
        /// Set once the track has been transcoded to its final `.m4a`.
        public var finalFileName: String?

        public init(kind: TrackKind, sampleRate: Double, startOffset: TimeInterval = 0) {
            self.kind = kind
            self.sampleRate = sampleRate
            self.sealedChunks = 0
            self.sealedFrames = 0
            self.startOffset = startOffset
            self.finalFileName = nil
        }

        public var sealedDuration: TimeInterval {
            sampleRate > 0 ? Double(sealedFrames) / sampleRate : 0
        }
    }

    public var version: Int
    public var id: UUID
    public var title: String
    public var source: RecordingSource
    public var captureScope: String
    public var startedAt: Date
    public var updatedAt: Date
    public var status: RecordingStatus
    public var duration: TimeInterval
    public var tracks: [TrackInfo]
    public var notes: [String]
    /// Engine that produced the current transcript, for example `apple.speechanalyzer`.
    public var transcriptionEngine: String?
    /// Locale used (or detected) for the current transcript.
    public var transcriptionLocale: String?
    /// Last transcription failure, shown in the library. REQ-TRN-009
    public var transcriptionError: String?
    /// Attempts made since the recording was last queued; stops automatic retry loops.
    public var transcriptionAttempts: Int?

    public init(
        id: UUID = UUID(),
        title: String,
        source: RecordingSource,
        captureScope: String,
        startedAt: Date,
        tracks: [TrackInfo]
    ) {
        self.version = Self.currentVersion
        self.id = id
        self.title = title
        self.source = source
        self.captureScope = captureScope
        self.startedAt = startedAt
        self.updatedAt = startedAt
        self.status = .recording
        self.duration = 0
        self.tracks = tracks
        self.notes = []
    }

    public mutating func recordSealedChunk(track kind: TrackKind, frames: Int64, at date: Date) {
        guard let i = tracks.firstIndex(where: { $0.kind == kind }) else { return }
        tracks[i].sealedChunks += 1
        tracks[i].sealedFrames += frames
        updatedAt = date
        duration = tracks.map(\.sealedDuration).max() ?? 0
    }

    /// A manifest left in an in-progress state means the app quit or crashed mid-recording.
    public var needsRecovery: Bool {
        status == .recording || status == .finalizing
    }
}

/// Reads and atomically writes manifests; scans the library. Design 3.5
public struct ManifestStore: Sendable {
    public let layout: RecordingLayout

    public init(layout: RecordingLayout) {
        self.layout = layout
    }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    private static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    /// Writes via temp file + rename so a crash never leaves a half-written manifest.
    public func write(_ manifest: RecordingManifest) throws {
        let url = layout.manifestURL(manifest.id)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Self.encoder().encode(manifest).write(to: url, options: .atomic)
    }

    public func read(_ id: UUID) throws -> RecordingManifest {
        try Self.decoder().decode(RecordingManifest.self, from: Data(contentsOf: layout.manifestURL(id)))
    }

    /// All readable manifests, newest first. Corrupt or foreign folders are skipped.
    public func all() -> [RecordingManifest] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: layout.recordingsDirectory.path)) ?? []
        return names
            .compactMap(UUID.init(uuidString:))
            .compactMap { try? read($0) }
            .sorted { $0.startedAt > $1.startedAt }
    }

    /// Recordings interrupted by a crash or forced quit. Excludes the one currently recording.
    public func pendingRecovery(excluding active: UUID? = nil) -> [RecordingManifest] {
        all().filter { $0.needsRecovery && $0.id != active }
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: layout.recordingDirectory(id))
    }
}
