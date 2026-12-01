import AVFoundation
import RecordmeCore

/// Joins a recording's chunks into one AAC `.m4a` per track, verifies the result and
/// only then deletes the chunks. Also used to recover crashed recordings. Design 3.5
struct RecordingFinalizer {
    let layout: RecordingLayout
    var store: ManifestStore { ManifestStore(layout: layout) }

    @discardableResult
    func finalize(_ id: UUID) throws -> RecordingManifest {
        var manifest = try store.read(id)
        manifest.status = .finalizing
        try store.write(manifest)

        var longest: TimeInterval = 0
        for index in manifest.tracks.indices {
            let kind = manifest.tracks[index].kind
            let chunks = layout.chunkFiles(id, track: kind)
            guard !chunks.isEmpty else { continue }
            let output = layout.finalAudioURL(id, track: kind)
            let result = try transcode(chunks, to: output)
            manifest.tracks[index].finalFileName = output.lastPathComponent
            manifest.tracks[index].sealedFrames = result.frames
            manifest.tracks[index].sealedChunks = chunks.count
            if result.skippedChunks > 0 {
                manifest.notes.append("\(kind.directoryName): \(result.skippedChunks) unreadable chunk(s) skipped during recovery")
            }
            longest = max(longest, Double(result.frames) / ChunkedTrackWriter.sampleRate)
            try verify(output, expectedSeconds: Double(result.frames) / ChunkedTrackWriter.sampleRate)
            try? FileManager.default.removeItem(at: layout.chunksDirectory(id, track: kind))
        }
        try? FileManager.default.removeItem(at: layout.recordingDirectory(id).appendingPathComponent("chunks"))

        manifest.duration = longest
        manifest.status = .queued // Ready for transcription (Milestone 2).
        manifest.updatedAt = Date()
        try store.write(manifest)
        return manifest
    }

    private func transcode(_ chunks: [URL], to output: URL) throws -> (frames: Int64, skippedChunks: Int) {
        try? FileManager.default.removeItem(at: output)
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: ChunkedTrackWriter.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 64_000, // NFR-05
        ]
        var writer: AVAudioFile? = try AVAudioFile(forWriting: output, settings: settings,
                                                   commonFormat: .pcmFormatFloat32, interleaved: false)
        var frames: Int64 = 0
        var skipped = 0
        for url in chunks {
            // A chunk open during a crash may be truncated or unreadable: keep what we can.
            guard let input = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false),
                  input.length > 0,
                  let buffer = AVAudioPCMBuffer(pcmFormat: input.processingFormat, frameCapacity: 48_000) else {
                skipped += 1
                continue
            }
            while input.framePosition < input.length {
                do { try input.read(into: buffer) } catch { break }
                if buffer.frameLength == 0 { break }
                try writer?.write(from: buffer)
                frames += Int64(buffer.frameLength)
            }
        }
        writer = nil // Close and write the moov atom.
        return (frames, skipped)
    }

    private func verify(_ url: URL, expectedSeconds: Double) throws {
        let file = try AVAudioFile(forReading: url)
        let seconds = Double(file.length) / file.fileFormat.sampleRate
        guard abs(seconds - expectedSeconds) < 1.0 else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSLocalizedDescriptionKey:
                "Transcoded audio is \(seconds) s, expected \(expectedSeconds) s. Chunks kept."])
        }
    }
}
