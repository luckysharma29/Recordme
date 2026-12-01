import RecordmeCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: TranscriptionSettings

    var body: some View {
        Form {
            Section("Transcription") {
                Picker("Engine", selection: $settings.engine) {
                    ForEach(TranscriptionSettings.EnginePreference.allCases) { Text($0.displayName).tag($0) }
                }
                Picker("Language", selection: $settings.language) {
                    ForEach(TranscriptionSettings.languages, id: \.id) { Text($0.name).tag($0.id) }
                }
                Picker("Whisper model", selection: $settings.whisperModel) {
                    ForEach(WhisperKitEngine.Model.allCases) { Text($0.displayName).tag($0) }
                }
                .disabled(settings.engine == .apple)
                Toggle("Transcribe automatically after each recording", isOn: $settings.autoTranscribe)
                Toggle("Remove remote speech picked up by my mic (speakers instead of headphones)", isOn: $settings.suppressEcho)
            }
            Section {
                Text("Everything runs on this Mac. Models download once on first use (Apple's from Apple, Whisper's from Hugging Face). Transcripts are the engine's raw output: no summaries and no rewriting.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(width: 520)
        .padding(.vertical, 8)
    }
}
