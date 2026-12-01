import Foundation
import RecordmeCore
import WhisperKit

/// On-device Whisper via WhisperKit (CoreML). Fallback for macOS before 26 and for
/// languages Apple does not cover. ADR 0003, T-02-02
final class WhisperKitEngine: TranscriptionEngine, @unchecked Sendable {
    enum Model: String, CaseIterable, Identifiable {
        case turbo = "openai_whisper-large-v3-v20240930_turbo"
        case small = "openai_whisper-small"

        var id: String { rawValue }
        var displayName: String {
            switch self {
            case .turbo: return "Large v3 Turbo (best accuracy, about 1.6 GB)"
            case .small: return "Small (faster, about 500 MB)"
            }
        }
    }

    let id = EngineID.whisperKit
    let model: Model
    let modelDirectory: URL
    private var pipeline: WhisperKit?
    private let lock = NSLock()

    init(model: Model, modelDirectory: URL) {
        self.model = model
        self.modelDirectory = modelDirectory
    }

    func supports(localeIdentifier: String) async -> Bool { true }

    func prepare(localeIdentifier: String) async throws {
        _ = try await loadedPipeline()
    }

    /// Downloads the model from Hugging Face on first use into Application Support, then loads it.
    private func loadedPipeline() async throws -> WhisperKit {
        if let existing = lock.withLock({ pipeline }) { return existing }
        try FileManager.default.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        let config = WhisperKitConfig(model: model.rawValue, downloadBase: modelDirectory,
                                      verbose: false, prewarm: true, load: true, download: true)
        let loaded = try await WhisperKit(config)
        lock.withLock { pipeline = loaded }
        return loaded
    }

    func transcribe(file: URL, options: TranscriptionOptions) -> AsyncThrowingStream<Segment, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let pipe = try await loadedPipeline()
                    var decode = DecodingOptions()
                    if let identifier = options.localeIdentifier {
                        decode.language = Locale(identifier: identifier).language.languageCode?.identifier
                        decode.detectLanguage = false
                    } else {
                        decode.detectLanguage = true // REQ-TRN-005 auto-detect
                    }
                    decode.wordTimestamps = options.wordTimestamps
                    decode.skipSpecialTokens = true
                    decode.chunkingStrategy = .vad

                    let results = try await pipe.transcribe(audioPath: file.path, decodeOptions: decode)
                    for result in results {
                        for s in result.segments {
                            // Whisper prefixes a space; trimming edges is layout, not a content change.
                            let text = s.text.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !text.isEmpty else { continue }
                            let words = (s.words ?? []).map {
                                Word(start: TimeInterval($0.start), end: TimeInterval($0.end),
                                     text: $0.word.trimmingCharacters(in: .whitespaces),
                                     confidence: Double($0.probability))
                            }
                            continuation.yield(Segment(start: TimeInterval(s.start), end: TimeInterval(s.end),
                                                       speakerID: options.speakerID, text: text, words: words,
                                                       confidence: Double(exp(s.avgLogprob))))
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
