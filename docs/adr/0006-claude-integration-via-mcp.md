# ADR 0006: Claude integration via a local MCP server

Status: Accepted

## Context
Users want to work with their transcripts in Claude (ask questions, draft follow-ups) without copying files by hand. Recordme itself must stay raw-transcript-only and local-first (Constitution 1 and 2).

Options: (a) a cloud connector (remote MCP server) that claude.ai calls, (b) a local stdio MCP server that Claude Desktop and Claude Code launch on the Mac, (c) export files only.

## Decision
Ship (b): a small read-only executable, `recordme-mcp`, inside the app bundle (`Recordme.app/Contents/MacOS/recordme-mcp`). It speaks MCP over stdio and reads the library on disk. Tools: `list_recordings`, `get_transcript`, `search_transcripts`. It never writes, never touches audio and makes no network calls.

It is off by default. Settings > Claude registers it in Claude Desktop's config (`~/Library/Application Support/Claude/claude_desktop_config.json`, backed up first) or copies the `claude mcp add` command for Claude Code. Disconnect removes the entry.

(a) is rejected: it would require hosting user transcripts on a server. (c) remains available.

## Consequences
* Recordme still produces only raw transcripts. Anything Claude does with them happens in the user's Claude account, at the user's request, and is outside Recordme.
* Transcript text leaves the Mac only when Claude calls a tool. This is a user-enabled path like export (REQ-PRV-002 amended).
* claude.ai on the web cannot reach a local server; that would need (a) and is out of scope.
* The server is pure Foundation in `Sources/RecordmeMCP`, unit tested in CI.
