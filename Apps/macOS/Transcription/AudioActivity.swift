import AVFoundation
import RecordmeCore

/// Detects tracks with no speech-level audio so they are not sent to the engine.
/// Whisper in particular invents text ("Thank you.") on silence, which would put words
/// in the transcript nobody said.
enum AudioActivity {
    /// True if no one-second window rises above `thresholdDB`.
    static func isSilent(_ url: URL, thresholdDB: Float = -50) -> Bool {
        guard let file = try? AVAudioFile(forReading: url, commonFormat: .pcmFormatFloat32, interleaved: false),
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                            frameCapacity: AVAudioFrameCount(file.processingFormat.sampleRate)) else {
            return false // If we cannot tell, let the engine decide.
        }
        while file.framePosition < file.length {
            do { try file.read(into: buffer) } catch { return false }
            guard buffer.frameLength > 0, let data = buffer.floatChannelData?[0] else { break }
            let rms = AudioLevel.rms(UnsafeBufferPointer(start: data, count: Int(buffer.frameLength)))
            if AudioLevel.dbfs(rms: rms, floor: -100) > thresholdDB { return false }
        }
        return true
    }
}
