import RecordmeCore
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var settings: TranscriptionSettings
    @EnvironmentObject private var exporter: AutoExporter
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
            Section("Auto-export (OneDrive, SharePoint, iCloud Drive, Dropbox)") {
                Toggle("Save transcripts to a folder automatically", isOn: $settings.autoExportEnabled)
                    .disabled(settings.autoExportFolder == nil)
                LabeledContent("Folder") {
                    HStack {
                        Text(settings.autoExportFolder.map { ($0 as NSString).abbreviatingWithTildeInPath } ?? "Not chosen")
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .foregroundStyle(settings.autoExportFolder == nil ? .secondary : .primary)
                        Button("Choose…") { exporter.chooseFolder() }
                    }
                }
                LabeledContent("Formats") {
                    HStack {
                        ForEach(ExportFormat.allCases, id: \.self) { format in
                            Toggle(format.fileExtension.uppercased(), isOn: Binding(
                                get: { settings.autoExportFormats.contains(format.rawValue) },
                                set: { on in
                                    if on { settings.autoExportFormats.insert(format.rawValue) }
                                    else if settings.autoExportFormats.count > 1 { settings.autoExportFormats.remove(format.rawValue) }
                                }
                            ))
                            .toggleStyle(.checkbox)
                        }
                    }
                }
                Toggle("Also save the audio (combined .m4a)", isOn: $settings.autoExportAudio)
                HStack {
                    Button(exporter.isExporting ? "Exporting…" : "Export all existing transcripts now") {
                        Task { await exporter.exportAll() }
                    }
                    .disabled(settings.autoExportFolder == nil || exporter.isExporting)
                    if let status = exporter.status {
                        Text(status).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Text("Choose a folder inside OneDrive (for SharePoint), iCloud Drive or Dropbox and their app uploads it. Files are named like \"2026-12-02 1405 Weekly sync [a1b2c3d4].md\" and are replaced when you rename a recording or a speaker. Deleting a recording in Recordme does not delete exported files.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
                Text("Everything runs on this Mac. Models download once on first use (Apple's from Apple, Whisper's from Hugging Face). Transcripts are the engine's raw output: no summaries and no rewriting. Nothing leaves this Mac unless you export it, auto-export to a synced folder or connect Claude.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .onAppear { claude.refresh() }
        .frame(width: 620)
        .padding(.vertical, 8)
    }
}
