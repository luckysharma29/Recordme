import Foundation

enum RecorderError: LocalizedError, Equatable {
    case microphonePermissionDenied
    case noMicrophone
    case systemAudioUnavailable(String)
    case appNotRunning(String)
    case invalidScope
    case unsupportedFormat
    case alreadyRecording
    case noSourcesStarted

    var errorDescription: String? {
        switch self {
        case .microphonePermissionDenied:
            return "Microphone access is off. Turn it on in System Settings > Privacy & Security > Microphone."
        case .noMicrophone:
            return "No microphone input is available."
        case .systemAudioUnavailable(let detail):
            return "Could not capture system audio. Allow Recordme under System Settings > Privacy & Security > Screen & System Audio Recording. (\(detail))"
        case .appNotRunning(let app):
            return "\(app) is not running. Start the call first, or record All system audio."
        case .invalidScope:
            return "This capture scope has no system audio."
        case .unsupportedFormat:
            return "The audio device uses an unsupported format."
        case .alreadyRecording:
            return "A recording is already in progress."
        case .noSourcesStarted:
            return "Neither the microphone nor system audio could be started."
        }
    }
}
