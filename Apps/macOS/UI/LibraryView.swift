import RecordmeCore
import SwiftUI

/// Library until Milestone 3 adds the synced player. REQ-LIB-001, REQ-TRN-009, REQ-EXP-001
struct LibraryView: View {
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var transcriber: TranscriptionService
    @Environment(\.openWindow) private var openWindow
    @State private var selection: UUID?

    var body: some View {
        Table(recorder.recordings, selection: $selection) {
            TableColumn("Title", value: \.title)
            TableColumn("Date") { Text($0.startedAt, format: .dateTime.day().month().year().hour().minute()) }
                .width(150)
            TableColumn("Duration") { Text(TimeFormat.clock($0.duration)).monospacedDigit() }
                .width(70)
            TableColumn("Capture", value: \.captureScope)
            TableColumn("Status") { m in
                Text(Self.statusLabel(m.status))
                    .foregroundStyle(m.status == .needsRetry ? .red : .primary)
                    .help(m.transcriptionError ?? m.transcriptionEngine.map { "Engine: \($0)" } ?? "")
            }
            .width(130)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let manifest = recorder.recordings.first(where: { $0.id == id }) {
                menu(for: manifest)
            }
        } primaryAction: { ids in
            if let id = ids.first, recorder.recordings.first(where: { $0.id == id })?.status == .completed {
                openWindow(id: "transcript", value: id)
            }
        }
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
        .overlay {
            if recorder.recordings.isEmpty {
                ContentUnavailableView("No recordings yet", systemImage: "waveform",
                                       description: Text("Press Start recording above. Your recordings and transcripts appear here."))
            }
        }
        .onAppear { recorder.refreshLibrary() }
    }

    @ViewBuilder
    private func menu(for manifest: RecordingManifest) -> some View {
        if manifest.status == .completed {
            Button("Open transcript") { openWindow(id: "transcript", value: manifest.id) }
            if let transcript = recorder.transcript(manifest.id) {
                ExportMenu(recording: transcript)
            }
            Divider()
        }
        ForEach([TrackKind.microphone, .system], id: \.self) { kind in
            if let url = recorder.audioURL(manifest, track: kind) {
                Button("Play \(kind == .microphone ? "mic" : "remote") track") { NSWorkspace.shared.open(url) }
            }
        }
        Button("Show in Finder") { recorder.reveal(manifest.id) }
        if [.completed, .needsRetry, .queued].contains(manifest.status) {
            Button(manifest.status == .completed ? "Transcribe again (current settings)" : "Transcribe now") {
                transcriber.retranscribe(manifest.id)
            }
            .disabled(transcriber.isWorking && manifest.status != .queued)
        }
        Divider()
        Button("Delete", role: .destructive) { recorder.delete(manifest.id) }
    }

    static func statusLabel(_ status: RecordingStatus) -> String {
        switch status {
        case .recording: return "Recording"
        case .finalizing: return "Saving"
        case .queued: return "Waiting to transcribe"
        case .transcribing: return "Transcribing"
        case .completed: return "Transcript ready"
        case .needsRetry: return "Failed, retry"
        }
    }
}

/// Saves a transcript in any supported format. REQ-EXP-001, REQ-EXP-003
struct ExportMenu: View {
    let recording: Recording

    var body: some View {
        Menu("Export transcript") {
            ForEach(ExportFormat.allCases, id: \.self) { format in
                Button(Self.name(format)) { Self.save(recording, as: format) }
            }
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
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(recording.title).\(format.fileExtension)"
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: ".")
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try TranscriptExporter.export(recording, as: format).write(to: url, atomically: true, encoding: .utf8)
        } catch {
            NSAlert(error: error).runModal()
        }
    }
}
