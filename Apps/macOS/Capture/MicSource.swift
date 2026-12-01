import AVFoundation
import RecordmeCore

/// Raw microphone capture via AVAudioEngine, voice processing off. REQ-CAP-001, design 3.3
final class MicSource: AudioSource {
    let kind: TrackKind = .microphone
    var name: String { "Microphone" }

    private let engine = AVAudioEngine()
    private var onBuffer: ((AVAudioPCMBuffer) -> Void)?
    private var configObserver: NSObjectProtocol?

    static var permission: AVAuthorizationStatus {
        AVCaptureDevice.authorizationStatus(for: .audio)
    }

    static func requestPermission() async -> Bool {
        await AVCaptureDevice.requestAccess(for: .audio)
    }

    func start(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) async throws {
        var granted = Self.permission == .authorized
        if !granted { granted = await Self.requestPermission() }
        guard granted else { throw RecorderError.microphonePermissionDenied }
        self.onBuffer = onBuffer
        try startEngine()
        // Input device changed (for example AirPods connected): restart with the new format. REQ-CAP-009
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self, self.onBuffer != nil else { return }
            self.engine.inputNode.removeTap(onBus: 0)
            try? self.startEngine()
        }
    }

    private func startEngine() throws {
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else { throw RecorderError.noMicrophone }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            self?.onBuffer?(buffer)
        }
        engine.prepare()
        try engine.start()
    }

    func stop() {
        onBuffer = nil
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
        configObserver = nil
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }
}
