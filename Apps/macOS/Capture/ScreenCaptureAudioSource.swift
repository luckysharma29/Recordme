import AVFoundation
import CoreMedia
import RecordmeCore
import ScreenCaptureKit

/// Fallback system audio capture through ScreenCaptureKit (ADR 0002). Used when the
/// process tap cannot be created. Video frames are requested at 2x2 and ignored.
final class ScreenCaptureAudioSource: NSObject, AudioSource, SCStreamOutput, SCStreamDelegate {
    let kind: TrackKind = .system
    let scope: CaptureScope
    var name: String { "System audio (ScreenCaptureKit)" }

    private var stream: SCStream?
    private var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    private let queue = DispatchQueue(label: "recordme.sck.audio", qos: .userInteractive)

    init(scope: CaptureScope) {
        self.scope = scope
    }

    func start(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) async throws {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: false)
        guard let display = content.displays.first else { throw RecorderError.systemAudioUnavailable("No display") }

        let filter: SCContentFilter
        switch scope {
        case .microphoneOnly:
            throw RecorderError.invalidScope
        case .allSystemAudio:
            let own = content.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
            filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
        case .apps:
            let apps = content.applications.filter { scope.includes(bundleID: $0.bundleIdentifier) }
            guard !apps.isEmpty else { throw RecorderError.appNotRunning(scope.label) }
            filter = SCContentFilter(display: display, including: apps, exceptingWindows: [])
        }

        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.excludesCurrentProcessAudio = true
        config.sampleRate = 48_000
        config.channelCount = 2
        config.width = 2
        config.height = 2
        config.minimumFrameInterval = CMTime(value: 1, timescale: 1)

        let stream = SCStream(filter: filter, configuration: config, delegate: self)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        self.onBuffer = onBuffer
        self.stream = stream
        try await stream.startCapture()
    }

    func stop() {
        onBuffer = nil
        let stream = self.stream
        self.stream = nil
        Task { try? await stream?.stopCapture() }
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, sampleBuffer.isValid, let onBuffer,
              var asbd = sampleBuffer.formatDescription?.audioStreamBasicDescription,
              let format = AVAudioFormat(streamDescription: &asbd) else { return }
        try? sampleBuffer.withAudioBufferList { list, _ in
            guard let pcm = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: list.unsafePointer, deallocator: nil) else { return }
            onBuffer(pcm)
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("Recordme: ScreenCaptureKit stream stopped: \(error.localizedDescription)")
    }
}
