import Foundation

/// File naming for automatic export to a synced folder (OneDrive, SharePoint, iCloud Drive,
/// Dropbox). REQ-EXP-004
///
/// Names carry a short recording id tag, e.g. `2026-12-02 1405 Weekly sync [a1b2c3d4].md`,
/// so a re-export after a rename or speaker edit replaces the old files instead of
/// leaving duplicates.
public enum AutoExportNaming {
    public static func tag(_ id: UUID) -> String {
        "[\(id.uuidString.prefix(8).lowercased())]"
    }

    public static func baseName(title: String, startedAt: Date, id: UUID, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HHmm"
        return "\(formatter.string(from: startedAt)) \(sanitize(title)) \(tag(id))"
    }

    public static func fileName(for recording: Recording, format: ExportFormat, timeZone: TimeZone = .current) -> String {
        "\(baseName(title: recording.title, startedAt: recording.startedAt, id: recording.id, timeZone: timeZone)).\(format.fileExtension)"
    }

    public static func audioFileName(for recording: Recording, timeZone: TimeZone = .current) -> String {
        "\(baseName(title: recording.title, startedAt: recording.startedAt, id: recording.id, timeZone: timeZone)).m4a"
    }

    /// True for files this feature previously wrote for the recording.
    public static func isExport(of id: UUID, fileName: String) -> Bool {
        fileName.contains(" \(tag(id)).")
    }

    /// Safe on macOS, Windows and SharePoint: no path or reserved characters, bounded length.
    public static func sanitize(_ title: String) -> String {
        let reserved = CharacterSet(charactersIn: "/\\:*?\"<>|#%~&{}").union(.controlCharacters).union(.newlines)
        let cleaned = title.unicodeScalars.map { reserved.contains($0) ? "-" : String($0) }.joined()
            .trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ".")))
        let short = String(cleaned.prefix(80)).trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? "Recording" : short
    }
}
