import AppKit
import RecordmeCore
import SwiftUI

/// Menu bar first app (design 9).
@main
struct RecordmeMacApp: App {
    @StateObject private var recorder: RecordingController
    @StateObject private var settings: TranscriptionSettings
    @StateObject private var transcriber: TranscriptionService

    init() {
        let settings = TranscriptionSettings()
        _recorder = StateObject(wrappedValue: RecordingController())
        _settings = StateObject(wrappedValue: settings)
        _transcriber = StateObject(wrappedValue: TranscriptionService(settings: settings))
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(recorder)
                .environmentObject(transcriber)
        } label: {
            MenuBarLabel(state: recorder.state, elapsed: recorder.elapsed, transcribing: transcriber.currentTitle != nil)
        }
        .menuBarExtraStyle(.window)

        Window("Recordme Library", id: "library") {
            LibraryView()
                .environmentObject(recorder)
                .environmentObject(transcriber)
                .frame(minWidth: 760, minHeight: 420)
        }

        WindowGroup("Transcript", id: "transcript", for: UUID.self) { $id in
            if let id {
                TranscriptView(recordingID: id)
                    .environmentObject(recorder)
                    .frame(minWidth: 560, minHeight: 420)
            }
        }

        Settings {
            SettingsView()
                .environmentObject(settings)
                .environmentObject(transcriber)
        }
    }
}

/// Persistent recording indicator in the menu bar. REQ-CAP-005
struct MenuBarLabel: View {
    let state: SessionState
    let elapsed: TimeInterval
    var transcribing = false

    var body: some View {
        switch state {
        case .recording:
            HStack(spacing: 4) {
                Image(systemName: "record.circle.fill").symbolRenderingMode(.multicolor)
                Text(TimeFormat.clock(elapsed)).monospacedDigit()
            }
        case .paused:
            HStack(spacing: 4) {
                Image(systemName: "pause.circle.fill")
                Text(TimeFormat.clock(elapsed)).monospacedDigit()
            }
        case .preparing, .finalizing:
            Image(systemName: "hourglass")
        default:
            Image(systemName: transcribing ? "text.bubble" : "waveform")
        }
    }
}
