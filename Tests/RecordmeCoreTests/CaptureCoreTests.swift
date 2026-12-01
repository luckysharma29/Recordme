import XCTest
@testable import RecordmeCore

final class LayoutAndManifestTests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recordme-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    func test_chunkFileNamesSortNumerically() throws {
        let layout = RecordingLayout(root: root)
        let id = UUID()
        try layout.createDirectories(for: id, tracks: [.microphone])
        for i in [10, 2, 1, 100] {
            FileManager.default.createFile(atPath: layout.chunkURL(id, track: .microphone, index: i).path, contents: Data())
        }
        FileManager.default.createFile(atPath: layout.chunksDirectory(id, track: .microphone).appendingPathComponent("junk.txt").path, contents: Data())
        let names = layout.chunkFiles(id, track: .microphone).map(\.lastPathComponent)
        XCTAssertEqual(names, ["000001.caf", "000002.caf", "000010.caf", "000100.caf"])
    }

    func test_layoutPaths() {
        let layout = RecordingLayout(root: root)
        let id = UUID()
        XCTAssertEqual(layout.finalAudioURL(id, track: .system).lastPathComponent, "system.m4a")
        XCTAssertEqual(layout.chunksDirectory(id, track: .microphone).lastPathComponent, "mic")
        XCTAssertEqual(RecordingLayout.chunkFileName(42), "000042.caf")
    }

    func test_REQ_CAP_003_manifestRoundTripAndRecoveryScan() throws {
        let store = ManifestStore(layout: RecordingLayout(root: root))
        var m = RecordingManifest(
            title: "Sync",
            source: .teams,
            captureScope: "Microsoft Teams",
            startedAt: Date(timeIntervalSince1970: 1_000),
            tracks: [.init(kind: .microphone, sampleRate: 48_000), .init(kind: .system, sampleRate: 48_000)]
        )
        m.recordSealedChunk(track: .microphone, frames: 480_000, at: Date(timeIntervalSince1970: 1_010))
        m.recordSealedChunk(track: .system, frames: 240_000, at: Date(timeIntervalSince1970: 1_010))
        try store.write(m)

        var done = RecordingManifest(title: "Old", source: .inPerson, captureScope: "Microphone only",
                                     startedAt: Date(timeIntervalSince1970: 500), tracks: [])
        done.status = .queued
        try store.write(done)

        let read = try store.read(m.id)
        XCTAssertEqual(read, m)
        XCTAssertEqual(read.duration, 10, accuracy: 0.001)
        XCTAssertEqual(store.all().map(\.id), [m.id, done.id])
        XCTAssertEqual(store.pendingRecovery().map(\.id), [m.id])
        XCTAssertTrue(store.pendingRecovery(excluding: m.id).isEmpty)
    }

    func test_corruptManifestIsSkipped() throws {
        let layout = RecordingLayout(root: root)
        let id = UUID()
        try FileManager.default.createDirectory(at: layout.recordingDirectory(id), withIntermediateDirectories: true)
        try Data("{not json".utf8).write(to: layout.manifestURL(id))
        XCTAssertTrue(ManifestStore(layout: layout).all().isEmpty)
    }
}

final class ChunkPolicyTests: XCTestCase {
    func test_REQ_CAP_003_rotatesEveryTenSeconds() {
        let p = ChunkPolicy()
        XCTAssertEqual(p.framesPerChunk, 480_000)
        XCTAssertFalse(p.shouldRotate(framesInCurrentChunk: 479_999))
        XCTAssertTrue(p.shouldRotate(framesInCurrentChunk: 480_000))
    }

    func test_REQ_CAP_005_levels() {
        XCTAssertEqual(AudioLevel.rms([Float]()), 0)
        XCTAssertEqual(AudioLevel.rms([1, -1, 1, -1] as [Float]), 1, accuracy: 1e-6)
        XCTAssertEqual(AudioLevel.dbfs(rms: 1), 0, accuracy: 1e-4)
        XCTAssertEqual(AudioLevel.dbfs(rms: 0), -60)
        XCTAssertEqual(AudioLevel.meterValue(rms: 1), 1, accuracy: 1e-4)
        XCTAssertEqual(AudioLevel.meterValue(rms: 0.031_622_78), 0.5, accuracy: 1e-3) // -30 dBFS is half the meter
    }
}

final class CaptureScopeTests: XCTestCase {
    func test_REQ_CAP_002_bundleMatching() {
        XCTAssertEqual(MeetingApp.app(forBundleID: "com.microsoft.teams2"), .teams)
        XCTAssertEqual(MeetingApp.app(forBundleID: "us.zoom.xos"), .zoom)
        XCTAssertEqual(MeetingApp.app(forBundleID: "com.google.Chrome.helper"), .browser)
        XCTAssertNil(MeetingApp.app(forBundleID: "com.spotify.client"))
    }

    func test_scopeInclusion() {
        let teamsOnly = CaptureScope.apps([.teams])
        XCTAssertTrue(teamsOnly.includes(bundleID: "com.microsoft.teams2"))
        XCTAssertFalse(teamsOnly.includes(bundleID: "us.zoom.xos"))
        XCTAssertTrue(CaptureScope.allSystemAudio.includes(bundleID: "anything"))
        XCTAssertFalse(CaptureScope.microphoneOnly.capturesSystemAudio)
        XCTAssertEqual(teamsOnly.recordingSource, .teams)
    }
}
