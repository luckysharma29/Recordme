import AVFoundation
import CoreAudio
import RecordmeCore

/// System audio via Core Audio process taps (macOS 14.2+). ADR 0002, REQ-CAP-001, REQ-CAP-002
///
/// Creates a private tap on the selected processes (or every process except Recordme),
/// wraps it in a private aggregate device and reads it with an IO proc.
final class ProcessTapSource: AudioSource {
    let kind: TrackKind = .system
    let scope: CaptureScope
    private(set) var name = "System audio"

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private let queue = DispatchQueue(label: "recordme.tap.io", qos: .userInteractive)

    init(scope: CaptureScope) {
        self.scope = scope
    }

    deinit { stop() }

    func start(onBuffer: @escaping (AVAudioPCMBuffer) -> Void) async throws {
        let processes = try AudioProcess.all()
        let description: CATapDescription
        switch scope {
        case .microphoneOnly:
            throw RecorderError.invalidScope
        case .allSystemAudio:
            let own = processes.filter { $0.pid == getpid() }.map { NSNumber(value: $0.objectID) }
            description = CATapDescription(stereoGlobalTapButExcludeProcesses: own)
            name = "All system audio"
        case .apps:
            let targets = processes.filter { scope.includes(bundleID: $0.bundleID) }
            guard !targets.isEmpty else { throw RecorderError.appNotRunning(scope.label) }
            description = CATapDescription(stereoMixdownOfProcesses: targets.map { NSNumber(value: $0.objectID) })
            name = scope.label
        }
        description.uuid = UUID()
        description.muteBehavior = .unmuted
        description.isPrivate = true
        description.name = "Recordme tap"

        try check(AudioHardwareCreateProcessTap(description, &tapID), "Create process tap")

        var asbd = try CA.read(tapID, kAudioTapPropertyFormat, initial: AudioStreamBasicDescription())
        guard let format = AVAudioFormat(streamDescription: &asbd) else {
            stop()
            throw RecorderError.unsupportedFormat
        }

        let outputUID = try CA.deviceUID(try CA.defaultOutputDevice)
        let aggregate: [String: Any] = [
            kAudioAggregateDeviceNameKey: "Recordme Capture",
            kAudioAggregateDeviceUIDKey: "com.recordme.capture.\(UUID().uuidString)",
            kAudioAggregateDeviceMainSubDeviceKey: outputUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            kAudioAggregateDeviceTapAutoStartKey: true,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
            kAudioAggregateDeviceTapListKey: [[
                kAudioSubTapDriftCompensationKey: true,
                kAudioSubTapUIDKey: description.uuid.uuidString,
            ]],
        ]
        do {
            try check(AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &aggregateID), "Create aggregate device")
            try check(AudioDeviceCreateIOProcIDWithBlock(&ioProcID, aggregateID, queue) { _, inInputData, _, _, _ in
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, bufferListNoCopy: inInputData, deallocator: nil) else { return }
                onBuffer(buffer)
            }, "Create IO proc")
            try check(AudioDeviceStart(aggregateID, ioProcID), "Start aggregate device")
        } catch {
            stop()
            // Most common cause: System Audio Recording permission not granted.
            throw RecorderError.systemAudioUnavailable(error.localizedDescription)
        }
    }

    func stop() {
        if aggregateID != kAudioObjectUnknown {
            if let ioProcID {
                AudioDeviceStop(aggregateID, ioProcID)
                AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
            }
            AudioHardwareDestroyAggregateDevice(aggregateID)
        }
        ioProcID = nil
        aggregateID = AudioObjectID(kAudioObjectUnknown)
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
        }
        tapID = AudioObjectID(kAudioObjectUnknown)
    }
}
