import AppKit
import Foundation
import RecordmeCore

extension Notification.Name {
    /// Posted with the recording id as `object` when a transcript is created or edited.
    static let recordmeTranscriptUpdated = Notification.Name("RecordmeTranscriptUpdated")
}

/// Writes finished transcripts (and optionally audio) into a user-chosen folder. Pointed at a
/// OneDrive, SharePoint, iCloud Drive or Dropbox folder, the provider's own app syncs it.
/// Recordme itself makes no network calls. REQ-EXP-004
@MainActor
final class AutoExporter: ObservableObject {
    @Published private(set) var status: String?
    @Published private(set) var isExporting = false

    private let settings: TranscriptionSettings
    private let layout: RecordingLayout
    private var store: ManifestStore { ManifestStore(layout: layout) }
    private var observer: NSObjectProtocol?

    init(settings: TranscriptionSettings, layout: RecordingLayout = .default()) {
        self.settings = settings
        self.layout = layout
        observer = NotificationCenter.default.addObserver(forName: .recordmeTranscriptUpdated, object: nil, queue: .main) { [weak self] note in
            guard let id = note.object as? UUID else { return }
            Task { @MainActor in await self?.exportIfEnabled(id) }
        }
    }

    var folderURL: URL? {
        settings.autoExportFolder.map { URL(fileURLWithPath: $0, isDirectory: true) }
    }

    func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Use this folder"
        panel.message = "Choose where Recordme saves transcripts. Pick a folder inside OneDrive, iCloud Drive or Dropbox to sync it."
        let cloudStorage = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/CloudStorage", isDirectory: true)
        panel.directoryURL = folderURL ?? (FileManager.default.fileExists(atPath: cloudStorage.path) ? cloudStorage : nil)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        settings.autoExportFolder = url.path
        settings.autoExportEnabled = true
        status = "Transcripts will be saved to \(url.lastPathComponent)."
    }

    func exportIfEnabled(_ id: UUID) async {
        guard settings.autoExportEnabled, folderURL != nil else { return }
        do {
            let name = try await export(id)
            status = "Saved \(name) at \(Date().formatted(date: .omitted, time: .shortened))."
        } catch {
            status = "Auto-export failed: \(error.localizedDescription)"
        }
    }

    /// Backfill: export every finished transcript.
    func exportAll() async {
        guard folderURL != nil else { status = "Choose a folder first."; return }
        isExporting = true
        defer { isExporting = false }
        let ids = store.all().filter { $0.status == .completed }.map(\.id)
        var failures = 0
        for (index, id) in ids.enumerated() {
            status = "Exporting \(index + 1) of \(ids.count)…"
            do { _ = try await export(id) } catch { failures += 1 }
        }
        status = failures == 0 ? "Exported \(ids.count) transcript(s)." : "Exported \(ids.count - failures) of \(ids.count); \(failures) failed."
    }

    @discardableResult
    private func export(_ id: UUID) async throws -> String {
        guard let folder = folderURL else { throw CocoaError(.fileNoSuchFile) }
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: folder.path, isDirectory: &isDir), isDir.boolValue else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSLocalizedDescriptionKey:
                "The export folder \(folder.path) is missing. Is OneDrive running? Choose the folder again in Settings."])
        }
        let recording = try store.readTranscript(id)

        // Replace earlier exports of this recording (it may have been renamed).
        for name in (try? fm.contentsOfDirectory(atPath: folder.path)) ?? [] where AutoExportNaming.isExport(of: id, fileName: name) {
            try? fm.removeItem(at: folder.appendingPathComponent(name))
        }

        var written: [String] = []
        for format in settings.autoExportFormatList {
            let name = AutoExportNaming.fileName(for: recording, format: format)
            try TranscriptExporter.export(recording, as: format)
                .write(to: folder.appendingPathComponent(name), atomically: true, encoding: .utf8)
            written.append(name)
        }
        if settings.autoExportAudio, let manifest = try? store.read(id) {
            let files = RecordingAudio.trackFiles(manifest, layout: layout)
            if !files.isEmpty {
                let name = AutoExportNaming.audioFileName(for: recording)
                try await RecordingAudio.exportCombined(files, to: folder.appendingPathComponent(name))
                written.append(name)
            }
        }
        return written.first ?? recording.title
    }
}
