import AVFoundation
import RecordmeCore

/// A live audio input feeding one track. Design 3.1
///
/// `onBuffer` is called on a real-time or capture thread. The buffer may only be
/// valid for the duration of the call, so consumers must copy it (see `deepCopy()`).
protocol AudioSource: AnyObject {
    var kind: TrackKind { get }
    var name: String { get }
    func start(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) async throws
    func stop()
}

extension AVAudioPCMBuffer {
    /// Copies the samples into a buffer that owns its memory.
    func deepCopy() -> AVAudioPCMBuffer? {
        guard let copy = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameLength) else { return nil }
        copy.frameLength = frameLength
        let src = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: audioBufferList))
        let dst = UnsafeMutableAudioBufferListPointer(copy.mutableAudioBufferList)
        for (s, d) in zip(src, dst) {
            guard let sData = s.mData, let dData = d.mData else { continue }
            memcpy(dData, sData, Int(min(s.mDataByteSize, d.mDataByteSize)))
        }
        return copy
    }
}
