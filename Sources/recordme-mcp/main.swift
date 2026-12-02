import Foundation
import RecordmeCore
import RecordmeMCP

// Recordme MCP server (stdio). Launched by Claude Desktop or Claude Code. ADR 0006
//
//   recordme-mcp [--library <path>]
//
// Reads the Recordme library (default ~/Library/Application Support/Recordme, or
// $RECORDME_LIBRARY). Read-only. Logs go to stderr; stdout carries only MCP messages.

var libraryPath = ProcessInfo.processInfo.environment["RECORDME_LIBRARY"]
let args = CommandLine.arguments
if let i = args.firstIndex(of: "--library"), i + 1 < args.count { libraryPath = args[i + 1] }
if args.contains("--help") {
    FileHandle.standardError.write(Data("usage: recordme-mcp [--library <path>]\n".utf8))
    exit(0)
}

let layout = libraryPath.map { RecordingLayout(root: URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath)) } ?? .default()
// Inside Recordme.app/Contents/MacOS, report the app's version.
let appInfo = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
    .deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Info.plist")
let version = (NSDictionary(contentsOf: appInfo)?["CFBundleShortVersionString"] as? String) ?? "dev"
let server = RecordmeMCPServer(layout: layout, version: version)
FileHandle.standardError.write(Data("recordme-mcp: serving \(layout.root.path)\n".utf8))

setvbuf(stdout, nil, _IOLBF, 0)
while let line = readLine(strippingNewline: true) {
    if let response = server.handle(line: line) {
        print(response)
        fflush(stdout)
    }
}
