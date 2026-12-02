import RecordmeCore
import SwiftUI

/// Transcript with synced playback. Click a line to play from it; the current line is
/// highlighted and followed. Speakers and the title can be renamed.
/// REQ-LIB-002, REQ-TRN-010, REQ-EXP-001..003
struct TranscriptView: View {
    let recordingID: UUID
    @EnvironmentObject private var recorder: RecordingController
    @StateObject private var player = TranscriptPlayer()
    @State private var recording: Recording?
    @State private var query = ""
    @State private var follow = true
    @State private var renamingSpeaker: Speaker?
    @State private var speakerName = ""
    @State private var renamingTitle = false
    @State private var titleText = ""
    @State private var shareURL: URL?

    private var segments: [Segment] { recording?.orderedSegments ?? [] }

    private var currentSegmentID: UUID? {
        guard player.isReady, player.currentTime > 0 || player.isPlaying,
              let index = TranscriptSearch.segmentIndex(at: player.currentTime + 0.05, in: segments) else { return nil }
        return segments[index].id
    }

    var body: some View {
        Group {
            if let recording {
                VStack(spacing: 0) {
                    PlayerBar(player: player, follow: $follow)
                    Divider()
                    transcriptList(recording)
                }
                .navigationTitle(recording.title)
                .navigationSubtitle("\(TimeFormat.clock(recording.duration)) · \(recording.engine ?? "") · \(recording.localeIdentifier)")
                .searchable(text: $query, prompt: "Find in transcript")
                .toolbar { toolbar(recording) }
            } else {
                ContentUnavailableView("Transcript not available", systemImage: "text.badge.xmark")
            }
        }
        .task {
            recording = recorder.transcript(recordingID)
            shareURL = recorder.shareableTranscriptFile(recordingID)
            await player.load(recorder.trackFiles(recordingID))
            consumePendingSeek()
        }
        .onChange(of: recorder.pendingSeek?.time) { _, _ in consumePendingSeek() }
        .onDisappear { player.stop() }
        .alert("Rename speaker", isPresented: Binding(get: { renamingSpeaker != nil }, set: { if !$0 { renamingSpeaker = nil } })) {
            TextField("Name", text: $speakerName)
            Button("Rename") { applySpeakerRename() }
            Button("Cancel", role: .cancel) { renamingSpeaker = nil }
        } message: {
            Text("Every line by \(renamingSpeaker?.label ?? "this speaker") will use the new name, including exports.")
        }
        .alert("Rename recording", isPresented: $renamingTitle) {
            TextField("Title", text: $titleText)
            Button("Rename") {
                recorder.rename(recordingID, to: titleText)
                recording = recorder.transcript(recordingID)
                shareURL = recorder.shareableTranscriptFile(recordingID)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: List

    private func transcriptList(_ recording: Recording) -> some View {
        let visible = query.isEmpty ? segments : segments.filter { $0.text.localizedCaseInsensitiveContains(query) }
        let current = currentSegmentID
        return ScrollViewReader { proxy in
            List(visible) { segment in
                SegmentRow(
                    segment: segment,
                    speaker: recording.speaker(for: segment.speakerID),
                    isCurrent: segment.id == current,
                    onPlay: { player.play(from: segment.start) },
                    onRenameSpeaker: { speaker in
                        speakerName = speaker.label
                        renamingSpeaker = speaker
                    }
                )
                .id(segment.id)
                .listRowBackground(segment.id == current ? Color.accentColor.opacity(0.15) : Color.clear)
            }
            .overlay {
                if recording.segments.isEmpty {
                    ContentUnavailableView("No speech found", systemImage: "waveform.slash",
                                           description: Text("The recording appears to be silent."))
                }
            }
            .onChange(of: current) { _, id in
                guard follow, player.isPlaying, let id else { return }
                withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
            }
        }
    }

    // MARK: Toolbar

    @ToolbarContentBuilder
    private func toolbar(_ recording: Recording) -> some ToolbarContent {
        ToolbarItemGroup {
            Button("Rename", systemImage: "pencil") {
                titleText = recording.title
                renamingTitle = true
            }
            Button("Copy all", systemImage: "doc.on.doc") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(TranscriptExporter.plainText(recording), forType: .string)
            }
            ExportMenu(recording: recording, audio: recorder.trackFiles(recordingID))
            if let shareURL {
                ShareLink(item: shareURL) { Label("Share", systemImage: "square.and.arrow.up") }
            }
        }
    }

    // MARK: Actions

    private func applySpeakerRename() {
        guard var updated = recording, let speaker = renamingSpeaker else { return }
        updated.renameSpeaker(speaker.id, to: speakerName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? speaker.label : speakerName)
        recorder.saveTranscript(updated)
        recording = updated
        shareURL = recorder.shareableTranscriptFile(recordingID)
        renamingSpeaker = nil
    }

    private func consumePendingSeek() {
        guard let pending = recorder.pendingSeek, pending.id == recordingID, player.isReady else { return }
        recorder.pendingSeek = nil
        follow = true
        player.play(from: max(0, pending.time - 1))
    }
}

private struct SegmentRow: View {
    let segment: Segment
    let speaker: Speaker?
    let isCurrent: Bool
    let onPlay: () -> Void
    let onRenameSpeaker: (Speaker) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Button(action: onPlay) {
                Text(TimeFormat.clock(segment.start)).font(.caption.monospacedDigit())
            }
            .buttonStyle(.link)
            .help("Play from here")
            .frame(width: 64, alignment: .leading)

            Button {
                if let speaker { onRenameSpeaker(speaker) }
            } label: {
                Text(speaker?.label ?? "Unknown")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(speaker?.isMe == true ? Color.accentColor : Color.primary)
                    .lineLimit(1)
            }
            .buttonStyle(.plain)
            .help("Rename this speaker")
            .frame(width: 90, alignment: .leading)

            Text(segment.text)
                .textSelection(.enabled)
                .fontWeight(isCurrent ? .medium : .regular)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(count: 2, perform: onPlay)
    }
}

private struct PlayerBar: View {
    @ObservedObject var player: TranscriptPlayer
    @Binding var follow: Bool
    @State private var scrubbing: Double?

    var body: some View {
        HStack(spacing: 12) {
            Button { player.skip(-10) } label: { Image(systemName: "gobackward.10") }
                .buttonStyle(.borderless)
                .keyboardShortcut(.leftArrow, modifiers: .command)
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill").font(.title)
            }
            .buttonStyle(.borderless)
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .help(player.isPlaying ? "Pause (Shift-Command-P)" : "Play (Shift-Command-P)")
            Button { player.skip(10) } label: { Image(systemName: "goforward.10") }
                .buttonStyle(.borderless)
                .keyboardShortcut(.rightArrow, modifiers: .command)

            Text(TimeFormat.clock(scrubbing ?? player.currentTime)).font(.caption.monospacedDigit())
            Slider(
                value: Binding(get: { scrubbing ?? player.currentTime }, set: { scrubbing = $0 }),
                in: 0...max(player.duration, 1)
            ) { editing in
                if !editing, let target = scrubbing {
                    player.seek(to: target)
                    scrubbing = nil
                }
            }
            Text(TimeFormat.clock(player.duration)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)

            Picker("Speed", selection: $player.rate) {
                ForEach(TranscriptPlayer.rates, id: \.self) { Text("\($0, specifier: "%g")x").tag($0) }
            }
            .labelsHidden()
            .frame(width: 70)
            Toggle("Follow", isOn: $follow)
                .toggleStyle(.checkbox)
                .help("Keep the current line in view while playing")
        }
        .disabled(!player.isReady)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .overlay(alignment: .bottomLeading) {
            if let error = player.error {
                Text(error).font(.caption2).foregroundStyle(.red).padding(.leading, 14)
            }
        }
    }
}
