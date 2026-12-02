import Foundation
import RecordmeCore

extension Notification.Name {
    /// Posted when a recording's files or status change on disk.
    static let recordmeLibraryChanged = Notification.Name("RecordmeLibraryChanged")
    /// Posted when a finalized recording is ready for transcription.
    static let recordmeRecordingQueued = Notification.Name("RecordmeRecordingQueued")
}

/// Works through the transcription queue one recording at a time, entirely on-device.
/// T-02-03, T-02-04, REQ-TRN-001..005, REQ-TRN-009
@MainActor
final class TranscriptionService: ObservableObject {
    @Published private(set) var currentTitle: String?
    @Published private(set) var currentID: UUID?
    @Published private(set) var progress: Double = 0
    @Published private(set) var phase: String = ""

    let settings: TranscriptionSettings
    private let layout: RecordingLayout
    private var store: ManifestStore { ManifestStore(layout: layout) }
    private var worker: Task<Void, Never>?
    private var whisper: WhisperKitEngine?
    private var observer: NSObjectProtocol?

    var isWorking: Bool { worker != nil }

    init(layout: RecordingLayout = .default(), settings: TranscriptionSettings) {
        self.layout = layout
        self.settings = settings
        observer = NotificationCenter.default.addObserver(forName: .recordmeRecordingQueued, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.settings.autoTranscribe else { return }
                self.processQueue()
            }
        }
        if settings.autoTranscribe { processQueue() }
    }

    /// Re-run with the current engine and language settings. REQ-TRN-009
    func retranscribe(_ id: UUID) {
        guard let manifest = try? store.read(id), manifest.status != .recording, manifest.status != .finalizing else { return }
        try? store.write(TranscriptionPlanner.requeue(manifest))
        notifyLibrary()
        processQueue()
    }

    func processQueue() {
        guard worker == nil else { return }
        worker = Task { [weak self] in
            while let self, let next = TranscriptionPlanner.pending(self.store.all()).first {
                await self.transcribe(next)
            }
            self?.worker = nil
            self?.currentTitle = nil
            self?.currentID = nil
            self?.phase = ""
        }
    }

    private func transcribe(_ queued: RecordingManifest) async {
        var manifest = queued
        manifest.status = .transcribing
        manifest.transcriptionAttempts = (manifest.transcriptionAttempts ?? 0) + 1
        manifest.transcriptionError = nil
        try? store.write(manifest)
        notifyLibrary()
        currentTitle = manifest.title
        currentID = manifest.id
        progress = 0

        do {
            let (engine, localeID) = try await selectEngine()
            phase = "Preparing \(engine.id == .speechAnalyzer ? "Apple speech model" : "Whisper model")…"
            try await engine.prepare(localeIdentifier: localeID ?? Locale.current.identifier)

            let tracks = manifest.tracks.filter { $0.finalFileName != nil }
            let totalSeconds = max(1, tracks.reduce(0) { $0 + $1.sealedDuration })
            var doneSeconds: TimeInterval = 0
            var outputs: [TrackTranscript] = []

            for track in tracks {
                guard let name = track.finalFileName else { continue }
                let url = layout.recordingDirectory(manifest.id).appendingPathComponent(name)
                phase = track.kind == .microphone ? "Transcribing your mic…" : "Transcribing remote audio…"

                var segments: [Segment] = []
                let silent = await Task.detached(priority: .utility) { AudioActivity.isSilent(url) }.value
                if !silent {
                    let options = TranscriptionOptions(localeIdentifier: localeID, speakerID: UUID())
                    for try await segment in engine.transcribe(file: url, options: options) {
                        segments.append(segment)
                        progress = min(0.99, (doneSeconds + segment.end) / totalSeconds)
                    }
                }
                doneSeconds += track.sealedDuration
                outputs.append(TrackTranscript(kind: track.kind, fileName: name, offset: track.startOffset, segments: segments))
            }

            let built = TranscriptBuilder.build(manifest: manifest, tracks: outputs, engine: engine.id.rawValue,
                                                localeIdentifier: localeID ?? "auto", suppressEcho: settings.suppressEcho)
            try store.writeTranscript(built.recording)

            manifest.status = .completed
            manifest.transcriptionEngine = engine.id.rawValue
            manifest.transcriptionLocale = localeID ?? "auto"
            manifest.notes.removeAll { $0.hasPrefix("echo:") }
            if built.echoSegmentsRemoved > 0 {
                manifest.notes.append("echo: \(built.echoSegmentsRemoved) mic segment(s) matched remote audio and were attributed to Remote only")
            }
        } catch {
            manifest.status = .needsRetry
            manifest.transcriptionError = error.localizedDescription
            NSLog("Recordme: transcription failed for \(manifest.id): \(String(describing: error))")
        }
        manifest.updatedAt = Date()
        try? store.write(manifest)
        progress = 1
        notifyLibrary()
        if manifest.status == .completed {
            NotificationCenter.default.post(name: .recordmeTranscriptUpdated, object: manifest.id)
        }
    }

    /// Apple SpeechAnalyzer when available and the language is supported, otherwise WhisperKit. ADR 0003
    private func selectEngine() async throws -> (TranscriptionEngine, String?) {
        let localeID = settings.localeIdentifier
        if settings.engine != .whisper, let apple = await appleEngine(localeID) {
            return (apple, localeID ?? Locale.current.identifier)
        }
        if settings.engine == .apple {
            throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey:
                "Apple on-device speech needs macOS 26 and a supported language. Choose Whisper or Automatic in Settings."])
        }
        if whisper?.model != settings.whisperModel {
            whisper = WhisperKitEngine(model: settings.whisperModel,
                                       modelDirectory: layout.root.appendingPathComponent("Models", isDirectory: true))
        }
        return (whisper!, localeID)
    }

    private func appleEngine(_ localeID: String?) async -> TranscriptionEngine? {
        #if compiler(>=6.2)
        if #available(macOS 26.0, *), SpeechAnalyzerEngine.isAvailable {
            let engine = SpeechAnalyzerEngine()
            if await engine.supports(localeIdentifier: localeID ?? Locale.current.identifier) { return engine }
        }
        #endif
        return nil
    }

    private func notifyLibrary() {
        NotificationCenter.default.post(name: .recordmeLibraryChanged, object: nil)
    }
}
