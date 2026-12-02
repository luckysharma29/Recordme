import RecordmeCore
import SwiftUI

/// Recording controls at the top of the main window, mirroring the menu bar panel.
/// REQ-CAP-005, REQ-CAP-006, REQ-PRV-003
struct RecorderBar: View {
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var transcriber: TranscriptionService
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !recorder.consentAccepted {
                ConsentNoticeView()
                    .frame(maxWidth: 560, alignment: .leading)
            } else {
                HStack(spacing: 14) {
                    recordButton
                    if recorder.isRecording {
                        Text(TimeFormat.clock(recorder.elapsed))
                            .font(.system(.title2, design: .monospaced))
                            .foregroundStyle(recorder.state == .paused ? .secondary : .primary)
                        if recorder.state == .paused {
                            Button("Resume", systemImage: "play.fill") { recorder.resume() }
                        } else {
                            Button("Pause", systemImage: "pause.fill") { recorder.pause() }
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            LevelMeterView(label: "Me (mic)", value: recorder.micLevel)
                            if recorder.activeSourceNames.count > 1 {
                                LevelMeterView(label: "Remote", value: recorder.systemLevel)
                            }
                        }
                        .frame(maxWidth: 260)
                        Spacer()
                        Button(copied ? "Copied" : "Copy consent message", systemImage: "doc.on.doc") {
                            recorder.copyConsentMessage()
                            copied = true
                        }
                    } else {
                        ScopePicker(scope: $recorder.scope)
                            .frame(maxWidth: 300)
                            .disabled(recorder.isBusy)
                        Spacer()
                        if let title = transcriber.currentTitle {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(transcriber.phase) \(title)").font(.caption).lineLimit(1)
                                ProgressView(value: transcriber.progress).frame(width: 200)
                            }
                        }
                    }
                }
                if let warning = recorder.warning {
                    Label(warning, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                }
                if let error = recorder.errorMessage {
                    HStack {
                        Label(error, systemImage: "xmark.octagon").font(.caption).foregroundStyle(.red)
                        Button("Open Privacy settings") { PrivacySettings.open() }.buttonStyle(.link).font(.caption)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var recordButton: some View {
        if recorder.isRecording {
            Button {
                Task { await recorder.stop() }
            } label: {
                Label("Stop and save", systemImage: "stop.fill")
            }
            .controlSize(.large)
            .keyboardShortcut(".", modifiers: .command)
        } else if recorder.state == .finalizing {
            ProgressView("Saving audio…").controlSize(.small)
        } else {
            Button {
                copied = false
                Task { await recorder.start() }
            } label: {
                Label(recorder.isBusy ? "Starting…" : "Start recording", systemImage: "record.circle")
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(recorder.isBusy)
            .keyboardShortcut("r", modifiers: .command)
        }
    }
}
