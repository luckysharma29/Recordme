import Foundation

/// Meeting apps whose audio can be captured on macOS. REQ-CAP-002
public enum MeetingApp: String, Codable, Sendable, CaseIterable, Identifiable {
    case teams, zoom, browser

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .teams: return "Microsoft Teams"
        case .zoom: return "Zoom"
        case .browser: return "Browser (Google Meet, Teams web)"
        }
    }

    /// Bundle ID prefixes. Prefixes also match helper processes such as
    /// `com.google.Chrome.helper` that actually own the audio output.
    public var bundleIDPrefixes: [String] {
        switch self {
        case .teams: return ["com.microsoft.teams"]
        case .zoom: return ["us.zoom."]
        case .browser:
            return [
                "com.google.Chrome",
                "com.apple.Safari",
                "com.apple.WebKit",
                "com.microsoft.edgemac",
                "company.thebrowser.Browser",
                "org.mozilla.firefox",
                "com.brave.Browser",
            ]
        }
    }

    public var recordingSource: RecordingSource {
        switch self {
        case .teams: return .teams
        case .zoom: return .zoom
        case .browser: return .meet
        }
    }

    public func matches(bundleID: String) -> Bool {
        bundleIDPrefixes.contains { bundleID.hasPrefix($0) }
    }

    public static func app(forBundleID bundleID: String) -> MeetingApp? {
        allCases.first { $0.matches(bundleID: bundleID) }
    }
}

/// What system audio a recording captures.
public enum CaptureScope: Codable, Sendable, Hashable {
    /// Every app's output except Recordme itself. Default, works for any meeting app.
    case allSystemAudio
    /// Only the selected apps' output.
    case apps(Set<MeetingApp>)
    /// Microphone only (in-person meeting).
    case microphoneOnly

    public var capturesSystemAudio: Bool {
        if case .microphoneOnly = self { return false }
        return true
    }

    public var label: String {
        switch self {
        case .allSystemAudio: return "All system audio"
        case .microphoneOnly: return "Microphone only"
        case .apps(let apps):
            return apps.sorted { $0.rawValue < $1.rawValue }.map(\.displayName).joined(separator: ", ")
        }
    }

    public var recordingSource: RecordingSource {
        switch self {
        case .allSystemAudio: return .other
        case .microphoneOnly: return .inPerson
        case .apps(let apps): return apps.count == 1 ? apps.first!.recordingSource : .other
        }
    }

    public func includes(bundleID: String) -> Bool {
        switch self {
        case .allSystemAudio: return true
        case .microphoneOnly: return false
        case .apps(let apps): return apps.contains { $0.matches(bundleID: bundleID) }
        }
    }
}

/// Text the user can paste into meeting chat. REQ-PRV-004
public enum ConsentMessage {
    public static let `default` =
        "Heads up: I'm recording this meeting's audio for my own notes and transcript. Let me know if you'd prefer I didn't."

    public static let legalNotice =
        "Recording laws differ by country and state. Some places require everyone on a call to agree before it is recorded. You are responsible for telling participants and getting consent where required."
}
