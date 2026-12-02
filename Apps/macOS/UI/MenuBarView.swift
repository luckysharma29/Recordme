import RecordmeCore
import SwiftUI

struct MenuBarView: View {
    @EnvironmentObject private var recorder: RecordingController
    @EnvironmentObject private var transcriber: TranscriptionService
    @Environment(\.openWindow) private var openWindow
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !recorder.consentAccepted {
                ConsentNoticeView()
            } else {
                header
                if recorder.isRecording {
                    recordingPanel
                } else {
                    ScopePicker(scope: $recorder.scope)
                        .disabled(recorder.isBusy)
                }
                messages
                Divider()
                footer
            }
        }
        .padding(14)
        .frame(width: 320)
    }

    private var header: some View {
        HStack {
            Text("Recordme").font(.headline)
            Spacer()
            if recorder.isRecording {
                Text(TimeFormat.clock(recorder.elapsed))
                    .font(.system(.title3, design: .monospaced))
                    .foregroundStyle(recorder.state == .paused ? .secondary : .primary)
            }
        }
    }

    private var recordingPanel: some View {
        VStack(alignment: .leading, spacing: 8) {
            LevelMeterView(label: "Me (mic)", value: recorder.micLevel)
            if recorder.activeSourceNames.count > 1 {
                LevelMeterView(label: "Remote", value: recorder.systemLevel)
            }
            Text(recorder.activeSourceNames.joined(separator: " + "))
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                if recorder.state == .paused {
                    Button("Resume", systemImage: "play.fill") { recorder.resume() }
                } else {
                    Button("Pause", systemImage: "pause.fill") { recorder.pause() }
                }
                Spacer()
                Button(copied ? "Copied" : "Copy consent message", systemImage: "doc.on.doc") {
                    recorder.copyConsentMessage()
                    copied = true
                }
                .buttonStyle(.borderless)
                .font(.caption)
            }
            Button {
                Task { await recorder.stop() }
            } label: {
                Label("Stop and save", systemImage: "stop.fill").frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .keyboardShortcut(.return)
        }
    }

    @ViewBuilder
    private var messages: some View {
        if recorder.state == .finalizing {
            ProgressView("Saving audio…").controlSize(.small)
        } else if !recorder.isRecording {
            Button {
                copied = false
                Task { await recorder.start() }
            } label: {
                Label(recorder.isBusy ? "Starting…" : "Start recording", systemImage: "record.circle")
                    .frame(maxWidth: .infinity)
            }
            .controlSize(.large)
            .buttonStyle(.borderedProminent)
            .tint(.red)
            .disabled(recorder.isBusy)
            .keyboardShortcut("r")
        }
        if let warning = recorder.warning {
            Label(warning, systemImage: "exclamationmark.triangle")
                .font(.caption)
                .foregroundStyle(.orange)
        }
        if let error = recorder.errorMessage {
            VStack(alignment: .leading, spacing: 4) {
                Label(error, systemImage: "xmark.octagon").font(.caption).foregroundStyle(.red)
                Button("Open Privacy settings") { PrivacySettings.open() }
                    .buttonStyle(.link)
                    .font(.caption)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title = transcriber.currentTitle {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(transcriber.phase) \(title)").font(.caption).lineLimit(1)
                    ProgressView(value: transcriber.progress).controlSize(.small)
                }
            } else if let latest = recorder.recordings.first, !recorder.isRecording {
                HStack {
                    Text("Last: \(latest.title) · \(TimeFormat.clock(latest.duration))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    if latest.status == .completed {
                        Button("Transcript") {
                            openWindow(id: "transcript", value: latest.id)
                            NSApp.activate(ignoringOtherApps: true)
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                    }
                }
            }
            HStack {
                Button("Open Recordme") {
                    openWindow(id: "library")
                    NSApp.activate(ignoringOtherApps: true)
                }
                SettingsLink { Text("Settings") }
                Spacer()
                Button("Quit") {
                    Task {
                        await recorder.stop()
                        NSApp.terminate(nil)
                    }
                }
            }
            .buttonStyle(.borderless)
        }
    }
}

/// Shown once before the first recording. REQ-PRV-003
struct ConsentNoticeView: View {
    @EnvironmentObject private var recorder: RecordingController

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("Before you record", systemImage: "hand.raised").font(.headline)
            Text(ConsentMessage.legalNotice).font(.callout).fixedSize(horizontal: false, vertical: true)
            Text("Recordme keeps audio on this Mac. macOS will ask for Microphone and System Audio Recording access on your first recording.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("I understand") { recorder.consentAccepted = true }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }
}

struct ScopePicker: View {
    @Binding var scope: CaptureScope

    private enum Choice: Hashable {
        case all, mic, app(MeetingApp)
    }

    private var choice: Binding<Choice> {
        Binding {
            switch scope {
            case .allSystemAudio: return .all
            case .microphoneOnly: return .mic
            case .apps(let apps): return apps.first.map(Choice.app) ?? .all
            }
        } set: { newValue in
            switch newValue {
            case .all: scope = .allSystemAudio
            case .mic: scope = .microphoneOnly
            case .app(let app): scope = .apps([app])
            }
        }
    }

    var body: some View {
        Picker("Capture", selection: choice) {
            Text("All system audio + mic").tag(Choice.all)
            ForEach(MeetingApp.allCases) { app in
                Text("\(app.displayName) + mic").tag(Choice.app(app))
            }
            Text("Microphone only (in person)").tag(Choice.mic)
        }
        .pickerStyle(.menu)
    }
}

struct LevelMeterView: View {
    let label: String
    let value: Float

    var body: some View {
        HStack(spacing: 8) {
            Text(label).font(.caption).frame(width: 64, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule()
                        .fill(value > 0.9 ? Color.red : Color.green)
                        .frame(width: geo.size.width * CGFloat(value))
                        .animation(.linear(duration: 0.1), value: value)
                }
            }
            .frame(height: 6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label) level")
        .accessibilityValue("\(Int(value * 100)) percent")
    }
}

enum PrivacySettings {
    static func open() {
        let urls = [
            "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture",
            "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone",
        ]
        if let url = urls.compactMap(URL.init(string:)).first { NSWorkspace.shared.open(url) }
    }
}
