# Use your transcripts in Claude

Recordme includes a small local **MCP server** (Model Context Protocol) so Claude Desktop and Claude Code can read your transcripts when you ask. It is read-only, never exposes audio, and is off until you connect it.

## Connect Claude Desktop

1. Make sure Recordme is in your **Applications** folder.
2. Recordme > **Settings** > **Claude** > **Connect to Claude**.
3. Quit and reopen Claude Desktop.
4. Ask Claude, for example:
   * "List my Recordme recordings from this week."
   * "Get the transcript of my latest recording and draft follow-up emails."
   * "Search my transcripts for budget and tell me who said what."

Recordme adds one entry, `recordme`, to `~/Library/Application Support/Claude/claude_desktop_config.json` and keeps a copy of your original file next to it as `claude_desktop_config.json.recordme-backup`. **Disconnect** removes the entry.

## Connect Claude Code

Settings > Claude > **Copy setup command**, then paste it in Terminal. It looks like:

```bash
claude mcp add --scope user recordme -- "/Applications/Recordme.app/Contents/MacOS/recordme-mcp"
```

## Any other MCP client

Run `/Applications/Recordme.app/Contents/MacOS/recordme-mcp` as a stdio server. Options: `--library <path>` or the `RECORDME_LIBRARY` environment variable to point at a different library.

## Tools

| Tool | What it returns |
| --- | --- |
| `list_recordings` | Recordings, newest first: id, title, date, duration, source, transcript status, speakers. Filters: `limit`, `title_contains`, `since` (YYYY-MM-DD) |
| `get_transcript` | One transcript by `recording_id` (first 8 characters are enough, or `latest`), in `markdown` (default), `text`, `srt`, `vtt` or `json` |
| `search_transcripts` | Lines containing every word of `query`, with recording, time and speaker |

## Privacy

* Nothing is sent anywhere until Claude calls one of these tools in your conversation.
* When it does, the transcript text it asked for goes to your Claude account and is handled under your Claude plan's terms. Audio files are never exposed.
* Recordme still produces only raw transcripts. Summaries or drafts you ask Claude for are created by Claude, not by Recordme.
* claude.ai in a web browser cannot reach a server on your Mac; use Claude Desktop or Claude Code.
