import AVFoundation
import os
import RecordmeCore

/// Writes one track as rolling 10 s CAF chunks (16-bit PCM, 48 kHz mono). Design 3.5, REQ-CAP-003
///
/// PCM chunks are used rather than AAC so chunks join gaplessly and a chunk that was
/// open during a crash is still readable. Finalization transcodes to AAC.
final class ChunkedTrackWriter {
    static let sampleRate: Double = 48_000

    let kind: TrackKind
    let queue: DispatchQueue

    private let recordingID: UUID
    private let layout: RecordingLayout
    private let policy = ChunkPolicy(chunkDuration: 10, sampleRate: sampleRate)
    private let onChunkSealed: (TrackKind, Int64) -> Void
    private let targetFormat = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false)!

    private var converter: AVAudioConverter?
    private var file: AVAudioFile?
    private var chunkIndex = 0
    private var framesInChunk: Int64 = 0
    private var isPaused = false
    private var isFinished = false
    private let levelBox = OSAllocatedUnfairLock(initialState: Float(0))
    private(set) var lastError: Error?

    /// Most recent RMS level, readable from any thread.
    var level: Float { levelBox.withLock { $0 } }

    init(kind: TrackKind, recordingID: UUID, layout: RecordingLayout, onChunkSealed: @escaping (TrackKind, Int64) -> Void) {
        self.kind = kind
        self.recordingID = recordingID
        self.layout = layout
        self.onChunkSealed = onChunkSealed
        self.queue = DispatchQueue(label: "recordme.writer.\(kind.directoryName)", qos: .userInitiated)
    }

    /// Called from the capture thread. Copies the buffer and hands it to the writer queue.
    func enqueue(_ buffer: AVAudioPCMBuffer) {
        guard let copy = buffer.deepCopy() else { return }
        queue.async { self.append(copy) }
    }

    func setPaused(_ paused: Bool) {
        queue.async { self.isPaused = paused }
    }

    /// Seals the open chunk. Blocks until all queued audio is written.
    func finish() {
        queue.sync {
            guard !isFinished else { return }
            isFinished = true
            sealChunk()
        }
    }

    private func append(_ buffer: AVAudioPCMBuffer) {
        guard !isPaused, !isFinished, buffer.frameLength > 0 else { return }
        guard let converted = convert(buffer) else { return }

        if let samples = converted.floatChannelData?[0] {
            let rms = AudioLevel.rms(UnsafeBufferPointer(start: samples, count: Int(converted.frameLength)))
            levelBox.withLock { $0 = rms }
        }

        do {
            if file == nil { try openChunk() }
            try file?.write(from: converted)
            framesInChunk += Int64(converted.frameLength)
            if policy.shouldRotate(framesInCurrentChunk: framesInChunk) { sealChunk() }
        } catch {
            lastError = error
            NSLog("Recordme: write failed for \(kind.directoryName): \(error.localizedDescription)")
        }
    }

    private func openChunk() throws {
        chunkIndex += 1
        let settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVSampleRateKey: Self.sampleRate,
            AVNumberOfChannelsKey: 1,
            AVLinearPCMBitDepthKey: 16,
            AVLinearPCMIsFloatKey: false,
            AVLinearPCMIsBigEndianKey: false,
            AVLinearPCMIsNonInterleaved: false,
        ]
        file = try AVAudioFile(forWriting: layout.chunkURL(recordingID, track: kind, index: chunkIndex),
                               settings: settings, commonFormat: .pcmFormatFloat32, interleaved: false)
        framesInChunk = 0
    }

    private func sealChunk() {
        guard file != nil else { return }
        file = nil // AVAudioFile finalizes the header on deinit.
        let frames = framesInChunk
        framesInChunk = 0
        onChunkSealed(kind, frames)
    }

    /// Resamples and downmixes to 48 kHz mono float. Rebuilds the converter if the device format changes.
    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter == nil || converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: targetFormat)
            converter?.downmix = true
        }
        guard let converter else { return nil }
        let ratio = targetFormat.sampleRate / buffer.format.sampleRate
        let capacity = AVAudioFrameCount((Double(buffer.frameLength) * ratio).rounded(.up)) + 64
        guard let out = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return nil }

        var consumed = false
        var error: NSError?
        let status = converter.convert(to: out, error: &error) { _, inputStatus in
            if consumed {
                inputStatus.pointee = .noDataNow
                return nil
            }
            consumed = true
            inputStatus.pointee = .haveData
            return buffer
        }
        guard status != .error, out.frameLength > 0 else { return nil }
        return out
    }
}
