import RecordmeCore
import SwiftUI

/// Always-visible state of a recording's transcript with the next action:
/// open it, watch progress, or see why it failed and retry. REQ-TRN-009
struct RecordingStatusRow: View {
    let manifest: RecordingManifest
    var showTitle = true
    @EnvironmentObject private var transcriber: TranscriptionService
    @Environment(\.openWindow) private var openWindow

    private var isCurrent: Bool { transcriber.currentID == manifest.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showTitle {
                Text("\(manifest.title) · \(TimeFormat.clock(manifest.duration))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            HStack(spacing: 8) {
                switch manifest.status {
                case .completed:
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Transcript ready").font(.caption)
                    Spacer(minLength: 4)
                    Button("Open transcript") {
                        openWindow(id: "transcript", value: manifest.id)
                        NSApp.activate(ignoringOtherApps: true)
                    }
                    .controlSize(.small)
                case .transcribing where isCurrent, .queued where isCurrent:
                    if transcriber.progress > 0 {
                        ProgressView(value: transcriber.progress).controlSize(.small).frame(maxWidth: 140)
                        Text("\(Int(transcriber.progress * 100))%").font(.caption.monospacedDigit())
                    } else {
                        ProgressView().controlSize(.small)
                    }
                    Text(transcriber.phase).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                case .queued, .transcribing:
                    Image(systemName: "clock").foregroundStyle(.secondary)
                    Text("Waiting to transcribe").font(.caption)
                    Spacer(minLength: 4)
                    if !transcriber.isWorking {
                        Button("Transcribe now") { transcriber.retranscribe(manifest.id) }.controlSize(.small)
                    }
                case .needsRetry:
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text("Transcription failed").font(.caption)
                    Spacer(minLength: 4)
                    Button("Retry") { transcriber.retranscribe(manifest.id) }
                        .controlSize(.small)
                        .disabled(transcriber.isWorking)
                case .recording, .finalizing:
                    ProgressView().controlSize(.small)
                    Text("Saving audio…").font(.caption)
                }
            }
            if manifest.status == .needsRetry, let error = manifest.transcriptionError {
                Text(error)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
