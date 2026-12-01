import Foundation

/// On-disk layout of the recording library (design 5, "File layout").
///
///     <root>/recordings/<uuid>/session.json
///     <root>/recordings/<uuid>/chunks/<track>/000001.caf
///     <root>/recordings/<uuid>/<track>.m4a
public struct RecordingLayout: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// `~/Library/Application Support/Recordme` on macOS, the app container on iOS.
    public static func `default`() -> RecordingLayout {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return RecordingLayout(root: base.appendingPathComponent("Recordme", isDirectory: true))
    }

    public var recordingsDirectory: URL {
        root.appendingPathComponent("recordings", isDirectory: true)
    }

    public func recordingDirectory(_ id: UUID) -> URL {
        recordingsDirectory.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    public func manifestURL(_ id: UUID) -> URL {
        recordingDirectory(id).appendingPathComponent("session.json")
    }

    public func chunksDirectory(_ id: UUID, track: TrackKind) -> URL {
        recordingDirectory(id)
            .appendingPathComponent("chunks", isDirectory: true)
            .appendingPathComponent(track.directoryName, isDirectory: true)
    }

    public func chunkURL(_ id: UUID, track: TrackKind, index: Int) -> URL {
        chunksDirectory(id, track: track).appendingPathComponent(Self.chunkFileName(index))
    }

    public func finalAudioURL(_ id: UUID, track: TrackKind) -> URL {
        recordingDirectory(id).appendingPathComponent("\(track.directoryName).m4a")
    }

    public static func chunkFileName(_ index: Int) -> String {
        let digits = String(index)
        return String(repeating: "0", count: max(0, 6 - digits.count)) + digits + ".caf"
    }

    /// Chunk files of a track in recording order. Unknown files are ignored.
    public func chunkFiles(_ id: UUID, track: TrackKind, fileManager: FileManager = .default) -> [URL] {
        let dir = chunksDirectory(id, track: track)
        let names = (try? fileManager.contentsOfDirectory(atPath: dir.path)) ?? []
        return names
            .compactMap { name -> (Int, URL)? in
                guard name.hasSuffix(".caf"), let index = Int(name.dropLast(4)) else { return nil }
                return (index, dir.appendingPathComponent(name))
            }
            .sorted { $0.0 < $1.0 }
            .map(\.1)
    }

    public func createDirectories(for id: UUID, tracks: [TrackKind], fileManager: FileManager = .default) throws {
        for track in tracks {
            try fileManager.createDirectory(at: chunksDirectory(id, track: track), withIntermediateDirectories: true)
        }
    }
}

extension TrackKind {
    public var directoryName: String {
        switch self {
        case .microphone: return "mic"
        case .system: return "system"
        case .mixed: return "mixed"
        }
    }
}
