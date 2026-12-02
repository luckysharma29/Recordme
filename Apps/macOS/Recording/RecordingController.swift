import AVFoundation
import AppKit
import Combine
import RecordmeCore

/// Orchestrates one recording at a time: sources, track writers, manifest and finalization.
/// REQ-CAP-001..006, design 3.4
@MainActor
final class RecordingController: ObservableObject {
    @Published private(set) var state: SessionState = .idle
    @Published private(set) var elapsed: TimeInterval = 0
    @Published private(set) var micLevel: Float = 0
    @Published private(set) var systemLevel: Float = 0
    @Published private(set) var activeSourceNames: [String] = []
    @Published private(set) var warning: String?
    @Published var errorMessage: String?
    @Published private(set) var recordings: [RecordingManifest] = []
    @Published var scope: CaptureScope {
        didSet { UserDefaults.standard.set(try? JSONEncoder().encode(scope), forKey: Keys.scope) }
    }
    @Published var consentAccepted: Bool {
        didSet { UserDefaults.standard.set(consentAccepted, forKey: Keys.consent) }
    }

    let layout: RecordingLayout
    private var store: ManifestStore { ManifestStore(layout: layout) }

    private var machine = RecordingStateMachine()
    private var manifest: RecordingManifest?
    private var sources: [AudioSource] = []
    private var writers: [TrackKind: ChunkedTrackWriter] = [:]
    private var meterTimer: Timer?
    private var startedAt = Date()
    private var pausedAt: Date?
    private var pausedTotal: TimeInterval = 0
    private var libraryObserver: NSObjectProtocol?

    private enum Keys {
        static let scope = "captureScope"
        static let consent = "consentAccepted"
    }

    init(layout: RecordingLayout = .default()) {
        self.layout = layout
        if let data = UserDefaults.standard.data(forKey: Keys.scope),
           let saved = try? JSONDecoder().decode(CaptureScope.self, from: data) {
            scope = saved
        } else {
            scope = .allSystemAudio
        }
        consentAccepted = UserDefaults.standard.bool(forKey: Keys.consent)
        libraryObserver = NotificationCenter.default.addObserver(forName: .recordmeLibraryChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.refreshLibrary() }
        }
        try? FileManager.default.createDirectory(at: layout.recordingsDirectory, withIntermediateDirectories: true)
        recoverInterruptedRecordings()
    }

    var isRecording: Bool { state == .recording || state == .paused || state == .recovering }
    var isBusy: Bool { state == .preparing || state == .finalizing }

    // MARK: Commands

    func start() async {
        guard !isRecording, !isBusy else { return }
        errorMessage = nil
        warning = nil
        machine = RecordingStateMachine()
        apply(.start)

        let id = UUID()
        let now = Date()
        var trackKinds: [TrackKind] = [.microphone]
        if scope.capturesSystemAudio { trackKinds.append(.system) }

        var manifest = RecordingManifest(
            id: id,
            title: Self.defaultTitle(now, scope: scope),
            source: scope.recordingSource,
            captureScope: scope.label,
            startedAt: now,
            tracks: trackKinds.map { .init(kind: $0, sampleRate: ChunkedTrackWriter.sampleRate) }
        )
        do {
            try layout.createDirectories(for: id, tracks: trackKinds)
            try store.write(manifest)
        } catch {
            fail("Could not create recording folder: \(error.localizedDescription)")
            return
        }
        self.manifest = manifest

        var started: [AudioSource] = []
        var problems: [String] = []

        let mic = MicSource()
        if await startSource(mic, recordingID: id) { started.append(mic) } else { problems.append(lastStartError) }

        if scope.capturesSystemAudio {
            if let system = await startSystemAudio(recordingID: id) {
                started.append(system)
            } else {
                problems.append(lastStartError)
            }
        }

        guard !started.isEmpty else {
            try? store.delete(id)
            self.manifest = nil
            fail(problems.first ?? RecorderError.noSourcesStarted.localizedDescription)
            return
        }

        // Drop tracks that never started so finalization does not expect them.
        manifest.tracks.removeAll { track in !started.contains { $0.kind == track.kind } }
        manifest.notes = problems
        self.manifest = manifest
        try? store.write(manifest)

        sources = started
        activeSourceNames = started.map(\.name)
        warning = problems.isEmpty ? nil : problems.joined(separator: "\n")
        startedAt = now
        pausedTotal = 0
        pausedAt = nil
        apply(.sourcesStarted)
        startMeters()
        refreshLibrary()
    }

    func pause() {
        guard state == .recording else { return }
        writers.values.forEach { $0.setPaused(true) }
        pausedAt = Date()
        apply(.pause)
    }

    func resume() {
        guard state == .paused else { return }
        writers.values.forEach { $0.setPaused(false) }
        if let pausedAt { pausedTotal += Date().timeIntervalSince(pausedAt) }
        pausedAt = nil
        apply(.resume)
    }

    func stop() async {
        guard isRecording, let id = manifest?.id else { return }
        sources.forEach { $0.stop() }
        sources = []
        stopMeters()
        apply(.stop)

        let writers = Array(self.writers.values)
        self.writers = [:]
        let layout = self.layout
        let result: Result<RecordingManifest, Error> = await Task.detached(priority: .userInitiated) {
            writers.forEach { $0.finish() }
            return Result { try RecordingFinalizer(layout: layout).finalize(id) }
        }.value

        manifest = nil
        activeSourceNames = []
        micLevel = 0
        systemLevel = 0
        switch result {
        case .success:
            NotificationCenter.default.post(name: .recordmeRecordingQueued, object: nil)
        case .failure(let error):
            errorMessage = "Saved the raw audio but could not finish the file: \(error.localizedDescription). It will be retried on next launch."
        }
        apply(.chunksSealed)
        apply(.transcriptionFinished) // Transcription arrives in Milestone 2; recording is queued.
        machine = RecordingStateMachine()
        state = machine.state
        refreshLibrary()
    }

    func toggle() async {
        if isRecording { await stop() } else { await start() }
    }

    func copyConsentMessage() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(ConsentMessage.default, forType: .string)
    }

    func refreshLibrary() {
        recordings = store.all()
    }

    /// Removes audio, transcript and manifest. REQ-LIB-005
    func delete(_ id: UUID) {
        guard id != manifest?.id else { return }
        try? store.delete(id)
        transcriptCache[id] = nil
        refreshLibrary()
    }

    func reveal(_ id: UUID) {
        NSWorkspace.shared.activateFileViewerSelecting([layout.recordingDirectory(id)])
    }

    func transcript(_ id: UUID) -> Recording? {
        try? store.readTranscript(id)
    }

    // MARK: Library editing and search (Milestone 3)

    /// A seek requested from search results, consumed by the transcript window.
    @Published var pendingSeek: (id: UUID, time: TimeInterval)?

    private var transcriptCache: [UUID: (updatedAt: Date, recording: Recording)] = [:]

    func manifest(_ id: UUID) -> RecordingManifest? {
        recordings.first { $0.id == id } ?? (try? store.read(id))
    }

    /// Saves edits such as speaker renames. REQ-TRN-010
    func saveTranscript(_ recording: Recording) {
        do {
            try store.writeTranscript(recording)
            transcriptCache[recording.id] = nil
            NotificationCenter.default.post(name: .recordmeLibraryChanged, object: nil)
            NotificationCenter.default.post(name: .recordmeTranscriptUpdated, object: recording.id)
        } catch {
            errorMessage = "Could not save transcript: \(error.localizedDescription)"
        }
    }

    func rename(_ id: UUID, to title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var manifest = try? store.read(id) else { return }
        manifest.title = trimmed
        manifest.updatedAt = Date()
        try? store.write(manifest)
        if var transcript = try? store.readTranscript(id) {
            transcript.rename(to: trimmed)
            try? store.writeTranscript(transcript)
            NotificationCenter.default.post(name: .recordmeTranscriptUpdated, object: id)
        }
        transcriptCache[id] = nil
        refreshLibrary()
    }

    /// Search every finished transcript. Transcripts are cached until their recording changes. REQ-LIB-003
    func search(_ query: String) -> (hits: [TranscriptHit], total: Int) {
        var transcripts: [Recording] = []
        for manifest in recordings where manifest.status == .completed {
            if let cached = transcriptCache[manifest.id], cached.updatedAt == manifest.updatedAt {
                transcripts.append(cached.recording)
            } else if let loaded = try? store.readTranscript(manifest.id) {
                transcriptCache[manifest.id] = (manifest.updatedAt, loaded)
                transcripts.append(loaded)
            }
        }
        return TranscriptSearch.search(transcripts, query: query)
    }

    func trackFiles(_ id: UUID) -> [RecordingAudio.TrackFile] {
        guard let manifest = manifest(id) else { return [] }
        return RecordingAudio.trackFiles(manifest, layout: layout)
    }

    /// Writes the transcript as Markdown to a temporary file for sharing and drag-and-drop. REQ-EXP-003
    func shareableTranscriptFile(_ id: UUID) -> URL? {
        guard let recording = transcript(id),
              let markdown = try? TranscriptExporter.export(recording, as: .markdown) else { return nil }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Recordme Share", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("\(RecordingAudio.safeFileName(recording.title)).md")
        do {
            try markdown.write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            return nil
        }
    }

    func audioURL(_ manifest: RecordingManifest, track: TrackKind) -> URL? {
        guard let name = manifest.tracks.first(where: { $0.kind == track })?.finalFileName else { return nil }
        return layout.recordingDirectory(manifest.id).appendingPathComponent(name)
    }

    // MARK: Sources

    private var lastStartError = ""

    private func makeWriter(_ kind: TrackKind, recordingID: UUID) -> ChunkedTrackWriter {
        let writer = ChunkedTrackWriter(kind: kind, recordingID: recordingID, layout: layout) { [weak self] kind, frames in
            Task { @MainActor in self?.chunkSealed(kind, frames: frames) }
        }
        writers[kind] = writer
        return writer
    }

    private func startSource(_ source: AudioSource, recordingID: UUID) async -> Bool {
        let writer = writers[source.kind] ?? makeWriter(source.kind, recordingID: recordingID)
        do {
            try await source.start { buffer in writer.enqueue(buffer) }
            return true
        } catch {
            lastStartError = error.localizedDescription
            return false
        }
    }

    /// Process tap first, ScreenCaptureKit as fallback. ADR 0002
    private func startSystemAudio(recordingID: UUID) async -> AudioSource? {
        let tap = ProcessTapSource(scope: scope)
        if await startSource(tap, recordingID: recordingID) { return tap }
        let tapError = lastStartError
        let sck = ScreenCaptureAudioSource(scope: scope)
        if await startSource(sck, recordingID: recordingID) { return sck }
        lastStartError = tapError
        return nil
    }

    private func chunkSealed(_ kind: TrackKind, frames: Int64) {
        guard var manifest, manifest.status == .recording else { return }
        manifest.recordSealedChunk(track: kind, frames: frames, at: Date())
        self.manifest = manifest
        try? store.write(manifest)
    }

    // MARK: Meters and elapsed time

    private func startMeters() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func stopMeters() {
        meterTimer?.invalidate()
        meterTimer = nil
    }

    private func tick() {
        micLevel = state == .recording ? AudioLevel.meterValue(rms: writers[.microphone]?.level ?? 0) : 0
        systemLevel = state == .recording ? AudioLevel.meterValue(rms: writers[.system]?.level ?? 0) : 0
        let pausedNow = pausedAt.map { Date().timeIntervalSince($0) } ?? 0
        elapsed = Date().timeIntervalSince(startedAt) - pausedTotal - pausedNow
    }

    // MARK: State

    private func apply(_ event: SessionEvent) {
        if machine.handle(event) { state = machine.state }
    }

    private func fail(_ message: String) {
        apply(.failure)
        errorMessage = message
        machine = RecordingStateMachine()
        state = machine.state
        writers = [:]
    }

    /// Finalizes recordings left behind by a crash or forced quit. NFR-04
    private func recoverInterruptedRecordings() {
        let pending = store.pendingRecovery()
        let layout = self.layout
        guard !pending.isEmpty else {
            refreshLibrary()
            return
        }
        Task.detached(priority: .utility) {
            for manifest in pending {
                _ = try? RecordingFinalizer(layout: layout).finalize(manifest.id)
            }
            await MainActor.run {
                self.refreshLibrary()
                NotificationCenter.default.post(name: .recordmeRecordingQueued, object: nil)
            }
        }
    }

    static func defaultTitle(_ date: Date, scope: CaptureScope) -> String {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        let prefix: String
        switch scope {
        case .microphoneOnly: prefix = "In-person"
        case .allSystemAudio: prefix = "Call"
        case .apps(let apps) where apps.count == 1: prefix = apps.first!.displayName
        case .apps: prefix = "Call"
        }
        return "\(prefix) \(formatter.string(from: date))"
    }
}
