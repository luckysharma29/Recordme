// Apple SpeechAnalyzer engine (macOS 26+). ADR 0003, REQ-TRN-001..005
// Compiled only with the Swift 6.2+ toolchain (Xcode 26) that ships the API.
#if compiler(>=6.2)
import AVFoundation
import CoreMedia
import Foundation
import RecordmeCore
import Speech

enum SpeechAnalyzerError: LocalizedError {
    case unsupportedLocale(String)

    var errorDescription: String? {
        switch self {
        case .unsupportedLocale(let id): return "Apple speech recognition does not support \(id) on this Mac."
        }
    }
}

@available(macOS 26.0, *)
struct SpeechAnalyzerEngine: TranscriptionEngine {
    let id = EngineID.speechAnalyzer

    static var isAvailable: Bool { SpeechTranscriber.isAvailable }

    static func resolve(_ identifier: String?) async -> Locale? {
        let requested = Locale(identifier: identifier ?? Locale.current.identifier)
        return await SpeechTranscriber.supportedLocale(equivalentTo: requested)
    }

    func supports(localeIdentifier: String) async -> Bool {
        await Self.resolve(localeIdentifier) != nil
    }

    func prepare(localeIdentifier: String) async throws {
        guard let locale = await Self.resolve(localeIdentifier) else {
            throw SpeechAnalyzerError.unsupportedLocale(localeIdentifier)
        }
        try await Self.installAssets(for: Self.makeTranscriber(locale))
    }

    func transcribe(file: URL, options: TranscriptionOptions) -> AsyncThrowingStream<Segment, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    guard let locale = await Self.resolve(options.localeIdentifier) else {
                        throw SpeechAnalyzerError.unsupportedLocale(options.localeIdentifier ?? Locale.current.identifier)
                    }
                    let transcriber = Self.makeTranscriber(locale)
                    try await Self.installAssets(for: transcriber)

                    let analyzer = SpeechAnalyzer(modules: [transcriber])
                    let reader = Task {
                        for try await result in transcriber.results where result.isFinal {
                            if let segment = Self.segment(from: result, speakerID: options.speakerID) {
                                continuation.yield(segment)
                            }
                        }
                    }
                    let audio = try AVAudioFile(forReading: file)
                    if let end = try await analyzer.analyzeSequence(from: audio) {
                        try await analyzer.finalizeAndFinish(through: end)
                    } else {
                        await analyzer.cancelAndFinishNow()
                    }
                    try await reader.value
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private static func makeTranscriber(_ locale: Locale) -> SpeechTranscriber {
        SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: [.audioTimeRange, .transcriptionConfidence]
        )
    }

    /// Downloads the on-device model for the locale the first time it is used.
    private static func installAssets(for transcriber: SpeechTranscriber) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }

    /// One final result becomes one segment, text untouched. Word timings come from the
    /// `audioTimeRange` attribute on each run of the attributed text.
    private static func segment(from result: SpeechTranscriber.Result, speakerID: UUID) -> Segment? {
        let text = String(result.text.characters)
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }

        var words: [Word] = []
        var confidences: [Double] = []
        for run in result.text.runs {
            let piece = String(result.text[run.range].characters).trimmingCharacters(in: .whitespaces)
            if let confidence = run.transcriptionConfidence { confidences.append(confidence) }
            guard !piece.isEmpty, let range = run.audioTimeRange else { continue }
            words.append(Word(start: range.start.seconds, end: range.end.seconds, text: piece,
                              confidence: run.transcriptionConfidence))
        }
        return Segment(
            start: result.range.start.seconds,
            end: result.range.end.seconds,
            speakerID: speakerID,
            text: text,
            words: words,
            confidence: confidences.isEmpty ? nil : confidences.reduce(0, +) / Double(confidences.count)
        )
    }
}
#endif
