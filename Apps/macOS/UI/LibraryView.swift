import RecordmeCore
import SwiftUI
import UniformTypeIdentifiers

/// Library: recordings with transcript status, search across all transcripts, rename,
/// drag a transcript out. REQ-LIB-001, REQ-LIB-003, REQ-LIB-005, REQ-EXP-003
struct LibraryView: View {
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var transcriber: TranscriptionService
    @Environment(\.openWindow) private var openWindow
    @State private var selection: UUID?
    @State private var query = ""
    @State private var renaming: RecordingManifest?
    @State private var newTitle = ""
    @State private var deleting: RecordingManifest?

    var body: some View {
        Group {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                table
            } else {
                SearchResultsView(query: query) { hit in open(hit.recordingID, at: hit.start) }
            }
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Search all transcripts")
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                RecorderBar()
                Divider()
            }
            .background(.bar)
        }
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { recorder.refreshLibrary() }
            SettingsLink { Label("Settings", systemImage: "gear") }
        }
        .onAppear { recorder.refreshLibrary() }
        .alert("Rename recording", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $newTitle)
            Button("Rename") {
                if let id = renaming?.id { recorder.rename(id, to: newTitle) }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete \"\(deleting?.title ?? "")\"?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Delete recording and transcript", role: .destructive) {
                if let id = deleting?.id { recorder.delete(id) }
                deleting = nil
            }
        } message: {
            Text("The audio and transcript are removed from this Mac. This cannot be undone.")
        }
    }

    private var table: some View {
        Table(of: RecordingManifest.self, selection: $selection) {
            TableColumn("Title", value: \.title)
            TableColumn("Date") { Text($0.startedAt, format: .dateTime.day().month().year().hour().minute()) }
                .width(150)
            TableColumn("Duration") { Text(TimeFormat.clock($0.duration)).monospacedDigit() }
                .width(70)
            TableColumn("Capture", value: \.captureScope)
            TableColumn("Transcript") { m in
                RecordingStatusRow(manifest: m, showTitle: false)
            }
            .width(min: 220, ideal: 300)
        } rows: {
            ForEach(recorder.recordings) { manifest in
                // Drag a row to Finder, Mail or Notes to get the transcript as Markdown,
                // or the recording folder if there is no transcript yet.
                TableRow(manifest)
                    .draggable(dragURL(for: manifest))
            }
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let manifest = recorder.recordings.first(where: { $0.id == id }) {
                menu(for: manifest)
            }
        } primaryAction: { ids in
            if let id = ids.first, recorder.recordings.first(where: { $0.id == id })?.status == .completed {
                open(id)
            }
        }
        .onDeleteCommand {
            if let id = selection { deleting = recorder.recordings.first { $0.id == id } }
        }
        .overlay {
            if recorder.recordings.isEmpty {
                ContentUnavailableView("No recordings yet", systemImage: "waveform",
                                       description: Text("Press Start recording above. Your recordings and transcripts appear here."))
            }
        }
    }

    private func dragURL(for manifest: RecordingManifest) -> URL {
        if manifest.status == .completed, let url = recorder.shareableTranscriptFile(manifest.id) { return url }
        return recorder.layout.recordingDirectory(manifest.id)
    }

    private func open(_ id: UUID, at time: TimeInterval? = nil) {
        if let time { recorder.pendingSeek = (id, time) }
        openWindow(id: "transcript", value: id)
    }

    @ViewBuilder
    private func menu(for manifest: RecordingManifest) -> some View {
        if manifest.status == .completed {
            Button("Open transcript") { open(manifest.id) }
            if let transcript = recorder.transcript(manifest.id) {
                ExportMenu(recording: transcript, audio: recorder.trackFiles(manifest.id))
            }
            Divider()
        }
        Button("Rename…") {
            newTitle = manifest.title
            renaming = manifest
        }
        Button("Show in Finder") { recorder.reveal(manifest.id) }
        if [.completed, .needsRetry, .queued].contains(manifest.status) {
            Button(manifest.status == .completed ? "Transcribe again (current settings)" : "Transcribe now") {
                transcriber.retranscribe(manifest.id)
            }
            .disabled(transcriber.isWorking && manifest.status != .queued)
        }
        Divider()
        Button("Delete…", role: .destructive) { deleting = manifest }
    }
}

/// Matches across all transcripts, grouped by recording. Click to open at that moment.
private struct SearchResultsView: View {
    let query: String
    let onOpen: (TranscriptHit) -> Void
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        let result = recorder.search(query)
        let words = TranscriptSearch.queryWords(query)
        let groups = Dictionary(grouping: result.hits, by: \.recordingID)
        let order = result.hits.map(\.recordingID).reduce(into: [UUID]()) { if !$0.contains($1) { $0.append($1) } }
        List {
            Text(result.total == 0 ? "No lines contain all of these words."
                 : "\(result.total) matching line\(result.total == 1 ? "" : "s")\(result.total > result.hits.count ? ", showing \(result.hits.count)" : "")")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(order, id: \.self) { id in
                if let hits = groups[id], let first = hits.first {
                    Section {
                        ForEach(hits) { hit in
                            Button { onOpen(hit) } label: {
                                HStack(alignment: .firstTextBaseline, spacing: 10) {
                                    Text(TimeFormat.clock(hit.start)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                        .frame(width: 60, alignment: .leading)
                                    Text(hit.speaker).font(.callout.weight(.semibold)).frame(width: 80, alignment: .leading)
                                    Text(Self.highlight(hit.text, words: words)).frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("Open and play from here")
                        }
                    } header: {
                        Text("\(first.recordingTitle) · \(first.recordingDate.formatted(date: .abbreviated, time: .shortened))")
                    }
                }
            }
        }
    }

    static func highlight(_ text: String, words: [String]) -> AttributedString {
        var attributed = AttributedString(text)
        let lower = text.lowercased()
        for word in words {
            var searchStart = lower.startIndex
            while let range = lower.range(of: word, range: searchStart..<lower.endIndex) {
                if let lowerBound = AttributedString.Index(range.lowerBound, within: attributed),
                   let upperBound = AttributedString.Index(range.upperBound, within: attributed) {
                    attributed[lowerBound..<upperBound].inlinePresentationIntent = .stronglyEmphasized
                    attributed[lowerBound..<upperBound].backgroundColor = .yellow.opacity(0.35)
                }
                searchStart = range.upperBound
            }
        }
        return attributed
    }
}

/// Saves a transcript or the audio. REQ-EXP-001, REQ-EXP-002, REQ-EXP-003
struct ExportMenu: View {
    let recording: Recording
    var audio: [RecordingAudio.TrackFile] = []

    var body: some View {
        Menu {
            Section("Transcript") {
                ForEach(ExportFormat.allCases, id: \.self) { format in
                    Button(Self.name(format)) { Self.save(recording, as: format) }
                }
            }
            if !audio.isEmpty {
                Section("Audio") {
                    Button("Combined audio (.m4a)") { Self.saveCombinedAudio(recording, audio) }
                    if audio.count > 1 {
                        Button("Separate tracks: Me and Remote (.m4a)…") { Self.saveSeparateAudio(recording, audio) }
                    }
                }
            }
        } label: {
            Label("Export", systemImage: "square.and.arrow.down")
        }
    }

    static func name(_ format: ExportFormat) -> String {
        switch format {
        case .txt: return "Plain text (.txt)"
        case .markdown: return "Markdown (.md)"
        case .srt: return "Subtitles (.srt)"
        case .vtt: return "WebVTT (.vtt)"
        case .json: return "JSON (.json)"
        }
    }

    @MainActor
    static func save(_ recording: Recording, as format: ExportFormat) {
        guard let url = askForFile("\(RecordingAudio.safeFileName(recording.title)).\(format.fileExtension)") else { return }
        do {
            try TranscriptExporter.export(recording, as: format).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @MainActor
    static func saveCombinedAudio(_ recording: Recording, _ audio: [RecordingAudio.TrackFile]) {
        guard let url = askForFile("\(RecordingAudio.safeFileName(recording.title)).m4a") else { return }
        Task {
            do {
                try await RecordingAudio.exportCombined(audio, to: url)
                NSWorkspace.shared.activateFileViewerSelecting([url])
            } catch {
                NSAlert(error: error).runModal()
            }
        }
    }

    @MainActor
    static func saveSeparateAudio(_ recording: Recording, _ audio: [RecordingAudio.TrackFile]) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Export here"
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let folder = panel.url else { return }
        do {
            let files = try RecordingAudio.exportSeparate(audio, title: recording.title, to: folder)
            NSWorkspace.shared.activateFileViewerSelecting(files)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    @MainActor
    private static func askForFile(_ name: String) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = name
        NSApp.activate(ignoringOtherApps: true)
        return panel.runModal() == .OK ? panel.url : nil
    }
}
