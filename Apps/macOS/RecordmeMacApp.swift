import AppKit
import RecordmeCore
import SwiftUI

/// Menu bar first app (design 9).
@main
struct RecordmeMacApp: App {
    @StateObject private var recorder = RecordingController()

    var body: some Scene {
        MenuBarExtra {
            MenuBarView()
                .environmentObject(recorder)
        } label: {
            MenuBarLabel(state: recorder.state, elapsed: recorder.elapsed)
        }
        .menuBarExtraStyle(.window)

        Window("Recordme Library", id: "library") {
            LibraryView()
                .environmentObject(recorder)
                .frame(minWidth: 720, minHeight: 420)
        }
    }
}

/// Persistent recording indicator in the menu bar. REQ-CAP-005
struct MenuBarLabel: View {
    let state: SessionState
    let elapsed: TimeInterval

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
            Image(systemName: "waveform")
        }
    }
}
