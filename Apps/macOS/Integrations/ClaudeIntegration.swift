import AppKit
import Foundation

/// Registers the bundled `recordme-mcp` server with Claude Desktop and Claude Code.
/// Off until the user connects it. ADR 0006, REQ-INT-003
@MainActor
final class ClaudeIntegration: ObservableObject {
    static let serverKey = "recordme"

    @Published private(set) var isConnected = false
    @Published private(set) var claudeDesktopFound = false
    @Published var message: String?

    private let fileManager = FileManager.default

    var serverURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/recordme-mcp")
    }

    var serverExists: Bool { fileManager.isExecutableFile(atPath: serverURL.path) }

    /// The app should run from /Applications so the path stored in Claude's config stays valid.
    var isInstalledInApplications: Bool {
        Bundle.main.bundleURL.path.hasPrefix("/Applications/")
    }

    var configURL: URL {
        fileManager.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Claude/claude_desktop_config.json")
    }

    var claudeCodeCommand: String {
        "claude mcp add --scope user recordme -- \"\(serverURL.path)\""
    }

    init() { refresh() }

    func refresh() {
        claudeDesktopFound = fileManager.fileExists(atPath: configURL.deletingLastPathComponent().path)
            || NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anthropic.claudefordesktop") != nil
        let servers = (try? readConfig())?["mcpServers"] as? [String: Any]
        isConnected = servers?[Self.serverKey] != nil
    }

    func connect() {
        do {
            guard serverExists else { throw IntegrationError("The Recordme MCP server is missing from this build.") }
            var config = try readConfig() ?? [:]
            try backupOnce()
            var servers = config["mcpServers"] as? [String: Any] ?? [:]
            servers[Self.serverKey] = ["command": serverURL.path, "args": [String]()] as [String: Any]
            config["mcpServers"] = servers
            try writeConfig(config)
            message = "Connected. Quit and reopen Claude Desktop, then ask: \"List my Recordme recordings\"."
        } catch {
            message = error.localizedDescription
        }
        refresh()
    }

    func disconnect() {
        do {
            guard var config = try readConfig() else { refresh(); return }
            var servers = config["mcpServers"] as? [String: Any] ?? [:]
            servers.removeValue(forKey: Self.serverKey)
            config["mcpServers"] = servers
            try writeConfig(config)
            message = "Disconnected. Restart Claude Desktop to apply."
        } catch {
            message = error.localizedDescription
        }
        refresh()
    }

    func copyClaudeCodeCommand() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(claudeCodeCommand, forType: .string)
        message = "Command copied. Paste it in Terminal to add Recordme to Claude Code."
    }

    // MARK: Config file

    private func readConfig() throws -> [String: Any]? {
        guard fileManager.fileExists(atPath: configURL.path) else { return nil }
        let data = try Data(contentsOf: configURL)
        if data.isEmpty { return [:] }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw IntegrationError("Claude's config file is not valid JSON, so it was left unchanged: \(configURL.path)")
        }
        return object
    }

    private func writeConfig(_ config: [String: Any]) throws {
        try fileManager.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONSerialization.data(withJSONObject: config, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
        try data.write(to: configURL, options: .atomic)
    }

    /// Keeps the user's original config the first time Recordme edits it.
    private func backupOnce() throws {
        let backup = configURL.appendingPathExtension("recordme-backup")
        guard fileManager.fileExists(atPath: configURL.path), !fileManager.fileExists(atPath: backup.path) else { return }
        try fileManager.copyItem(at: configURL, to: backup)
    }

    struct IntegrationError: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
}
