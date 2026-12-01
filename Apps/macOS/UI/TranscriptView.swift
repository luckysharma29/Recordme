import RecordmeCore
import SwiftUI

/// Read-only raw transcript with search, copy and export. Player sync arrives in Milestone 3.
/// REQ-TRN-002, REQ-TRN-003, REQ-LIB-003 (per recording)
struct TranscriptView: View {
    let recordingID: UUID
    @EnvironmentObject private var recorder: RecordingController
    @State private var recording: Recording?
    @State private var query = ""

    private var segments: [Segment] {
        let all = recording?.orderedSegments ?? []
        guard !query.isEmpty else { return all }
        return all.filter { $0.text.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        Group {
            if let recording {
                List(segments) { segment in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(TimeFormat.clock(segment.start))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 60, alignment: .leading)
                        let speaker = recording.speaker(for: segment.speakerID)
                        Text(speaker?.label ?? "Unknown")
                            .font(.callout.weight(.semibold))
                            .foregroundStyle(speaker?.isMe == true ? Color.accentColor : Color.primary)
                            .frame(width: 70, alignment: .leading)
                        Text(segment.text).textSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
                .overlay {
                    if recording.segments.isEmpty {
                        ContentUnavailableView("No speech found", systemImage: "waveform.slash",
                                               description: Text("The recording appears to be silent."))
                    }
                }
                .navigationTitle(recording.title)
                .navigationSubtitle("\(TimeFormat.clock(recording.duration)) · \(recording.engine ?? "") · \(recording.localeIdentifier)")
                .searchable(text: $query, prompt: "Search transcript")
                .toolbar {
                    Button("Copy all", systemImage: "doc.on.doc") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(TranscriptExporter.plainText(recording), forType: .string)
                    }
                    ExportMenu(recording: recording)
                }
            } else {
                ContentUnavailableView("Transcript not available", systemImage: "text.badge.xmark")
            }
        }
        .onAppear { recording = recorder.transcript(recordingID) }
    }
}
