import Foundation

/// Decides when a track writer seals the current chunk. REQ-CAP-003 (max 10 s loss).
public struct ChunkPolicy: Sendable, Equatable {
    public var chunkDuration: TimeInterval
    public var sampleRate: Double

    public init(chunkDuration: TimeInterval = 10, sampleRate: Double = 48_000) {
        precondition(chunkDuration > 0 && sampleRate > 0)
        self.chunkDuration = chunkDuration
        self.sampleRate = sampleRate
    }

    public var framesPerChunk: Int64 {
        Int64((chunkDuration * sampleRate).rounded())
    }

    public func shouldRotate(framesInCurrentChunk: Int64) -> Bool {
        framesInCurrentChunk >= framesPerChunk
    }
}

/// Input level metering for the recording indicator. REQ-CAP-005
public enum AudioLevel {
    /// Root mean square of the samples, 0 for empty input.
    public static func rms<C: Collection>(_ samples: C) -> Float where C.Element == Float {
        guard !samples.isEmpty else { return 0 }
        var sum: Float = 0
        for s in samples { sum += s * s }
        return (sum / Float(samples.count)).squareRoot()
    }

    /// Decibels relative to full scale, clamped to `floor`.
    public static func dbfs(rms: Float, floor: Float = -60) -> Float {
        guard rms > 0 else { return floor }
        return max(floor, 20 * log10(rms))
    }

    /// 0...1 value for a meter UI, linear in dB between `floor` and 0 dBFS.
    public static func meterValue(rms: Float, floor: Float = -60) -> Float {
        let db = dbfs(rms: rms, floor: floor)
        return min(1, max(0, (db - floor) / -floor))
    }
}
