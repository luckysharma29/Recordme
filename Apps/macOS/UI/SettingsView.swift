import RecordmeCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: TranscriptionSettings
    @StateObject private var claude = ClaudeIntegration()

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
            Section("Claude") {
                LabeledContent("Claude Desktop") {
                    if claude.isConnected {
                        HStack {
                            Label("Connected", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                            Button("Disconnect") { claude.disconnect() }
                        }
                    } else {
                        Button("Connect to Claude") { claude.connect() }
                            .disabled(!claude.serverExists)
                    }
                }
                LabeledContent("Claude Code") {
                    Button("Copy setup command") { claude.copyClaudeCodeCommand() }
                        .disabled(!claude.serverExists)
                }
                if !claude.isInstalledInApplications {
                    Text("Move Recordme to the Applications folder before connecting, so Claude can always find it.")
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
                if let message = claude.message {
                    Text(message).font(.caption).textSelection(.enabled)
                }
                Text("Lets Claude list your recordings, read transcripts and search them when you ask. Read-only; audio is never shared. Transcript text Claude reads is sent to your Claude account.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Text("Everything runs on this Mac. Models download once on first use (Apple's from Apple, Whisper's from Hugging Face). Transcripts are the engine's raw output: no summaries and no rewriting. Nothing leaves this Mac unless you export it or connect Claude.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { claude.refresh() }
        .frame(width: 520)
        .padding(.vertical, 8)
    }
}
