import CoreAudio
import Foundation

struct CoreAudioError: LocalizedError {
    let operation: String
    let status: OSStatus

    var errorDescription: String? {
        "\(operation) failed (OSStatus \(status))"
    }
}

@inline(__always)
func check(_ status: OSStatus, _ operation: @autoclosure () -> String) throws {
    guard status == noErr else { throw CoreAudioError(operation: operation(), status: status) }
}

/// Small typed wrappers around `AudioObjectGetPropertyData`.
enum CA {
    static func address(_ selector: AudioObjectPropertySelector,
                        scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    static func read<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, initial: T) throws -> T {
        var addr = address(selector)
        var size = UInt32(MemoryLayout<T>.size)
        var value = initial
        try withUnsafeMutableBytes(of: &value) { raw in
            try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, raw.baseAddress!), "Read property \(selector)")
        }
        return value
    }

    static func readArray<T>(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, element: T) throws -> [T] {
        var addr = address(selector)
        var size: UInt32 = 0
        try check(AudioObjectGetPropertyDataSize(object, &addr, 0, nil, &size), "Size of property \(selector)")
        let count = Int(size) / MemoryLayout<T>.stride
        guard count > 0 else { return [] }
        var values = [T](repeating: element, count: count)
        try values.withUnsafeMutableBytes { raw in
            try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, raw.baseAddress!), "Read array \(selector)")
        }
        return Array(values.prefix(Int(size) / MemoryLayout<T>.stride))
    }

    static func readString(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) throws -> String {
        var addr = address(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var value: Unmanaged<CFString>?
        try withUnsafeMutablePointer(to: &value) { ptr in
            try check(AudioObjectGetPropertyData(object, &addr, 0, nil, &size, ptr), "Read string \(selector)")
        }
        return value?.takeRetainedValue() as String? ?? ""
    }

    static var defaultOutputDevice: AudioDeviceID {
        get throws {
            try read(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultSystemOutputDevice, initial: AudioDeviceID(kAudioObjectUnknown))
        }
    }

    static func deviceUID(_ device: AudioDeviceID) throws -> String {
        try readString(device, kAudioDevicePropertyDeviceUID)
    }
}

/// An audio-producing process as seen by Core Audio (macOS 14.2+).
struct AudioProcess: Hashable {
    let objectID: AudioObjectID
    let pid: pid_t
    let bundleID: String
    let isRunningOutput: Bool
    let isRunningInput: Bool

    static func all() throws -> [AudioProcess] {
        let ids = try CA.readArray(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyProcessObjectList,
                                   element: AudioObjectID(kAudioObjectUnknown))
        return ids.compactMap { id in
            guard let pid = try? CA.read(id, kAudioProcessPropertyPID, initial: pid_t(-1)) else { return nil }
            let bundleID = (try? CA.readString(id, kAudioProcessPropertyBundleID)) ?? ""
            let output = (try? CA.read(id, kAudioProcessPropertyIsRunningOutput, initial: UInt32(0))) ?? 0
            let input = (try? CA.read(id, kAudioProcessPropertyIsRunningInput, initial: UInt32(0))) ?? 0
            return AudioProcess(objectID: id, pid: pid, bundleID: bundleID, isRunningOutput: output != 0, isRunningInput: input != 0)
        }
    }
}
