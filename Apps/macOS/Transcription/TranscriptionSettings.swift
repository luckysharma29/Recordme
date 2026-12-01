import Foundation
import RecordmeCore

/// User choices for transcription, persisted in UserDefaults. REQ-TRN-005, REQ-TRN-009
final class TranscriptionSettings: ObservableObject {
    enum EnginePreference: String, CaseIterable, Identifiable {
        case automatic, apple, whisper
        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .automatic: return "Automatic (Apple, Whisper if unavailable)"
            case .apple: return "Apple on-device speech (macOS 26+)"
            case .whisper: return "Whisper on-device"
            }
        }
    }

    /// Locales offered in Settings. "auto" uses the Mac's language for Apple and language detection for Whisper.
    static let languages: [(id: String, name: String)] = [
        ("auto", "Automatic"),
        ("en-US", "English (US)"),
        ("en-GB", "English (UK)"),
        ("en-IN", "English (India)"),
        ("en-AU", "English (Australia)"),
        ("hi-IN", "Hindi"),
        ("es-ES", "Spanish"),
        ("fr-FR", "French"),
        ("de-DE", "German"),
        ("pt-BR", "Portuguese (Brazil)"),
        ("ja-JP", "Japanese"),
        ("zh-CN", "Chinese (Mandarin)"),
    ]

    private let defaults: UserDefaults

    @Published var engine: EnginePreference { didSet { defaults.set(engine.rawValue, forKey: "engine") } }
    @Published var language: String { didSet { defaults.set(language, forKey: "language") } }
    @Published var whisperModel: WhisperKitEngine.Model { didSet { defaults.set(whisperModel.rawValue, forKey: "whisperModel") } }
    @Published var suppressEcho: Bool { didSet { defaults.set(suppressEcho, forKey: "suppressEcho") } }
    @Published var autoTranscribe: Bool { didSet { defaults.set(autoTranscribe, forKey: "autoTranscribe") } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        engine = EnginePreference(rawValue: defaults.string(forKey: "engine") ?? "") ?? .automatic
        language = defaults.string(forKey: "language") ?? "auto"
        whisperModel = WhisperKitEngine.Model(rawValue: defaults.string(forKey: "whisperModel") ?? "") ?? .turbo
        suppressEcho = defaults.object(forKey: "suppressEcho") as? Bool ?? true
        autoTranscribe = defaults.object(forKey: "autoTranscribe") as? Bool ?? true
    }

    /// nil means automatic.
    var localeIdentifier: String? { language == "auto" ? nil : language }
}
