import AVFoundation
import RecordmeCore

/// Mixes a recording's tracks (mic + remote) into one timeline for playback and export.
enum RecordingAudio {
    struct TrackFile {
        let kind: TrackKind
        let url: URL
        let offset: TimeInterval
    }

    static func trackFiles(_ manifest: RecordingManifest, layout: RecordingLayout) -> [TrackFile] {
        manifest.tracks.compactMap { track in
            guard let name = track.finalFileName else { return nil }
            let url = layout.recordingDirectory(manifest.id).appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { return nil }
            return TrackFile(kind: track.kind, url: url, offset: track.startOffset)
        }
    }

    static func composition(_ files: [TrackFile]) async throws -> AVMutableComposition {
        let composition = AVMutableComposition()
        for file in files {
            let asset = AVURLAsset(url: file.url)
            guard let source = try await asset.loadTracks(withMediaType: .audio).first else { continue }
            let duration = try await asset.load(.duration)
            let track = composition.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
            try track?.insertTimeRange(CMTimeRange(start: .zero, duration: duration), of: source,
                                       at: CMTime(seconds: file.offset, preferredTimescale: 600))
        }
        return composition
    }

    /// Both sides of the call in one `.m4a`. REQ-EXP-002
    static func exportCombined(_ files: [TrackFile], to output: URL) async throws {
        let asset = try await composition(files)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw CocoaError(.featureUnsupported)
        }
        try? FileManager.default.removeItem(at: output)
        session.outputURL = output
        session.outputFileType = .m4a
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            session.exportAsynchronously { done.resume() }
        }
        if session.status != .completed {
            throw session.error ?? CocoaError(.fileWriteUnknown)
        }
    }

    /// Separate mic and remote files into a folder. REQ-EXP-002
    static func exportSeparate(_ files: [TrackFile], title: String, to folder: URL) throws -> [URL] {
        try files.map { file in
            let name = file.kind == .microphone ? "Me (mic)" : "Remote"
            let target = folder.appendingPathComponent("\(safeFileName(title)) - \(name).m4a")
            try? FileManager.default.removeItem(at: target)
            try FileManager.default.copyItem(at: file.url, to: target)
            return target
        }
    }

    static func safeFileName(_ title: String) -> String {
        title.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: ".")
    }
}
