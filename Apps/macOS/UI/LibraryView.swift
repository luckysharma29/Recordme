import RecordmeCore
import SwiftUI

/// Minimal library until Milestone 3 (player + transcript). REQ-LIB-001
struct LibraryView: View {
    @EnvironmentObject private var recorder: RecordingController
    @State private var selection: UUID?

    var body: some View {
        Table(recorder.recordings, selection: $selection) {
            TableColumn("Title", value: \.title)
            TableColumn("Date") { Text($0.startedAt, format: .dateTime.day().month().year().hour().minute()) }
                .width(150)
            TableColumn("Duration") { Text(TimeFormat.clock($0.duration)).monospacedDigit() }
                .width(70)
            TableColumn("Capture", value: \.captureScope)
            TableColumn("Status") { Text(Self.statusLabel($0.status)) }
                .width(110)
        }
        .contextMenu(forSelectionType: UUID.self) { ids in
            if let id = ids.first, let manifest = recorder.recordings.first(where: { $0.id == id }) {
                ForEach([TrackKind.microphone, .system], id: \.self) { kind in
                    if let url = recorder.audioURL(manifest, track: kind) {
                        Button("Play \(kind == .microphone ? "mic" : "remote") track") { NSWorkspace.shared.open(url) }
                    }
                }
                Button("Show in Finder") { recorder.reveal(id) }
                Divider()
                Button("Delete", role: .destructive) { recorder.delete(id) }
            }
        }
        .toolbar {
            Button("Refresh", systemImage: "arrow.clockwise") { recorder.refreshLibrary() }
        }
        .overlay {
            if recorder.recordings.isEmpty {
                ContentUnavailableView("No recordings yet", systemImage: "waveform",
                                       description: Text("Start one from the menu bar."))
            }
        }
        .onAppear { recorder.refreshLibrary() }
    }

    static func statusLabel(_ status: RecordingStatus) -> String {
        switch status {
        case .recording: return "Recording"
        case .finalizing: return "Saving"
        case .queued: return "Awaiting transcript"
        case .transcribing: return "Transcribing"
        case .completed: return "Done"
        case .needsRetry: return "Needs retry"
        }
    }
}
