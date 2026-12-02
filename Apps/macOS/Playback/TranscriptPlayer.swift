import AVFoundation
import Combine
import RecordmeCore

/// Plays a recording's mixed tracks and publishes the playhead for transcript sync. REQ-LIB-002
@MainActor
final class TranscriptPlayer: ObservableObject {
    @Published private(set) var isReady = false
    @Published private(set) var isPlaying = false
    @Published private(set) var currentTime: TimeInterval = 0
    @Published private(set) var duration: TimeInterval = 0
    @Published var rate: Float = 1 {
        didSet { if isPlaying { player?.rate = rate } }
    }
    @Published private(set) var error: String?

    static let rates: [Float] = [0.75, 1, 1.25, 1.5, 2]

    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?

    func load(_ files: [RecordingAudio.TrackFile]) async {
        guard player == nil else { return }
        guard !files.isEmpty else {
            error = "Audio files for this recording were not found."
            return
        }
        do {
            let composition = try await RecordingAudio.composition(files)
            let item = AVPlayerItem(asset: composition)
            let player = AVPlayer(playerItem: item)
            self.player = player
            duration = composition.duration.seconds.isFinite ? composition.duration.seconds : 0
            timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(value: 1, timescale: 10), queue: .main) { [weak self] time in
                Task { @MainActor in self?.currentTime = time.seconds }
            }
            endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.isPlaying = false }
            }
            isReady = true
        } catch {
            self.error = "Could not load audio: \(error.localizedDescription)"
        }
    }

    func toggle() {
        isPlaying ? pause() : play()
    }

    func play() {
        guard let player else { return }
        if duration > 0, currentTime >= duration - 0.05 { seek(to: 0) }
        player.playImmediately(atRate: rate)
        isPlaying = true
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func seek(to time: TimeInterval) {
        let clamped = max(0, min(time, duration > 0 ? duration : time))
        currentTime = clamped
        player?.seek(to: CMTime(seconds: clamped, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    /// Click a transcript line: jump there and play.
    func play(from time: TimeInterval) {
        seek(to: time)
        play()
    }

    func skip(_ seconds: TimeInterval) {
        seek(to: currentTime + seconds)
    }

    func stop() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        timeObserver = nil
        endObserver = nil
        player = nil
        isPlaying = false
        isReady = false
    }
}
